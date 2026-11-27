import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 本地 daemon（`1ferver`）HTTP 客户端。
///
/// 原版的所有设备操作都走本地 daemon：
/// `XXTEAppDefines.plist` 的 `LOCAL_API = http://127.0.0.1:46952/`，POST + JSON。
/// 上游 MIT 源码 `Services/XXLocalNetService.m` 里能看到的端点，
/// 以及 1.3.8 二进制里的动作名（`native_strings_find` 扫出来的），
/// 合并成下表。
///
/// 端点清单（实测自二进制与上游源码）：
/// - `deviceinfo`          设备信息
/// - `device_auth_info`    授权信息（过期时间/服务器时间）
/// - `select_script_file`  选脚本
/// - `get_selected_script_file` 取当前脚本
/// - `launch_script_file`  运行脚本
/// - `down_script`         停止脚本
/// - `open_remote_access`  开远控
/// - `close_remote_access` 关远控
/// - `is_remote_access_opened` 远控状态
/// - `get_startup_conf` / `set_startup_run_on` / `set_startup_run_off`
/// - `get_user_conf` / `set_user_conf`
/// - `get_volume_action_conf`
/// - `encript_file` / `decrypt`
/// - `get_file_attribs`
/// - `cert_info`
/// - `clear_app_data`
final class DaemonClient {

    /// 原版的动作名。原样发给 daemon。
    enum Action: String {
        case deviceInfo = "deviceinfo"
        case deviceAuthInfo = "device_auth_info"
        case selectScriptFile = "select_script_file"
        case getSelectedScriptFile = "get_selected_script_file"
        case launchScriptFile = "launch_script_file"
        case downScript = "down_script"
        case openRemoteAccess = "open_remote_access"
        case closeRemoteAccess = "close_remote_access"
        case isRemoteAccessOpened = "is_remote_access_opened"
        case getStartupConf = "get_startup_conf"
        case setStartupRunOn = "set_startup_run_on"
        case setStartupRunOff = "set_startup_run_off"
        case getUserConf = "get_user_conf"
        case setUserConf = "set_user_conf"
        case getVolumeActionConf = "get_volume_action_conf"
        case encriptFile = "encript_file"
        case getFileAttribs = "get_file_attribs"
        case certInfo = "cert_info"
        case clearAppData = "clear_app_data"
        case isRunning = "is_running"
    }

    private let definitions: AppDefinitions
    private let session: URLSession

    init(definitions: AppDefinitions = AppDefinitions()) {
        self.definitions = definitions
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = definitions.connectionTimeout
        config.timeoutIntervalForResource = definitions.connectionTimeout * 3
        self.session = URLSession(configuration: config)
    }

    /// daemon 是否在跑。daemon 没装/没启动时所有接口都会连接失败。
    var isAvailable: Bool {
        guard let url = URL(string: definitions.localAPIBase) else { return false }
        return url.host != nil
    }

    /// 调用一个 daemon 动作。
    ///
    /// 原版的响应约定：`{"code":0,"data":...,"message":""}`，`code == 0` 成功。
    func call(_ action: Action,
              parameters: [String: Any] = [:],
              completion: @escaping (Result<[String: Any], Error>) -> Void) {

        guard let url = URL(string: definitions.localAPIBase + action.rawValue) else {
            completion(.failure(DaemonError.badURL))
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = definitions.connectionTimeout
        if !parameters.isEmpty,
           let body = try? JSONSerialization.data(withJSONObject: parameters) {
            request.httpBody = body
        }

        session.dataTask(with: request) { data, response, error in
            if let error {
                completion(.failure(error))
                return
            }
            guard let data, !data.isEmpty else {
                completion(.failure(DaemonError.emptyResponse))
                return
            }
            guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                completion(.failure(DaemonError.badJSON))
                return
            }
            let code = (json["code"] as? NSNumber)?.intValue ?? -1
            guard code == 0 else {
                let msg = json["message"] as? String ?? "code=\(code)"
                completion(.failure(DaemonError.server(code: code, message: msg)))
                return
            }
            let payload = json["data"] as? [String: Any] ?? [:]
            completion(.success(payload))
        }.resume()
    }

    /// 运行一个脚本。原版带 `envp.XXTOUCH_LAUNCH_VIA = "APPLICATION"`。
    func launchScript(path: String,
                      completion: @escaping (Result<[String: Any], Error>) -> Void) {
        call(.launchScriptFile, parameters: [
            "filename": path,
            "envp": ["XXTOUCH_LAUNCH_VIA": "APPLICATION"],
        ], completion: completion)
    }

    /// 停止当前脚本。
    func stopScript(completion: @escaping (Result<[String: Any], Error>) -> Void) {
        call(.downScript, completion: completion)
    }

    /// 读设备信息。
    func deviceInfo(completion: @escaping (Result<[String: Any], Error>) -> Void) {
        call(.deviceInfo, completion: completion)
    }

    /// 远控开关。
    func setRemoteAccess(_ open: Bool,
                         completion: @escaping (Result<[String: Any], Error>) -> Void) {
        call(open ? .openRemoteAccess : .closeRemoteAccess, completion: completion)
    }
}

/// daemon 错误。
enum DaemonError: LocalizedError {
    case badURL
    case badJSON
    case emptyResponse
    case server(code: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "daemon 地址无效"
        case .badJSON: return "daemon 返回不是合法 JSON"
        case .emptyResponse: return "daemon 返回为空"
        case .server(let code, let message): return "daemon 错误 \(code): \(message)"
        }
    }
}
