import Foundation

/// 按语言显式查找 bundle 里的资源。
///
/// 原版的语言包是标准 iOS 布局：<lang>.lproj/Localizable.strings、
/// <lang>.lproj/XXTEBuiltInDefaults.plist，每个语言目录里都是完整的对应语言版本。
///
/// Bundle.url(forResource:withExtension:) 只找 bundle 根目录那一份，
/// 不会去 .lproj 里按当前语言挑；NSLocalizedString 只能用系统的应用级语言偏好，
/// 没法做应用内切换。所以这里自己按路径找，行为完全可控。
enum BundleResources {

    /// app bundle 根目录。
    static var bundleURL: URL { Bundle.main.bundleURL }

    /// 支持的语言。原版有这些语言目录（Base 除外）。
    static let supportedLanguages = [
        "zh-Hans", "zh-Hant", "en", "ja", "ko",
        "de", "fr", "es", "ru", "vi", "pt-BR",
    ]

    /// 界面语言选择的存储 key。与原版的 XXTouchInterfaceLanguage 一致。
    static let languageStorageKey = "XXTouchInterfaceLanguage"

    /// 当前界面语言。存在 UserDefaults 里（和原版同一套 key）。
    /// system 表示跟随系统。
    static var currentLanguage: String {
        get {
            let stored = UserDefaults.standard.string(forKey: languageStorageKey) ?? "system"
            return resolve(stored)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: languageStorageKey)
        }
    }

    /// 把 system 解析成具体语言。
    static func resolve(_ code: String) -> String {
        if code == "system" { return deviceLanguage }
        return code
    }

    /// 设备当前语言。
    ///
    /// Locale.preferredLanguages 给的是 "zh-Hans-CN"、"en-US" 这种带地区的形式，
    /// 要映射到 bundle 里的语言目录名。
    static var deviceLanguage: String {
        for candidate in Locale.preferredLanguages {
            if let hit = match(candidate) { return hit }
        }
        return "en"
    }

    /// 把一个语言标识映射到支持的语言目录名。
    ///
    /// 规则：
    /// - 精确匹配（zh-Hans / pt-BR / ja）
    /// - 语言 + script（zh-Hans-CN -> zh-Hans）
    /// - 繁体地区归 zh-Hant（zh-Hant-TW / zh-TW / zh-HK / zh-MO）
    /// - 其余中文归 zh-Hans
    /// - 语言代码前缀匹配（pt -> pt-BR）
    static func match(_ candidate: String) -> String? {
        let parts = candidate.split(separator: "-").map(String.init)
        guard let language = parts.first?.lowercased() else { return nil }

        // 1) 精确匹配原版语言目录名
        for supported in supportedLanguages {
            if supported.caseInsensitiveCompare(candidate) == .orderedSame { return supported }
        }

        // 2) 语言 + script：zh-Hans-CN -> zh-Hans
        if parts.count >= 2 {
            let script = parts[1]
            if script.count == 4 {
                let normalized = script.prefix(1).uppercased() + script.dropFirst().lowercased()
                let candidate2 = "\(language)-\(normalized)"
                if supportedLanguages.contains(candidate2) { return candidate2 }
            }
        }

        // 3) 繁体地区
        if language == "zh" {
            let upper = candidate.uppercased()
            let traditional = upper.contains("-TW") || upper.contains("-HK") || upper.contains("-MO")
                || upper.contains("HANT")
            return traditional ? "zh-Hant" : "zh-Hans"
        }

        // 4) 语言代码前缀匹配：pt -> pt-BR，en -> en
        if let hit = supportedLanguages.first(where: {
            $0.lowercased() == language
        }) {
            return hit
        }
        if let hit = supportedLanguages.first(where: {
            $0.lowercased().hasPrefix(language + "-")
        }) {
            return hit
        }
        return nil
    }

    /// 某个语言目录下的文件 URL。
    static func url(language: String, name: String, extension ext: String) -> URL? {
        let candidate = bundleURL
            .appendingPathComponent("\(language).lproj")
            .appendingPathComponent("\(name).\(ext)")
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }

    /// 读某个语言目录下的 plist。
    static func plist(language: String, name: String) -> [String: Any]? {
        guard let url = url(language: language, name: name, extension: "plist"),
              let data = try? Data(contentsOf: url),
              let top = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        else { return nil }
        return top
    }

    /// 读某个语言目录下的 strings。
    static func strings(language: String, name: String) -> [String: String] {
        guard let url = url(language: language, name: name, extension: "strings"),
              let data = try? Data(contentsOf: url),
              let top = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: String]
        else { return [:] }
        return top
    }
}
