import Foundation

/// 一条设置行。
///
/// 原版每个设置行由 `en.lproj/XXTEBuiltInDefaults.plist` 里的一个字典描述，
/// 字段固定为 key / title / description / default / enabled / options / values。
/// 原版自己就是拿这份数据生成界面的，所以复刻版也拿它生成，不手抄 UI。
struct SettingRow: Identifiable, Hashable {
    enum Control: Hashable {
        case toggle
        case picker(options: [String])
        case action
    }

    let key: String
    let title: String
    let help: String
    let control: Control
    let enabled: Bool

    var id: String { key }
}

/// 一组设置行，对应原版的 `SECTION_META` 的一项。
struct SettingSection: Identifiable, Hashable {
    let key: String
    let title: String
    let rows: [SettingRow]

    var id: String { key }
}

/// 从随包 plist 读出的原版设置表。
enum ObservedSettings {

    private struct RawRow: Decodable {
        let key: String
        let title: String
        let description: String
        let `default`: DefaultValue
        let enabled: BoolFlag
        let options: [String]?
        let values: [ValueToken]?

        enum DefaultValue: Decodable {
            case bool(Bool)
            case int(Int)
            case double(Double)
            case text(String)

            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let b = try? c.decode(Bool.self) { self = .bool(b); return }
                if let i = try? c.decode(Int.self) { self = .int(i); return }
                if let d = try? c.decode(Double.self) { self = .double(d); return }
                self = .text(try c.decode(String.self))
            }
        }

        /// 原版里 `enabled` 有时是 bool，有时是字符串 "YES"。
        enum BoolFlag: Decodable {
            case bool(Bool)
            case yesNo(String)

            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let b = try? c.decode(Bool.self) { self = .bool(b); return }
                let s = try c.decode(String.self)
                self = .yesNo(s)
            }

            var value: Bool {
                switch self {
                case .bool(let b): return b
                case .yesNo(let s): return s == "YES" || s == "true"
                }
            }
        }

        enum ValueToken: Decodable {
            case int(Int)
            case text(String)

            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let i = try? c.decode(Int.self) { self = .int(i); return }
                self = .text(try c.decode(String.self))
            }
        }
    }

    /// 加载随包的 `XXTEBuiltInDefaults.plist`。读不到就返回空设置表，界面降级但不崩。
    static func load(bundle: Bundle = .main) -> [SettingSection] {
        guard let url = bundle.url(forResource: "XXTEBuiltInDefaults", withExtension: "plist"),
              let data = try? Data(contentsOf: url) else { return [] }

        // SECTION_META 给出组的顺序和标题，其余组的数据在 plist 顶层同名的数组里。
        guard let top = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else {
            return []
        }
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
                let d = row["description"] as? String ?? ""
                let enabled = (row["enabled"] as? Bool) ?? ((row["enabled"] as? String) == "YES")
                let options = row["options"] as? [String]
                let control: SettingRow.Control
                if let opts = options, opts.count > 2 {
                    control = .picker(options: opts)
                } else {
                    control = .toggle
                }
                return SettingRow(key: k, title: t, help: d, control: control, enabled: enabled)
            }
            sections.append(SettingSection(key: key, title: titles[key] ?? key, rows: rows))
        }
        return sections
    }

    /// 原版 `EXPLORER_HOME_SERIES`：文件浏览器顶部的两个入口。
    struct HomeEntry: Identifiable, Hashable {
        let icon: String
        let path: String
        let subtitle: String
        let title: String

        var id: String { path }
    }

    static func homeEntries(bundle: Bundle = .main) -> [HomeEntry] {
        guard let url = bundle.url(forResource: "XXTEBuiltInDefaults", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let top = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
              let raw = top["EXPLORER_HOME_SERIES"] as? [[String: Any]] else { return [] }
        return raw.compactMap { e in
            guard let icon = e["icon"] as? String,
                  let path = e["path"] as? String,
                  let subtitle = e["subtitle"] as? String,
                  let title = e["title"] as? String else { return nil }
            return HomeEntry(icon: icon, path: path, subtitle: subtitle, title: title)
        }
    }
}
