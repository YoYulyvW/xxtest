import SwiftUI
import UIKit

/// 脚本列表。
///
/// 原版把 Lua 脚本放在 /var/mobile/Media/1ferver/（XXTEAppDefines.plist
/// 的 MAIN_PATH，运行时由 XXTEnv.lua 计算）。
///
/// 执行走 ScriptRunner。默认用**内置 Lua**跑（没有 daemon 的试用时限）；
/// 需要 touch/screen/proc 这些 XXTouch 专有扩展时，可以打开「用 daemon 跑」开关，
/// 但那样会受 daemon 侧的授权/试用限制。
struct ScriptsView: View {
    @StateObject private var runner = ScriptRunner()
    @State private var scripts: [URL] = []
    @State private var running: URL?
    @State private var output: [String] = []
    @State private var errorMessage: String?

    var body: some View {
        NavigationView {
            List {
                scriptSection
                outputSection
            }
            .navigationTitle(L("Scripts"))
            .onAppear(perform: reload)
            .toolbar { toolbarItems }
        }
        .navigationViewStyle(.stack)
    }

    @ViewBuilder
    private var scriptSection: some View {
        if scripts.isEmpty {
            emptyState
        } else {
            Section {
                ForEach(scripts, id: \.self) { url in
                    scriptRow(url)
                }
            }
        }
    }

    private func scriptRow(_ url: URL) -> some View {
        HStack {
            Image(systemName: "curlybraces")
            Text(url.lastPathComponent)
            Spacer()
            if running == url {
                ProgressView()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { run(url) }
        .swipeActions(edge: .trailing) {
            Button {
                run(url)
            } label: { Label(L("Run"), systemImage: "play.fill") }
            .tint(.green)
            Button {
                UIPasteboard.general.url = url
            } label: { Label(L("Copy Path"), systemImage: "doc.on.doc") }
            .tint(.gray)
        }
    }

    @ViewBuilder
    private var outputSection: some View {
        if !output.isEmpty || errorMessage != nil {
            Section(header: Text(L("Output"))) {
                if let err = errorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.red)
                }
                ForEach(Array(output.enumerated()), id: \.offset) { _, line in
                    Text(line).font(Font(UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)))
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            modeBadge
        }
        ToolbarItem(placement: .navigationBarTrailing) {
            Menu {
                Toggle(L("Use Daemon"), isOn: $runner.preferDaemon)
                Button {
                    reload()
                } label: { Label(L("Reload"), systemImage: "arrow.clockwise") }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }

    /// 当前用的是哪条路。
    private var modeBadge: some View {
        Label(runner.preferDaemon ? L("Daemon") : L("Builtin Lua"),
              systemImage: runner.preferDaemon ? "bolt.fill" : "cube")
            .font(.caption)
            .foregroundColor(runner.preferDaemon ? .green : .orange)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
            Text(L("No Scripts"))
                .font(.headline)
            Text(L("No script can be found."))
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func reload() {
        DispatchQueue.global(qos: .userInitiated).async {
            let found = runner.listScripts()
            DispatchQueue.main.async {
                scripts = found
            }
        }
    }

    private func run(_ url: URL) {
        running = url
        output = []
        errorMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let result = runner.run(scriptAt: url)
            DispatchQueue.main.async {
                running = nil
                output = result.output
                errorMessage = result.error
            }
        }
    }
}
