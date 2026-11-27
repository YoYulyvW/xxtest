import Foundation

/// 脚本执行器。
///
/// 原版的脚本有两条路：
/// 1. **daemon 跑**（正路）：`XXLocalNetService` POST `launch_script_file` 到
///    `http://127.0.0.1:46952/`，daemon 用它完整的 Lua 环境执行，
///    支持 touch/screen/proc 等 XXTouch 专有扩展。
/// 2. **app 内跑**（兜底）：复刻版内置标准 Lua 5.3.6，
///    能跑纯 Lua 脚本，但没有 XXTouch 专有扩展。
///
/// 优先走 daemon，daemon 不可用时退回内置运行时，并明确告诉用户退化到了哪条路。
final class ScriptRunner: ObservableObject {

    /// 执行方式。
    enum Mode: String {
        /// 通过本地 daemon 执行（有完整 XXTouch 扩展）
        case daemon
        /// 用内置 Lua 运行时执行（纯 Lua）
        case builtin
    }

    /// 一次执行的结果。
    struct RunResult {
        let mode: Mode
        let output: [String]
        let error: String?
    }

    @Published private(set) var isRunning = false
    @Published private(set) var lastOutput: [String] = []
    @Published private(set) var lastError: String?
    @Published private(set) var lastMode: Mode = .builtin

    private let daemon: DaemonClient
    private let definitions: AppDefinitions
    private var runtime: LuaRuntime?

    init(definitions: AppDefinitions = AppDefinitions(), daemon: DaemonClient? = nil) {
        self.definitions = definitions
        self.daemon = daemon ?? DaemonClient(definitions: definitions)
        self.runtime = LuaRuntime()
    }

    /// daemon 是否可用。用来决定 UI 上显示哪个提示。
    var daemonAvailable: Bool { daemon.isAvailable }

    /// 脚本搜索目录。原版从 `MAIN_PATH` 下找脚本。
    var scriptRoots: [URL] {
        let main = URL(fileURLWithPath: definitions.mainPath)
        return [
            main.appendingPathComponent("lua/scripts"),
            main.appendingPathComponent("scripts"),
            main,
            URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Documents"),
        ]
    }

    /// 列出所有 .lua 脚本。
    func listScripts() -> [URL] {
        var found: [URL] = []
        for root in scriptRoots {
            guard let e = FileManager.default.enumerator(atPath: root.path) else { continue }
            for case let path as String in e where path.hasSuffix(".lua") {
                found.append(root.appendingPathComponent(path))
                if found.count > 500 { break }
            }
            if !found.isEmpty { break }
        }
        return found.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// 运行脚本。
    ///
    /// - Parameter preferDaemon: 优先走 daemon；daemon 失败时是否退回内置运行时。
    func run(scriptAt url: URL, preferDaemon: Bool = true) -> RunResult {
        isRunning = true
        defer { isRunning = false }

        if preferDaemon {
            let result = runViaDaemon(url)
            switch result {
            case .success(let value):
                lastMode = .daemon
                lastOutput = value.output
                lastError = nil
                return RunResult(mode: .daemon, output: value.output, error: nil)
            case .failure(let error):
                // daemon 不在（连接被拒/超时）才退回内置运行时；
                // daemon 明确报错（比如脚本本身出错）就直接报，不重复跑。
                let nsError = error as NSError
                let connectionIssue = nsError.domain == NSURLErrorDomain
                if connectionIssue {
                    let builtin = runViaBuiltin(url)
                    lastMode = .builtin
                    lastOutput = builtin.output
                    lastError = builtin.error
                    return RunResult(mode: .builtin, output: builtin.output, error: builtin.error)
                }
                lastMode = .daemon
                lastOutput = []
                lastError = error.localizedDescription
                return RunResult(mode: .daemon, output: [], error: error.localizedDescription)
            }
        }

        let builtin = runViaBuiltin(url)
        lastMode = .builtin
        lastOutput = builtin.output
        lastError = builtin.error
        return RunResult(mode: .builtin, output: builtin.output, error: builtin.error)
    }

    /// daemon 返回的结果。用 class 盒子装，因为闭包里改 var 在并发检查下会被拦。
    private final class Box: @unchecked Sendable {
        var value: Result<(output: [String], error: String?), Error> = .failure(DaemonError.badJSON)
    }

    private func runViaDaemon(_ url: URL) -> Result<(output: [String], error: String?), Error> {
        let box = Box()
        let semaphore = DispatchSemaphore(value: 0)
        daemon.launchScript(path: url.path) { outcome in
            switch outcome {
            case .success(let data):
                let stdout = data["stdout"] as? String ?? ""
                let stderr = data["stderr"] as? String ?? ""
                let output: [String] = stdout.isEmpty
                    ? (stderr.isEmpty ? [] : stderr.split(separator: "\n").map(String.init))
                    : stdout.split(separator: "\n").map(String.init)
                box.value = .success((output: output, error: nil))
            case .failure(let error):
                box.value = .failure(error)
            }
            semaphore.signal()
        }
        // daemon 在本机，超时时间给足
        _ = semaphore.wait(timeout: .now() + (definitions.connectionTimeout + 2))
        return box.value
    }

    private func runViaBuiltin(_ url: URL) -> (output: [String], error: String?) {
        guard let runtime else {
            return ([], L("Lua 运行时不可用"))
        }
        switch runtime.runFile(at: url) {
        case .success(let lines):
            return (lines, nil)
        case .failure(let error):
            return ([], error.localizedDescription)
        }
    }

    /// 停止当前脚本（只有 daemon 跑得起来才有效）。
    func stop(completion: ((Result<Void, Error>) -> Void)? = nil) {
        daemon.stopScript { outcome in
            completion?(outcome.map { _ in () })
        }
    }
}
