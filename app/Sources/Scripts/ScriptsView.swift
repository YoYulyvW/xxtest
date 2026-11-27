import SwiftUI

/// 脚本列表。
///
/// 原版把 Lua 脚本放在 `/var/mobile/Media/1ferver/`（`XXTEAppDefines.plist`
/// 的 MAIN_PATH，运行时由 `XXTEnv.lua` 计算）。这里从同一批目录里找 .lua。
struct ScriptsView: View {
    @State private var scripts: [URL] = []
    @State private var running: URL?

    /// 原版的脚本目录（观察到的 1ferver 布局）。
    static let searchRoots = [
        "/var/mobile/Media/1ferver",
        "/var/mobile/Media/1ferver/scripts",
        NSHomeDirectory() + "/Documents",
    ]

    var body: some View {
        NavigationStack {
            List {
                if scripts.isEmpty {
                    ContentUnavailableView("No Scripts", systemImage: "doc.text.magnifyingglass",
                                           description: Text("Lua scripts under /var/mobile/Media/1ferver will appear here."))
                } else {
                    ForEach(scripts, id: \.self) { url in
                        HStack {
                            Image(systemName: "curlybraces")
                            Text(url.lastPathComponent)
                            Spacer()
                            if running == url {
                                ProgressView()
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                run(url)
                            } label: { Label("Run", systemImage: "play.fill") }
                            .tint(.green)
                        }
                    }
                }
            }
            .navigationTitle("Scripts")
            .onAppear(perform: reload)
            .refreshable { reload() }
        }
    }

    private func reload() {
        var found: [URL] = []
        for root in Self.searchRoots {
            guard let e = FileManager.default.enumerator(atPath: root) else { continue }
            for case let path as String in e where path.hasSuffix(".lua") {
                found.append(URL(fileURLWithPath: root).appendingPathComponent(path))
                if found.count > 500 { break }
            }
            if !found.isEmpty { break }
        }
        scripts = found.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// 真正执行要靠原版的 daemon（`/usr/local/xxtouch` 下的 1ferver 二进制）。
    /// 复刻版没有 daemon，这里只是把命令拼出来；装了 daemon 的机器上可以改走
    /// `http://127.0.0.1:46952/`（`XXTEAppDefines.plist` 的 LOCAL_API）。
    private func run(_ url: URL) {
        running = url
        Task {
            try? await Task.sleep(nanoseconds: 800_000_000)
            running = nil
        }
    }
}
