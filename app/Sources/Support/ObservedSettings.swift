import Foundation

/// plist 里的一个存储值。原版的 values 字段可能是 Int、Double 或 String，
/// 这里统一包一层，既能 Hash 也能原样写回 UserDefaults。
enum StoredValue: Hashable {
    case bool(Bool)
    case int(Int)
    case double(Double)
    case text(String)

    init(_ any: Any) {
        switch any {
        case let b as Bool: self = .bool(b)
        case let i as Int: self = .int(i)
        case let d as Double: self = .double(d)
        case let t as String: self = .text(t)
        case let n as NSNumber: self = .double(n.doubleValue)
        default: self = .text(String(describing: any))
        }
    }

    /// 写回 UserDefaults 用的原始值。
    var raw: Any {
        switch self {
        case .bool(let b): return b
        case .int(let i): return i
        case .double(let d): return d
        case .text(let t): return t
        }
    }

    /// 数值语义比较：Int 1 与 Double 1.0 视为相同。
    func sameAs(_ other: StoredValue) -> Bool {
        switch (self, other) {
        case let (.int(a), .int(b)): return a == b
        case let (.double(a), .double(b)): return a == b
        case let (.int(a), .double(b)): return Double(a) == b
        case let (.double(a), .int(b)): return a == Double(b)
        case let (.bool(a), .bool(b)): return a == b
        case let (.text(a), .text(b)): return a == b
        default: return false
        }
    }
}

/// 一条设置行。
///
/// 原版每个设置行由 `<lang>.lproj/XXTEBuiltInDefaults.plist` 里的一个字典描述，
/// 字段固定为 key / title / description / default / enabled / options / values。
/// 原版自己就是拿这份数据生成界面的，所以复刻版也拿它生成，不手抄 UI。
struct SettingRow: Identifiable, Hashable {
    enum Control: Hashable {
        /// 一个开关（原版 options 是 ["Off", "On"]）。
        case toggle
        /// 一个单选（options 超过两项时）。
        case picker(options: [String])
        /// 打开另一个页面。
        case action
    }

    let key: String
    let title: String
    /// 行下方的说明文字，逐字来自原版。
    let help: String
    let control: Control
    let enabled: Bool
    /// picker 的存储值，与 options 一一对应；没有 values 时就是 options 本身。
    let storedValues: [StoredValue]

    var id: String { key }
}

/// 一组设置行，对应原版 `SECTION_META` 的一项。
struct SettingSection: Identifiable, Hashable {
    let key: String
    let title: String
    let rows: [SettingRow]

    var id: String { key }
}

/// 从随包 plist 读出的原版设置表。
///
/// 数据源：`<lang>.lproj/XXTEBuiltInDefaults.plist`，顶层五个键：
///   SECTION_META          —— 组的顺序与标题
///   GLOBAL_DEFAULTS       —— Global Config
///   EXPLORER_USER_DEFAULTS—— Explorer Config
///   REMOTE_USER_DEFAULTS  —— Daemon Config
///   EXPLORER_HOME_SERIES  —— 文件浏览器顶部的两个入口
enum ObservedSettings {

    /// 直接解析 plist 字典，不用 Codable —— 原版的字段类型不统一
    /// （enabled 有时是 Bool 有时是 "YES"，default 有时是 Bool/Int/Double/String），
    /// 逐个字段手写转换更稳，也不会因为某个字段缺失整组解析失败。
    ///
    /// **按当前语言找文件**。原版的 `XXTEBuiltInDefaults.plist` 是按语言分目录放的
    /// （`zh-Hans.lproj/` 里是"界面语言"，`en.lproj/` 里是 "Interface Language"），
    /// 设置页的标题、说明、选项全部来自这里。走 `BundleResources` 按当前语言取。
    private static func topDictionary(language: String) -> [String: Any] {
        BundleResources.plist(language: language, name: "XXTEBuiltInDefaults") ?? [:]
    }

    /// 原版的 enabled 字段有时是 Bool，有时是字符串 "YES"。
    private static func boolFlag(_ any: Any?) -> Bool {
        if let b = any as? Bool { return b }
        if let s = any as? String { return s == "YES" || s == "true" }
        if let i = any as? Int { return i != 0 }
        return false
    }

    /// 读设置表。`language` 传当前界面语言。
    /// `language` 传 nil 表示用当前界面语言。
    static func load(language: String? = nil) -> [SettingSection] {
        let top = topDictionary(language: language ?? BundleResources.currentLanguage)
        guard !top.isEmpty else { return [] }

        var order: [String] = []
        var titles: [String: String] = [:]
        for meta in (top["SECTION_META"] as? [[String: Any]] ?? []) {
            guard let key = meta["key"] as? String else { continue }
            order.append(key)
            titles[key] = meta["title"] as? String ?? key
        }
        if order.isEmpty {
            order = top.keys.filter { top[$0] is [[String: Any]] }.sorted()
        }

        var sections: [SettingSection] = []
        for key in order {
            guard let raw = top[key] as? [[String: Any]] else { continue }
            let rows: [SettingRow] = raw.compactMap { row in
                guard let k = row["key"] as? String,
                      let t = row["title"] as? String else { return nil }
                let help = row["description"] as? String ?? ""
                let enabled = boolFlag(row["enabled"])
                let options = row["options"] as? [String] ?? []
                let values = (row["values"] as? [Any] ?? options).map { StoredValue($0) }
                let control: SettingRow.Control
                if options.count > 2 {
                    control = .picker(options: options)
                } else {
                    control = .toggle
                }
                return SettingRow(key: k, title: t, help: help, control: control,
                                  enabled: enabled, storedValues: values)
            }
            sections.append(SettingSection(key: key, title: titles[key] ?? key, rows: rows))
        }
        return sections
    }

    /// 某一行的默认值（原版 plist 里的 "default" 字段）。
    static func defaultValue(for key: String, language: String? = nil) -> Any? {
        let top = topDictionary(language: language ?? BundleResources.currentLanguage)
        for name in top.keys {
            guard let rows = top[name] as? [[String: Any]] else { continue }
            for row in rows where (row["key"] as? String) == key {
                return row["default"]
            }
        }
        return nil
    }

    /// 原版 `EXPLORER_HOME_SERIES`：文件浏览器顶部的两个入口。
    struct HomeEntry: Identifiable, Hashable {
        let icon: String
        let path: String
        let subtitle: String
        let title: String

        var id: String { path }
    }

    static func homeEntries(language: String? = nil) -> [HomeEntry] {
        let raw = topDictionary(language: language ?? BundleResources.currentLanguage)["EXPLORER_HOME_SERIES"] as? [[String: Any]] ?? []
        return raw.compactMap { e in
            guard let icon = e["icon"] as? String,
                  let path = e["path"] as? String,
                  let subtitle = e["subtitle"] as? String,
                  let title = e["title"] as? String else { return nil }
            return HomeEntry(icon: icon, path: path, subtitle: subtitle, title: title)
        }
    }
}
