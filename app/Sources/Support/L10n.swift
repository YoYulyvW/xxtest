import Foundation

/// 取译文（不依赖 SwiftUI 的部分）。
///
/// 语言表在 BundleResources 里按 \`<lang>.lproj/Localizable.strings\` 读。
/// 界面层的 Localization（ObservableObject）只是它的 UI 包装。
enum L10n {

    /// 当前语言。
    static var currentLanguage: String { BundleResources.currentLanguage }

    /// 语言表缓存。按语言缓存，避免每次取译文都读盘。
    private static var cache: [String: [String: String]] = [:]

    /// 语言包。
    static func table(_ language: String) -> [String: String] {
        if let cached = cache[language] { return cached }
        let loaded = BundleResources.strings(language: language, name: "Localizable")
        cache[language] = loaded
        return loaded
    }

    /// 取译文。缺 key 时回退到英文，再回退到 key 本身。
    static func string(_ key: String, language: String? = nil) -> String {
        let lang = language ?? currentLanguage
        if let value = table(lang)[key], !value.isEmpty { return value }
        if lang != "en", let value = table("en")[key], !value.isEmpty { return value }
        return key
    }
}

/// 全局取译文。用法：L("Files")。
func L(_ key: String) -> String {
    L10n.string(key)
}
