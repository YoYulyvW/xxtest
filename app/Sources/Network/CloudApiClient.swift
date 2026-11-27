import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import CommonCrypto

/// 原版的服务端配置。全部来自 `XXTEAppDefines.plist`（已剔除非法的购买/授权项）。
struct AppDefinitions {

    /// 原版的 plist 里有的键。
    enum Key: String {
        case aliyunAppKey = "ALIYUN_APPKEY"
        case aliyunAppSecret = "ALIYUN_APPSECRERT"
        case authAPI = "AUTH_API"
        case localAPI = "LOCAL_API"
        case localHost = "LOCAL_HOST"
        case localPort = "LOCAL_PORT"
        case updateAPI = "UPDATE_API"
        case updateProduct = "UPDATE_PRODUCT"
        case mainPath = "MAIN_PATH"
        case logPath = "LOG_PATH"
        case daemonLogPath = "DAEMON_LOG_PATH"
        case daemonErrorLogPath = "DAEMON_ERROR_LOG_PATH"
        case explorerHistoryPath = "EXPLORER_HISTORY_PATH"
        case explorerInitialPath = "EXPLORER_INITIAL_PATH"
        case configFileName = "CONFIG_FILE_NAME"
        case deviceDirectoryPrefix = "DEVICE_DIRECTORY_PREFIX"
        case trustedHosts = "TRUSTED_HOSTS"
        case requiredSubdirectories = "REQUIRED_SUBDIRECTORIES"
        case availableViewer = "AVAILABLE_VIEWER"
        case availableBundleReader = "AVAILABLE_BUNDLE_READER"
        case daemonVersion = "DAEMON_VERSION"
        case productName = "PRODUCT_NAME"
        case appConnectionTimeout = "APP_CONNECTION_TIMEOUT"
        case remoteAPI = "REMOTE_API"
        case userDefaultsPath = "USER_DEFAULTS_PATH"
        case pidFileName = "PID_FILE_NAME"
        case cydiaURL = "CYDIA_URL"
        case cydiaPackage = "CYDIA_PACKAGE"
        case xxtDaemonPath = "XXT_DAEMON_PATH"
        case xxtSystemPath = "XXT_SYSTEM_PATH"
        case add1sPath = "ADD1S_PATH"
        case installerPath = "INSTALLER_PATH"
        case installerName = "INSTALLER_NAME"
        case respringCheckPath = "RESPRING_CHECK_PATH"
        case channelID = "CHANNEL_ID"
        case faq0017 = "XXTOUCH_FAQ_0017"
        case faq0018 = "XXTOUCH_FAQ_0018"
        case initialResources = "INITIAL_RESOURCES"
        case daemonName = "XXT_DAEMON_NAME"
    }

    private let raw: [String: Any]

    init(bundle: Bundle = .main) {
        var dict: [String: Any] = [:]
        if let url = bundle.url(forResource: "XXTEAppDefines", withExtension: "plist"),
           let data = try? Data(contentsOf: url),
           let parsed = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] {
            dict = parsed
        }
        self.raw = dict
    }

    func string(_ key: Key) -> String? { raw[key.rawValue] as? String }
    func double(_ key: Key) -> Double? {
        if let d = raw[key.rawValue] as? Double { return d }
        if let n = raw[key.rawValue] as? NSNumber { return n.doubleValue }
        return nil
    }
    func array(_ key: Key) -> [Any] { raw[key.rawValue] as? [Any] ?? [] }

    // MARK: - 派生

    /// 阿里云 API 网关的 AppKey / AppSecret。
    var aliyunAppKey: String { string(.aliyunAppKey) ?? "" }
    var aliyunAppSecret: String { string(.aliyunAppSecret) ?? "" }

    /// 远程 API 根地址，例如 `https://xxtouch.app/api/`。
    var authAPIBase: String { string(.authAPI) ?? "" }

    /// 本地 daemon API 根地址，例如 `http://127.0.0.1:46952/`。
    var localAPIBase: String { string(.localAPI) ?? "" }
    var localHost: String { string(.localHost) ?? "127.0.0.1" }
    var localPort: Int { Int(string(.localPort) ?? "46952") ?? 46952 }

    /// daemon 主目录：`/var/mobile/Media/1ferver`。
    var mainPath: String { string(.mainPath) ?? "/var/mobile/Media/1ferver" }
    var logPath: String { string(.logPath) ?? "log" }
    var daemonLogPath: String { string(.daemonLogPath) ?? "log/sys.log" }
    var daemonErrorLogPath: String { string(.daemonErrorLogPath) ?? "log/script_error.log" }
    var explorerInitialPath: String { string(.explorerInitialPath) ?? "lua/scripts" }
    var configFileName: String { string(.configFileName) ?? "1ferver.conf" }
    var deviceDirectoryPrefix: String { string(.deviceDirectoryPrefix) ?? "XXTouch-" }
    var daemonVersion: String { string(.daemonVersion) ?? "" }
    var productName: String { string(.productName) ?? "XXTouch" }
    var connectionTimeout: TimeInterval { double(.appConnectionTimeout) ?? 10 }
    var trustedHosts: [String] { array(.trustedHosts).compactMap { $0 as? String } }

    /// daemon 需要的子目录，原版初始化时建。
    var requiredSubdirectories: [String] { array(.requiredSubdirectories).compactMap { $0 as? String } }

    /// 原版支持的查看器列表。
    var availableViewers: [String] { array(.availableViewer).compactMap { $0 as? String } }

    /// 更新检查地址。
    var updateAPI: String { string(.updateAPI) ?? "" }
    var updateProduct: String { string(.updateProduct) ?? "xxtouch" }
}

