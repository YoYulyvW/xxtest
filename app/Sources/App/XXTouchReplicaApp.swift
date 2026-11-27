import SwiftUI

@main
struct XXTouchReplicaApp: App {
    @StateObject private var fs = FileSystemModel()
    @StateObject private var settings = SettingsModel()
    @ObservedObject private var localization = Localization.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(fs)
                .environmentObject(settings)
                .environmentObject(localization)
        }
    }
}

/// 根界面：文件浏览器 + 脚本 + 设备 + 设置。
/// 原版是 UITabBarController，图标名形如 XXTExplorerViewSectionHomeSeriesRootIcon。
struct RootView: View {
    @EnvironmentObject private var settings: SettingsModel
    @EnvironmentObject private var localization: Localization

    var body: some View {
        TabView {
            ExplorerView()
                .tabItem { Label(L("Files"), systemImage: "folder") }
            ScriptsView()
                .tabItem { Label(L("Scripts"), systemImage: "doc.text") }
            DeviceView()
                .tabItem { Label(L("Device"), systemImage: "iphone") }
            SettingsView()
                .tabItem { Label(L("Settings"), systemImage: "gearshape") }
        }
        .tint(settings.accentColor)
        // 语言变了就重建整棵界面树，所有文案重新读表。
        .id(localization.current)
    }
}
