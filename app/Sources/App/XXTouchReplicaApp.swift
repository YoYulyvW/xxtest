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

/// 根界面：文件浏览器 + 脚本列表 + 设置，三个 tab。
/// 原版是 UITabBarController，图标名形如 `XXTExplorerViewSectionHomeSeriesRootIcon`。
struct RootView: View {
    @EnvironmentObject private var settings: SettingsModel

    var body: some View {
        TabView {
            ExplorerView()
                .tabItem { Label("Files", systemImage: "folder") }
            ScriptsView()
                .tabItem { Label("Scripts", systemImage: "doc.text") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(settings.accentColor)
    }
}
