import Foundation
import CommonCrypto

/// 阿里云 API 网关（CloudAPI）请求签名。
///
/// 原版的 `XXTECloudApiSdk` 就是阿里云 API 网关的官方 Objective-C 例子
/// （上游 MIT 源码 `Libraries/CloudApiSdk/`，User-Agent 硬编码为
/// `ALIYUN-OBJECTC-DEMO`）。这套签名算法与阿里云 SDK 完全一致：
///
/// - 参与签名的头只有 `X-Ca-` 前缀的那些
/// - 待签串 = METHOD + LF + Accept + LF + Content-MD5 + LF + Content-Type + LF
///            + Date + LF + (所有 X-Ca- 头按字母序 "key:value" + LF) + Resource
/// - Resource = path + "?" + 排序后的 "key=value&key=value"
/// - 签名 = Base64(HMAC-SHA256(APP_SECRET, 待签串))
///
/// 证据：`XXTEAppDefines.plist` 里的 `ALIYUN_APPKEY=23559128`、
/// `ALIYUN_APPSECRERT=5f3cadc6a99078eb0ef3b5dccec5fec7`、
/// `AUTH_API=https://xxtouch.app/api/`。
struct CloudApiSigner {

    /// 参与签名的头前缀。只有这个前缀的头才进签名串。
    static let caHeaderPrefix = "X-Ca-"
    static let caVersion = "1"
    static let userAgent = "ALIYUN-OBJECTC-DEMO"

    let appKey: String
    let appSecret: String

    // MARK: - 头名

    enum Header {
        static let accept = "Accept"
        static let contentMD5 = "Content-MD5"
        static let contentType = "Content-Type"
        static let userAgent = "User-Agent"
        static let date = "Date"
        static let host = "Host"

        static let caSignature = "X-Ca-Signature"
        static let caSignatureHeaders = "X-Ca-Signature-Headers"
        static let caTimestamp = "X-Ca-Timestamp"
        static let caNonce = "X-Ca-Nonce"
        static let caKey = "X-Ca-Key"
        static let caVersion = "X-Ca-Version"
    }

    /// 生成带签名的请求头。
    ///
    /// - Parameters:
    ///   - method: HTTP 方法
    ///   - host: 主机名（不含协议、不含路径）
    ///   - path: 请求路径，如 `/api/device_info`
    ///   - query: query 参数
    ///   - form: 表单参数，会拼进 body 也参与签名
    ///   - body: 二进制 body（非表单时用，会算 Content-MD5）
    ///   - requestContentType: 请求 Content-Type
    ///   - acceptContentType: 响应 Content-Type
    func headers(method: String,
                 host: String,
                 path: String,
                 query: [String: String] = [:],
                 form: [String: String]? = nil,
                 body: Data? = nil,
                 requestContentType: String = "application/x-www-form-urlencoded; charset=UTF-8",
                 acceptContentType: String = "application/json; charset=UTF-8") -> [String: String] {

        var headers: [String: String] = [:]

        // 时间戳：原版用 RFC1123 格式，locale 固定 en_US
        headers[Header.date] = CloudApiSigner.rfc1123Date()
        // 毫秒时间戳
        headers[Header.caTimestamp] = String(format: "%.0f", Date().timeIntervalSince1970 * 1000)
        // 防重放 nonce，15 分钟内唯一
        headers[Header.caNonce] = UUID().uuidString
        headers[Header.userAgent] = CloudApiSigner.userAgent
        headers[Header.host] = host
        headers[Header.caKey] = appKey
        headers[Header.caVersion] = CloudApiSigner.caVersion
        headers[Header.contentType] = requestContentType
        headers[Header.accept] = acceptContentType

        // 二进制 body 要带 Content-MD5
        if let body, form == nil {
            headers[Header.contentMD5] = CloudApiSigner.md5Base64(body)
        }

        headers[Header.caSignature] = signature(method: method,
                                                headers: headers,
                                                path: path,
                                                query: query,
                                                form: form)
        return headers
    }

    /// 计算签名。
    func signature(method: String,
                   headers: [String: String],
                   path: String,
                   query: [String: String],
                   form: [String: String]?) -> String {
        var toSign = ""
        toSign += method + "\n"
        toSign += headers[Header.accept] ?? ""
        toSign += "\n"
        toSign += headers[Header.contentMD5] ?? ""
        toSign += "\n"
        toSign += headers[Header.contentType] ?? ""
        toSign += "\n"
        toSign += headers[Header.date] ?? ""
        toSign += "\n"
        toSign += CloudApiSigner.buildSignedHeaders(headers)
        toSign += CloudApiSigner.buildResource(path: path, query: query, form: form)
        return CloudApiSigner.hmacSha256Base64(key: appSecret, data: toSign)
    }

    /// 参与签名的 X-Ca- 头，按字母序拼成 "key:value\n"。
    /// 同时要写回 `X-Ca-Signature-Headers` 告诉服务端哪些头参与了签名。
    static func buildSignedHeaders(_ headers: [String: String]) -> String {
        let names = headers.keys
            .filter { $0.hasPrefix(caHeaderPrefix) }
            .sorted()
        return names.map { "\($0):\(headers[$0] ?? "")\n" }.joined()
    }

    /// `X-Ca-Signature-Headers` 的值：参与签名的头名，逗号分隔。
    static func signatureHeaderNames(_ headers: [String: String]) -> String {
        headers.keys
            .filter { $0.hasPrefix(caHeaderPrefix) }
            .sorted()
            .joined(separator: ",")
    }

    /// Resource：path + "?" + 排序后的 key=value。
    static func buildResource(path: String, query: [String: String], form: [String: String]?) -> String {
        var parameters: [String: String] = [:]
        parameters.merge(query) { _, new in new }
        if let form { parameters.merge(form) { _, new in new } }
        guard !parameters.isEmpty else { return path }
        let sorted = parameters.keys.sorted()
        let queryString = sorted.map { "\($0)=\(parameters[$0] ?? "")" }.joined(separator: "&")
        return path + "?" + queryString
    }

    /// 表单 body：key=value&key=value，参数按字母序。
    static func buildFormBody(_ form: [String: String]) -> Data? {
        guard !form.isEmpty else { return nil }
        let sorted = form.keys.sorted()
        let s = sorted.map { "\($0)=\(form[$0] ?? "")" }.joined(separator: "&")
        return s.data(using: .utf8)
    }

    // MARK: - 加密

    /// HMAC-SHA256 后 Base64。原版用 CommonCrypto 的 CCHmac，这里同款。
    static func hmacSha256Base64(key: String, data: String) -> String {
        let keyData = Array(key.utf8)
        let dataBytes = Array(data.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        keyData.withUnsafeBytes { keyBuffer in
            dataBytes.withUnsafeBytes { dataBuffer in
                CCHmac(CCHmacAlgorithm(kCCHmacAlgSHA256),
                       keyBuffer.baseAddress, keyData.count,
                       dataBuffer.baseAddress, dataBytes.count,
                       &digest)
            }
        }
        return Data(digest).base64EncodedString()
    }

    /// MD5 后 Base64。原版的 Content-MD5 头就是这个。
    static func md5Base64(_ data: Data) -> String {
        var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        data.withUnsafeBytes { buffer in
            _ = CC_MD5(buffer.baseAddress, CC_LONG(data.count), &digest)
        }
        return Data(digest).base64EncodedString()
    }

    /// RFC1123 格式的日期，例如 "Sat, 28 Nov 2026 02:03:39 GMT"。
    static func rfc1123Date(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss z"
        return formatter.string(from: date)
    }
}
