import Foundation
import Combine
import SwiftUI
import UIKit

/// 设置的读写。
///
/// 原版把设置存 UserDefaults，key 和默认值全在
/// `en.lproj/XXTEBuiltInDefaults.plist` 里。这里照抄那套 key，
/// 值仍走 UserDefaults，行为一致。
final class SettingsModel: ObservableObject {
    @Published private(set) var sections: [SettingSection] = []
    @Published private(set) var values: [String: Any] = [:]

    /// 原版主题色：主蓝 `#3FA9E2`（观察自 Assets.car 与设置页），
    /// 设置栏另有一个蓝 `#3498db`。
    let accentColor = Color(red: 0x3F / 255, green: 0xA9 / 255, blue: 0xE2 / 255)

    private let defaults = UserDefaults.standard

    /// 当前界面语言。语言切换时要重读设置表。
    private var language: String = BundleResources.currentLanguage

    init() {
        sections = ObservedSettings.load(language: language)
        loadValues()
        // 语言切换后重读整个设置表（标题、说明、选项都是语言相关的）
        NotificationCenter.default.addObserver(forName: .localizationChanged, object: nil, queue: .main) { [weak self] _ in
            self?.reloadForLanguage()
        }
    }

    /// 语言切换后重读。
    func reloadForLanguage() {
        language = BundleResources.currentLanguage
        sections = ObservedSettings.load(language: language)
        loadValues()
        objectWillChange.send()
    }

    /// 设置项的默认值也来自那份 plist，这里读回来做初始值。
    private func loadValues() {
        for section in sections {
            for row in section.rows {
                if defaults.object(forKey: row.key) == nil,
                   let fallback = ObservedSettings.defaultValue(for: row.key, language: language) {
                    defaults.set(fallback, forKey: row.key)
                }
                values[row.key] = defaults.object(forKey: row.key)
                    ?? ObservedSettings.defaultValue(for: row.key, language: language)
                    ?? false
            }
        }
    }

    func value(for key: String) -> Any? { values[key] }

    func bool(for key: String) -> Bool {
        if let b = values[key] as? Bool { return b }
        if let i = values[key] as? Int { return i != 0 }
        if let d = values[key] as? Double { return d != 0 }
        return false
    }

    /// 开关写回。
    func setBool(_ on: Bool, for key: String) {
        defaults.set(on, forKey: key)
        values[key] = on
        objectWillChange.send()
    }

    /// 单选写回。原版 picker 的 `options` 是显示文案，
    /// 同一行里的 `values` 才是实际存储值；两者按下标对应。
    func setPicker(_ displayIndex: Int, for key: String) {
        let row = sections.flatMap(\.rows).first { $0.key == key }
        guard let row, row.storedValues.indices.contains(displayIndex) else { return }
        let stored = row.storedValues[displayIndex]
        defaults.set(stored.raw, forKey: key)
        values[key] = stored.raw
        objectWillChange.send()
    }

    /// 当前 picker 选项的下标。
    func pickerIndex(for key: String) -> Int {
        let row = sections.flatMap(\.rows).first { $0.key == key }
        guard let row else { return 0 }
        guard let current = values[key] else { return 0 }
        let currentValue = StoredValue(current)
        if let idx = row.storedValues.firstIndex(where: { $0.sameAs(currentValue) }) {
            return idx
        }
        return 0
    }

    // MARK: 常用的具名开关（对应原版 key）

    var showHomeEntry: Bool { bool(for: "XXTExplorerViewEntryHomeEnabledKey") }
    var hideDotFiles: Bool { bool(for: "XXTExplorerViewEntryListHideDotItemKey") }
    var hideOperationLabel: Bool { bool(for: "XXTExplorerViewEntryHideOperationLabelKey") }
    var allowsImportFromAlbum: Bool { bool(for: "XXTExplorerAllowsImportFromAlbum") }
    var fixFileOwnerAutomatically: Bool { bool(for: "XXTExplorerFixFileOwnerAutomaticallyKey") }
}