/// 云端 API 客户端（阿里云 API 网关）。
///
/// 原版只有一个远程端点走这套签名：`device_info` 与 `bind_code`
/// （上游 MIT 源码 `Services/XXLocalNetService.m`）。签名字段全部从
/// `XXTEAppDefines.plist` 读，密钥是原版内置的 AppKey/AppSecret。
///
/// 注意：`bind_code` 属于原版的授权绑定流程，复刻版**不实现**
/// （见 `FeatureGate`），但客户端层保留，以便对接自有网关。
final class CloudApiClient {

    private let definitions: AppDefinitions
    private let signer: CloudApiSigner
    private let session: URLSession

    init(definitions: AppDefinitions = AppDefinitions()) {
        self.definitions = definitions
        self.signer = CloudApiSigner(appKey: definitions.aliyunAppKey,
                                     appSecret: definitions.aliyunAppSecret)
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = definitions.connectionTimeout
        config.timeoutIntervalForResource = definitions.connectionTimeout * 3
        self.session = URLSession(configuration: config)
    }

    /// 远程请求。返回解包后的 `data`，失败抛错。
    ///
    /// 原版的响应约定：`{"code":0,"data":{...},"message":"..."}`，
    /// `code == 0` 才算成功。
    func request(path: String,
                 method: String = "POST",
                 query: [String: String] = [:],
                 form: [String: String] = [:],
                 body: Data? = nil,
                 completion: @escaping (Result<[String: Any], Error>) -> Void) {

        guard let base = URL(string: definitions.authAPIBase),
              let full = URL(string: path, relativeTo: base),
              let host = full.host else {
            completion(.failure(CloudApiError.badURL))
            return
        }

        var request = URLRequest(url: full)
        request.httpMethod = method

        let headers = signer.headers(method: method,
                                     host: host,
                                     path: full.path,
                                     query: query,
                                     form: form.isEmpty ? nil : form,
                                     body: body,
                                     requestContentType: body == nil
                                        ? "application/x-www-form-urlencoded; charset=UTF-8"
                                        : "application/octet-stream; charset=UTF-8",
                                     acceptContentType: "application/json")

        // 原版把签完的头写回请求时用 ISO-8859-1 编码，这里同样处理
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.setValue(CloudApiSigner.signatureHeaderNames(headers),
                         forHTTPHeaderField: CloudApiSigner.Header.caSignatureHeaders)

        if let body {
            request.httpBody = body
        } else if !form.isEmpty {
            request.httpBody = CloudApiSigner.buildFormBody(form)
        }

        session.dataTask(with: request) { data, response, error in
            if let error {
                completion(.failure(error))
                return
            }
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                let msg = http.allHeaderFields["X-Ca-Error-Message"] as? String ?? "HTTP \(http.statusCode)"
                completion(.failure(CloudApiError.server(status: http.statusCode, message: msg)))
                return
            }
            guard let data, !data.isEmpty else {
                completion(.failure(CloudApiError.emptyResponse))
                return
            }
            guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                completion(.failure(CloudApiError.badJSON))
                return
            }
            let code = (json["code"] as? NSNumber)?.intValue ?? -1
            guard code == 0 else {
                let msg = json["message"] as? String ?? "code=\(code)"
                completion(.failure(CloudApiError.server(status: code, message: msg)))
                return
            }
            let payload = json["data"] as? [String: Any] ?? [:]
            completion(.success(payload))
        }.resume()
    }

    /// 原版的 `device_info`：取设备授权信息（过期时间、服务器时间）。
    /// 参数来自设备信息，`sign` 是这些参数的 SHA1。
    func deviceInfo(device: DeviceIdentity,
                    completion: @escaping (Result<[String: Any], Error>) -> Void) {
        var form: [String: String] = [
            "did": device.uniqueID,
            "sv": device.systemVersion,
            "v": device.softwareVersion,
            "dt": device.deviceType,
            "ts": String(Int(Date().timeIntervalSince1970)),
            "sn": device.serialNumber,
        ]
        form["sign"] = CloudApiClient.sha1Hex(CloudApiClient.queryString(form))
        request(path: "device_info", form: form, completion: completion)
    }

    static func queryString(_ params: [String: String]) -> String {
        params.keys.sorted().map { "\($0)=\(params[$0] ?? "")" }.joined(separator: "&")
    }

    /// SHA1 十六进制。Swift 5 的 CryptoKit 没有 SHA1，用 CommonCrypto。
    static func sha1Hex(_ string: String) -> String {
        let data = Data(string.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        data.withUnsafeBytes { buffer in
            _ = CC_SHA1(buffer.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// 云端 API 错误。
enum CloudApiError: LocalizedError {
    case badURL
    case badJSON
    case emptyResponse
    case server(status: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "接口地址无效"
        case .badJSON: return "返回不是合法 JSON"
        case .emptyResponse: return "返回为空"
        case .server(let status, let message): return "服务端错误 \(status): \(message)"
        }
    }
}
