import SwiftUI

/// 设置页。
///
/// 原版的设置页由 `Settings.Pro.bundle/Root.plist` 的 PreferenceSpecifiers
/// 驱动（PSGroupSpecifier / PSChildPaneSpecifier），子页在
/// About.plist / Documents.plist / TermsOfService.plist。这里改成按
/// `XXTEBuiltInDefaults.plist` 的 SECTION_META 分组，更贴近原版实际显示的
/// "Global Config / Explorer Config / Daemon Config" 三个组。
///
/// 授权相关的一组（原版的 License Activation / License & Device /
/// Buy License / Unbind License / Trial）**已整组去掉**，不做激活、不做绑定、
/// 不做试用倒计时，功能全开。
///
/// iOS 15：用 `NavigationView`，不用 `NavigationStack`；用 `HStack` 拼信息行，
/// 不用 iOS 16 的 `LabeledContent`。
struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsModel

    var body: some View {
        NavigationView {
            List {
                ForEach(settings.sections) { section in
                    Section(header: Text(section.title)) {
                        ForEach(section.rows) { row in
                            rowView(row)
                        }
                    }
                }
                Section(header: Text(L("About"))) {
                    infoRow(L("Version"), "0.1.0 (build 1)")
                    infoRow(L("Bundle ID"), FeatureGate.bundleIdentifier)
                    infoRow("License", "Unlocked")
                }
            }
            .navigationTitle(L("Settings"))
        }
        .navigationViewStyle(.stack)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    @ViewBuilder
    private func rowView(_ row: SettingRow) -> some View {
        switch row.control {
        case .toggle:
            Toggle(isOn: Binding(
                get: { settings.bool(for: row.key) },
                set: { settings.setBool($0, for: row.key) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                    if !row.help.isEmpty {
                        Text(row.help).font(.caption).foregroundColor(.secondary)
                    }
                }
            }
            .disabled(!row.enabled)

        case .picker(let options):
            Picker(selection: Binding(
                get: { settings.pickerIndex(for: row.key) },
                set: { settings.setPicker($0, for: row.key) }
            )) {
                ForEach(Array(options.enumerated()), id: \.offset) { idx, text in
                    Text(text).tag(idx)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                    if !row.help.isEmpty {
                        Text(row.help).font(.caption).foregroundColor(.secondary)
                    }
                }
            }
            .disabled(!row.enabled)

        case .action:
            Button(row.title) {}
        }
    }
}
