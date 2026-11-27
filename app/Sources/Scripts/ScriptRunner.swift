import Foundation
import Combine

/// 脚本执行器。
///
/// 原版的脚本有两条路：
/// 1. **daemon 跑**（正路）：POST launch_script_file 到 http://127.0.0.1:46952/，
///    daemon 用它完整的 Lua 环境执行，支持 touch/screen/proc 等 XXTouch 专有扩展。
/// 2. **app 内跑**（兜底）：复刻版内置标准 Lua 5.3.6，纯 Lua 可跑，没有专有扩展。
///
/// **原版 daemon 的试用限制**
///
/// 1.3.8 的 daemon 联网校验授权：未激活时给一个试用期限（用户实测 5 分钟），
/// 到点用 'Could not start trial expiry alert' 那个计时器停掉脚本。
/// 上游 MIT 版 daemon（3.0.1）的 /device_auth_info 直接返回 distantFuture（永不过期），
/// 说明这个限制是 1.3.8 加的云端校验，不是本地常量。
///
/// 复刻版的对策：**默认不用 daemon 跑脚本**，用内置 Lua 自己跑，
/// 不经过 daemon 的试用计时器，因此没有时间限制。
/// 代价是没有 touch/screen/proc 这些专有扩展——那些扩展本来就依赖越狱 daemon，
/// 没有 daemon 时无论如何都调不到。
/// 需要 XXTouch 专有扩展时，可以显式切到 daemon 模式（会受 daemon 侧限制）。
final class ScriptRunner: ObservableObject {

    /// 执行方式。
    enum Mode: String {
        /// 用内置 Lua 运行时执行（纯 Lua，无时间限制）
        case builtin
        /// 通过本地 daemon 执行（有完整 XXTouch 扩展，但受 daemon 侧授权/试用限制）
        case daemon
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

    /// 是否优先用 daemon 跑。默认 false —— 避开 daemon 的试用时限。
    @Published var preferDaemon: Bool {
        didSet { UserDefaults.standard.set(preferDaemon, forKey: ScriptRunner.preferDaemonKey) }
    }
    static let preferDaemonKey = "XXTouchReplica.preferDaemon"

    private let daemon: DaemonClient
    private let definitions: AppDefinitions
    private var runtime: LuaRuntime?

    init(definitions: AppDefinitions = AppDefinitions(), daemon: DaemonClient? = nil) {
        self.definitions = definitions
        self.daemon = daemon ?? DaemonClient(definitions: definitions)
        self.runtime = LuaRuntime()
        self.preferDaemon = UserDefaults.standard.object(forKey: ScriptRunner.preferDaemonKey) as? Bool ?? false
    }

    /// daemon 是否可用。用来决定 UI 上显示哪个提示。
    var daemonAvailable: Bool { daemon.isAvailable }

    /// 脚本搜索目录。原版从 MAIN_PATH 下找脚本。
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
    /// - Parameter preferDaemon: 传 nil 用当前设置（默认内置 Lua）。
    ///   true 表示走 daemon（会用上 XXTouch 专有扩展，但也受 daemon 侧授权限制）。
    func run(scriptAt url: URL, preferDaemon: Bool? = nil) -> RunResult {
        isRunning = true
        defer { isRunning = false }

        let useDaemon = preferDaemon ?? self.preferDaemon
        if useDaemon {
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

    /// 停止当前脚本。只有 daemon 跑起来的脚本才停得掉；
    /// 内置运行时跑的是同步调用，会自己跑完。
    func stop(completion: ((Result<Void, Error>) -> Void)? = nil) {
        daemon.stopScript { outcome in
            completion?(outcome.map { _ in () })
        }
    }
}
