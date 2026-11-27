import SwiftUI
import UIKit

/// 脚本列表。
///
/// 原版把 Lua 脚本放在 `/var/mobile/Media/1ferver/`（`XXTEAppDefines.plist`
/// 的 MAIN_PATH，运行时由 `XXTEnv.lua` 计算）。
///
/// 执行走 `ScriptRunner`：优先发给本地 daemon（`launch_script_file`），
/// daemon 跑不了才退回内置 Lua 5.3 运行时。
struct ScriptsView: View {
    @StateObject private var runner = ScriptRunner()
    @State private var scripts: [URL] = []
    @State private var running: URL?
    @State private var output: [String] = []
    @State private var errorMessage: String?
    @State private var showOutput = false

    var body: some View {
        NavigationView {
            List {
                if scripts.isEmpty {
                    emptyState
                } else {
                    Section {
                        ForEach(scripts, id: \.self) { url in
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
                    }
                }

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
            .navigationTitle(L("Scripts"))
            .onAppear(perform: reload)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if runner.daemonAvailable {
                        Label(L("Daemon"), systemImage: "bolt.fill")
                            .font(.caption)
                            .foregroundColor(.green)
                    } else {
                        Label(L("Builtin Lua"), systemImage: "cube")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        reload()
                    } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
            Text(L("No Scripts"))
                .font(.headline)
            Text(L("Lua scripts under /var/mobile/Media/1ferver will appear here."))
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
