import SwiftUI

@main
struct XXTouchReplicaApp: App {
    @StateObject private var fs = FileSystemModel()
    @StateObject private var settings = SettingsModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(fs)
                .environmentObject(settings)
        }
    }
}

/// 根界面：文件浏览器 + 脚本 + 设备 + 设置。
/// 原版是 UITabBarController，图标名形如 XXTExplorerViewSectionHomeSeriesRootIcon。
struct RootView: View {
    @EnvironmentObject private var settings: SettingsModel
    /// 直接观察语言单例：语言变了整棵界面树重建，所有文案重新读表。
    @ObservedObject private var localization = Localization.shared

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
        .id(localization.current)
    }
}
