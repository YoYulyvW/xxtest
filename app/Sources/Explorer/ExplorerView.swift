import SwiftUI
import UIKit

/// 文件浏览器。
///
/// 原版的布局：顶部可选 Home 入口（`XXTExplorerViewEntryHomeEnabledKey`），
/// 下面是可左右滑动的列表（`MGSwipeTableCell`），每行有 swipe 操作标签
/// （Launch / Edit ...，可用 `XXTExplorerViewEntryHideOperationLabelKey` 关掉）。
struct ExplorerView: View {
    @EnvironmentObject private var fs: FileSystemModel
    @EnvironmentObject private var settings: SettingsModel
    @State private var pathStack: [URL] = []
    @State private var selection: FileEntry?

    var body: some View {
        NavigationStack(path: $pathStack) {
            List {
                if settings.showHomeEntry {
                    Section {
                        ForEach(ObservedSettings.homeEntries()) { entry in
                            Button {
                                let url = entry.path.isEmpty
                                    ? URL(fileURLWithPath: NSHomeDirectory())
                                    : URL(fileURLWithPath: entry.path)
                                pathStack.append(fs.currentDirectory)
                                fs.load(url)
                            } label: {
                                Label {
                                    VStack(alignment: .leading) {
                                        Text(entry.title)
                                        Text(entry.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                } icon: {
                                    Image(systemName: "house")
                                }
                            }
                        }
                    }
                }

                Section {
                    if fs.isLoading {
                        ProgressView()
                    } else if let err = fs.errorMessage {
                        Text(err).foregroundStyle(.secondary)
                    } else {
                        ForEach(fs.entries) { entry in
                            row(entry)
                        }
                    }
                }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Sort Field", selection: $fs.sortField) {
                            ForEach(FileSystemModel.SortField.allCases, id: \.self) { f in
                                Text(f.title).tag(f)
                            }
                        }
                        Picker("Sort Order", selection: $fs.sortOrder) {
                            ForEach(FileSystemModel.SortOrder.allCases, id: \.self) { o in
                                Text(o.title).tag(o)
                            }
                        }
                        Toggle("Hide Dot Files", isOn: $fs.hideDotFiles)
                        Toggle("Hide Common Extensions", isOn: $fs.hideCommonExtensions)
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                }
            }
            .onAppear { fs.load() }
            .navigationDestination(for: URL.self) { url in
                Text(url.lastPathComponent)
            }
        }
    }

    private var title: String {
        let last = fs.currentDirectory.lastPathComponent
        return last.isEmpty ? "Root" : last
    }

    @ViewBuilder
    private func row(_ entry: FileEntry) -> some View {
        Button {
            if entry.isDirectory {
                pathStack.append(fs.currentDirectory)
                fs.load(entry.url)
            } else {
                selection = entry
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: entry.kind.symbolName)
                    .frame(width: 22)
                    .foregroundStyle(entry.isDirectory ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name)
                        .lineLimit(1)
                    if let size = entry.size, !entry.isDirectory {
                        Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if !settings.hideOperationLabel {
                    Text(entry.kind.viewer.displayName)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading) {
            Button {
                UIPasteboard.general.url = entry.url
            } label: { Label("Copy Path", systemImage: "doc.on.doc") }
            .tint(.gray)
        }
        .sheet(item: $selection) { entry in
            NavigationStack {
                TextViewer(entry: entry)
            }
        }
    }
}
