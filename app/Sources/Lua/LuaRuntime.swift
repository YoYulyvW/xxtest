import Foundation

/// Lua 5.3 运行时。
///
/// 原版把 Lua 编进 \`libxxtouch.so\`，并提供大量 XXTouch 专有扩展
/// （\`touch\` / \`screen\` / \`proc\` / \`sys\` / \`file\` / \`app\` / \`http\` 等，
/// 见 \`1ferver/lua/XXTEnv.lua\`）。
///
/// 复刻版带的是**标准 Lua 5.3.6**（MIT，源码在 \`Sources/CLua\`）：
/// 能跑纯 Lua 脚本（语法、字符串、table、math、io、os、coroutine），
/// 但 \`touch.*\` / \`screen.*\` 这些需要越狱 daemon 的扩展调不到。
///
/// 脚本真正执行时优先走 daemon（\`DaemonClient.launchScript\`）：
/// 装了 XXTouch daemon 的机器由 daemon 用它自己那套完整 Lua 跑；
/// 没有 daemon 才退回这里的内置运行时。
final class LuaRuntime {

    /// 运行时错误。
    enum LuaError: LocalizedError {
        case notInitialized
        case compileFailed(String)
        case runtimeFailed(String)

        var errorDescription: String? {
            switch self {
            case .notInitialized: return "Lua 运行时未初始化"
            case .compileFailed(let msg): return "脚本编译失败: \(msg)"
            case .runtimeFailed(let msg): return "脚本运行出错: \(msg)"
            }
        }
    }

    private var state: OpaquePointer?

    init?() {
        state = xxtlua_newstate()
        guard state != nil else { return nil }
        // C 回调把输出行塞进静态缓冲，Swift 侧取走。
        // Swift 闭包不能直接当 C 函数指针用，用一个 @convention(c) 的静态函数。
        xxtlua_set_output(LuaRuntime.outputCallback)
    }

    deinit {
        xxtlua_set_output(nil)
        if let state {
            xxtlua_close(state)
            self.state = nil
        }
    }

    /// 输出缓冲。
    private static var pendingOutput: [String] = []

    /// C 回调：Lua 的 print 输出到这里。
    private static let outputCallback: xxtlua_output_fn = { pointer in
        guard let pointer else { return }
        pendingOutput.append(String(cString: pointer))
    }

    /// 跑一段 Lua 代码，返回输出行。
    @discardableResult
    func run(source: String,
             chunkName: String = "script",
             arguments: [String] = []) -> Result<[String], LuaError> {

        guard let state else { return .failure(.notInitialized) }

        LuaRuntime.pendingOutput.removeAll()

        var message = [CChar](repeating: 0, count: 4096)
        let result: Int32 = source.withCString { src in
            src.withMemoryRebound(to: CChar.self, capacity: source.utf8.count + 1) { rebound in
                chunkName.withCString { name in
                    xxtlua_run(state, rebound, source.utf8.count, name, &message, 4096)
                }
            }
        }

        let output = LuaRuntime.pendingOutput
        LuaRuntime.pendingOutput.removeAll()

        switch result {
        case 0:
            return .success(output)
        case 1:
            return .failure(.compileFailed(String(cString: message)))
        case 2:
            return .failure(.runtimeFailed(String(cString: message)))
        default:
            return .failure(.notInitialized)
        }
    }

    /// 跑一个脚本文件。
    @discardableResult
    func runFile(at url: URL) -> Result<[String], LuaError> {
        guard let data = try? Data(contentsOf: url),
              let source = String(data: data, encoding: .utf8) else {
            return .failure(.runtimeFailed("无法读取脚本文件: \(url.lastPathComponent)"))
        }
        return run(source: source, chunkName: url.lastPathComponent)
    }
}
