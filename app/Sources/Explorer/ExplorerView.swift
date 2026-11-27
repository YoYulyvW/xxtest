import SwiftUI
import UIKit

/// 文件浏览器。
///
/// 原版的布局：顶部可选 Home 入口（`XXTExplorerViewEntryHomeEnabledKey`），
/// 下面是可左右滑动的列表（`MGSwipeTableCell`），每行有 swipe 操作标签
/// （Launch / Edit ...，可用 `XXTExplorerViewEntryHideOperationLabelKey` 关掉）。
///
/// 目标系统 iOS 15，所以用 `NavigationView` + `NavigationLink(destination:)`，
/// 不用 iOS 16 才有的 `NavigationStack` / `navigationDestination`。
struct ExplorerView: View {
    @EnvironmentObject private var settings: SettingsModel
    @State private var selection: FileEntry?

    // 排序与过滤是全局偏好，存在 UserDefaults，各目录共用
    @AppStorage("XXTExplorerViewEntryListSortFieldKey") private var sortFieldRaw: Int = 0
    @AppStorage("XXTExplorerViewEntryListSortOrderKey") private var sortOrderRaw: Int = 1
    @AppStorage("XXTExplorerViewEntryListHideDotItemKey") private var hideDotFiles: Bool = true
    @AppStorage("XXTExplorerViewEntryHideCommonFileExtensionsEnabledKey") private var hideCommonExtensions: Bool = true

    private var sortField: FileSystemModel.SortField {
        get { FileSystemModel.SortField(rawValue: sortFieldRaw) ?? .creationDate }
        nonmutating set { sortFieldRaw = newValue.rawValue }
    }

    private var sortOrder: FileSystemModel.SortOrder {
        get { FileSystemModel.SortOrder(rawValue: sortOrderRaw) ?? .ascend }
        nonmutating set { sortOrderRaw = newValue.rawValue }
    }

