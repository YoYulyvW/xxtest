import Foundation

/// 设置的读写。
///
/// 原版把设置存 UserDefaults，key 和默认值全在
/// `en.lproj/XXTEBuiltInDefaults.plist` 里。这里照抄那套 key，
/// 值仍走 UserDefaults，行为一致。
@MainActor
final class SettingsModel: ObservableObject {
    @Published private(set) var sections: [SettingSection] = []
    @Published private(set) var values: [String: Any] = [:]

    /// 原版主题色：主蓝 `#3FA9E2`（从 Assets.car 与设置页观测），
    /// 设置栏另有一个蓝 `#3498db`。
    let accentColor = Color(red: 0x3F / 255, green: 0xA9 / 255, blue: 0xE2 / 255)

    private let defaults = UserDefaults.standard

    init() {
        sections = ObservedSettings.load()
        loadValues()
    }

    /// 设置项的默认值也来自那份 plist，这里读回来做初始值。
    private func loadValues() {
        guard let url = Bundle.main.url(forResource: "XXTEBuiltInDefaults", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let top = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return }
        for (_, rows) in top where rows is [[String: Any]] {
            for row in rows as! [[String: Any]] {
                guard let key = row["key"] as? String else { continue }
                if defaults.object(forKey: key) == nil, let fallback = row["default"] {
                    defaults.set(fallback, forKey: key)
                }
                values[key] = defaults.object(forKey: key) ?? row["default"]
            }
        }
    }

    func value(for key: String) -> Any? { values[key] }

    func bool(for key: String) -> Bool {
        if let b = values[key] as? Bool { return b }
        if let i = values[key] as? Int { return i != 0 }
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
        guard case .picker(let options) = row?.control, options.indices.contains(displayIndex) else { return }
        let stored = rawValues(for: key)[displayIndex]
        defaults.set(stored, forKey: key)
        values[key] = stored
        objectWillChange.send()
    }

    /// 当前 picker 选项的下标。
    func pickerIndex(for key: String) -> Int {
        let row = sections.flatMap(\.rows).first { $0.key == key }
        guard case .picker(let options) = row?.control else { return 0 }
        let raw = rawValues(for: key)
        let current = values[key]
        if let idx = raw.firstIndex(where: { ($0 as? NSObject) == (current as? NSObject) }) { return idx }
        return 0
    }

    /// 行内 `values` 数组（存储值），没有就用 options。
    private func rawValues(for key: String) -> [Any] {
        guard let url = Bundle.main.url(forResource: "XXTEBuiltInDefaults", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let top = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return [] }
        for (_, rows) in top where rows is [[String: Any]] {
            for row in rows as! [[String: Any]] where (row["key"] as? String) == key {
                if let v = row["values"] as? [Any] { return v }
            }
        }
        return []
    }

    // MARK: 常用的具名开关（对应原版 key）

    var showHomeEntry: Bool { bool(for: "XXTExplorerViewEntryHomeEnabledKey") }
    var hideDotFiles: Bool { bool(for: "XXTExplorerViewEntryListHideDotItemKey") }
    var hideOperationLabel: Bool { bool(for: "XXTExplorerViewEntryHideOperationLabelKey") }
    var allowsImportFromAlbum: Bool { bool(for: "XXTExplorerAllowsImportFromAlbum") }
    var fixFileOwnerAutomatically: Bool { bool(for: "XXTExplorerFixFileOwnerAutomaticallyKey") }
}
