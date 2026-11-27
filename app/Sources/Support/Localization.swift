import Foundation
import SwiftUI

/// 应用内语言。
///
/// 原版在 GLOBAL_DEFAULTS 第一项 XXTouchInterfaceLanguage 里选界面语言，
/// 默认 system（跟随系统），可选项与原版一一对应：
/// System Default / English / 简体中文 / 繁體中文 / Tiếng Việt / 日本語 /
/// 한국어 / Español / Português (Brasil) / Русский / Français / Deutsch。
///
/// 存储在 UserDefaults（key 与原版一致），语言值本体在 BundleResources 里，
/// 这样不依赖 Combine 的部分也能直接问当前语言。
final class Localization: ObservableObject {

    /// 语言代码：system / en / zh-Hans / zh-Hant / vi / ja / ko / es / pt-BR / ru / fr / de。
    static let languages: [String] = [
        "system", "en", "zh-Hans", "zh-Hant", "vi", "ja",
        "ko", "es", "pt-BR", "ru", "fr", "de",
    ]

    /// 语言显示名（和原版一致，固定用各自语言的写法）。
    static let displayNames: [String: String] = [
        "system": "System Default",
        "en": "English",
        "zh-Hans": "简体中文",
        "zh-Hant": "繁體中文",
        "vi": "Tiếng Việt",
        "ja": "日本語",
        "ko": "한국어",
        "es": "Español",
        "pt-BR": "Português (Brasil)",
        "ru": "Русский",
        "fr": "Français",
        "de": "Deutsch",
    ]

    /// 当前生效的语言代码（system 已解析成具体语言）。
    @Published private(set) var current: String

    init() {
        current = BundleResources.currentLanguage
    }

    /// 用户选的语言（可能是 system）。
    var selected: String {
        UserDefaults.standard.string(forKey: BundleResources.languageStorageKey) ?? "system"
    }

    /// 切换语言。选了 system 就跟随系统。
    func setLanguage(_ code: String) {
        BundleResources.currentLanguage = code
        current = BundleResources.currentLanguage
        // 通知所有界面刷新
        NotificationCenter.default.post(name: .localizationChanged, object: nil)
    }

    /// 语言包的 key -> 译文。
    private var table: [String: String] {
        BundleResources.strings(language: current, name: "Localizable")
    }

    /// 取译文。缺 key 时回退到英文，再回退到 key 本身。
    func string(_ key: String) -> String {
        if let value = table[key], !value.isEmpty { return value }
        if current != "en", let value = BundleResources.strings(language: "en", name: "Localizable")[key],
           !value.isEmpty {
            return value
        }
        return key
    }
}

extension Notification.Name {
    /// 语言切换通知。
    static let localizationChanged = Notification.Name("XXTouchReplica.localizationChanged")
}

/// 全局取译文。用法：L("Files")。
func L(_ key: String) -> String {
    Localization.shared.string(key)
}

extension Localization {
    static let shared = Localization()
}