    var body: some View {
        NavigationView {
            List {
                if settings.showHomeEntry {
                    Section(header: Text(L("Home"))) {
                        ForEach(ObservedSettings.homeEntries()) { entry in
                            NavigationLink(destination: DirectoryView(
                                root: homeURL(entry),
                                sortField: sortField,
                                sortOrder: sortOrder,
                                hideDotFiles: hideDotFiles,
                                hideCommonExtensions: hideCommonExtensions
                            )) {
                                Label {
                                    VStack(alignment: .leading) {
                                        Text(entry.title)
                                        Text(entry.subtitle)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                } icon: {
                                    Image(systemName: "house")
                                }
                            }
                        }
                    }
                }

                Section(header: Text(L("Root"))) {
                    NavigationLink(destination: DirectoryView(
                        root: URL(fileURLWithPath: "/"),
                        sortField: sortField,
                        sortOrder: sortOrder,
                        hideDotFiles: hideDotFiles,
                        hideCommonExtensions: hideCommonExtensions
                    )) {
                        Label(L("Root Directory"), systemImage: "folder.fill")
                    }
                }

                Section {
                    RootRows(
                        sortField: sortField,
                        sortOrder: sortOrder,
                        hideDotFiles: hideDotFiles,
                        hideCommonExtensions: hideCommonExtensions,
                        onSelect: { selection = $0 }
                    )
                }
            }
            .navigationTitle(L("File Explorer"))
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Picker(L("Sort Field"), selection: $sortFieldRaw) {
                            ForEach(FileSystemModel.SortField.allCases, id: \.self) { f in
                                Text(f.title).tag(f.rawValue)
                            }
                        }
                        Picker(L("Sort Order"), selection: $sortOrderRaw) {
                            ForEach(FileSystemModel.SortOrder.allCases, id: \.self) { o in
                                Text(o.title).tag(o.rawValue)
                            }
                        }
                        Toggle(L("Hide Dot Files"), isOn: $hideDotFiles)
                        Toggle(L("Hide Common Extensions"), isOn: $hideCommonExtensions)
                    } label: {
                        Label(L("Sort"), systemImage: "arrow.up.arrow.down")
                    }
                }
            }
            .sheet(item: $selection) { entry in
                NavigationView {
                    TextViewer(entry: entry)
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func homeURL(_ entry: ObservedSettings.HomeEntry) -> URL {
        entry.path.isEmpty
            ? URL(fileURLWithPath: NSHomeDirectory())
            : URL(fileURLWithPath: entry.path)
    }
}

/// 根目录列表。每个目录一份 `FileSystemModel`，
/// 不共享，避免切换目录时状态串台。
struct RootRows: View {
    @EnvironmentObject private var settings: SettingsModel
    let sortField: FileSystemModel.SortField
    let sortOrder: FileSystemModel.SortOrder
    let hideDotFiles: Bool
    let hideCommonExtensions: Bool
    let onSelect: (FileEntry) -> Void

    @StateObject private var fs = FileSystemModel()

    var body: some View {
        Group {
            if fs.isLoading {
                ProgressView()
            } else if let err = fs.errorMessage {
                Text(L(err)).foregroundColor(.secondary)
            } else {
                ForEach(fs.entries) { entry in
                    if entry.isDirectory {
                        NavigationLink(destination: DirectoryView(
                            root: entry.url,
                            sortField: sortField,
                            sortOrder: sortOrder,
                            hideDotFiles: hideDotFiles,
                            hideCommonExtensions: hideCommonExtensions
                        )) {
                            FileEntryLabel(entry: entry, showViewer: !settings.hideOperationLabel)
                        }
                    } else {
                        Button {
                            onSelect(entry)
                        } label: {
                            FileEntryLabel(entry: entry, showViewer: !settings.hideOperationLabel)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .leading) {
                            Button {
                                UIPasteboard.general.url = entry.url
                            } label: { Label(L("Copy Path"), systemImage: "doc.on.doc") }
                            .tint(.gray)
                        }
                    }
                }
            }
        }
        .onAppear {
            fs.sortField = sortField
            fs.sortOrder = sortOrder
            fs.hideDotFiles = hideDotFiles
            fs.hideCommonExtensions = hideCommonExtensions
            fs.load()
        }
    }
}

/// 一个目录的列表。
struct DirectoryView: View {
    @EnvironmentObject private var settings: SettingsModel
    @StateObject private var fs: FileSystemModel
    @State private var selection: FileEntry?

    private let root: URL
    private let sortField: FileSystemModel.SortField
    private let sortOrder: FileSystemModel.SortOrder
    private let hideDotFiles: Bool
    private let hideCommonExtensions: Bool

    init(root: URL,
         sortField: FileSystemModel.SortField = .creationDate,
         sortOrder: FileSystemModel.SortOrder = .ascend,
         hideDotFiles: Bool = true,
         hideCommonExtensions: Bool = true) {
        self.root = root
        self.sortField = sortField
        self.sortOrder = sortOrder
        self.hideDotFiles = hideDotFiles
        self.hideCommonExtensions = hideCommonExtensions
        _fs = StateObject(wrappedValue: FileSystemModel(root: root))
    }

    var body: some View {
        List {
            if fs.isLoading {
                ProgressView()
            } else if let err = fs.errorMessage {
                Text(err).foregroundColor(.secondary)
            } else {
                ForEach(fs.entries) { entry in
                    if entry.isDirectory {
                        NavigationLink(destination: DirectoryView(
                            root: entry.url,
                            sortField: sortField,
                            sortOrder: sortOrder,
                            hideDotFiles: hideDotFiles,
                            hideCommonExtensions: hideCommonExtensions
                        )) {
                            FileEntryLabel(entry: entry, showViewer: !settings.hideOperationLabel)
                        }
                    } else {
                        Button {
                            selection = entry
                        } label: {
                            FileEntryLabel(entry: entry, showViewer: !settings.hideOperationLabel)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .leading) {
                            Button {
                                UIPasteboard.general.url = entry.url
                            } label: { Label("Copy Path", systemImage: "doc.on.doc") }
                            .tint(.gray)
                        }
                    }
                }
            }
        }
        .navigationTitle(root.lastPathComponent.isEmpty ? "Root" : root.lastPathComponent)
        .sheet(item: $selection) { entry in
            NavigationView {
                TextViewer(entry: entry)
            }
        }
        .onAppear {
            fs.sortField = sortField
            fs.sortOrder = sortOrder
            fs.hideDotFiles = hideDotFiles
            fs.hideCommonExtensions = hideCommonExtensions
            fs.load()
        }
    }
}

/// 文件列表的一行。
struct FileEntryLabel: View {
    let entry: FileEntry
    let showViewer: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.kind.symbolName)
                .frame(width: 22)
                .foregroundColor(entry.isDirectory ? Color.accentColor : Color.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).lineLimit(1)
                if let size = entry.size, !entry.isDirectory {
                    Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            if showViewer {
                Text(entry.kind.viewer.displayName)
                    .font(.caption2)
                    .foregroundColor(Color.secondary.opacity(0.7))
            }
        }
        .contentShape(Rectangle())
    }
}
