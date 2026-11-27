import Foundation
import Combine

/// 读文件系统。原版跑在越狱机上，有完整 root 权限；这里做同样的事但失败要安静。
///
/// 目录读取放到后台队列，结果用 `DispatchQueue.main` 回写。
/// 不用 `Task.detached` + `MainActor.run`：那种写法在 iOS 15 上要过并发隔离检查，
/// 且 `@MainActor` 类上的 `static` 方法要额外标 `nonisolated`，容易再翻车。
final class FileSystemModel: ObservableObject {
    @Published var entries: [FileEntry] = []
    @Published var currentDirectory: URL
    @Published var isLoading = false
    @Published var errorMessage: String?

    /// 原版的排序字段 / 顺序，对应 `XXTExplorerViewEntryListSortFieldKey` /
    /// `XXTExplorerViewEntryListSortOrderKey`。
    enum SortField: Int, CaseIterable {
        case creationDate, modificationDate, displayName, itemType, itemSize
        var title: String {
            switch self {
            case .creationDate: return "Creation Date"
            case .modificationDate: return "Modification Date"
            case .displayName: return "Display Name"
            case .itemType: return "Item Type"
            case .itemSize: return "Item Size"
            }
        }
    }

    enum SortOrder: Int, CaseIterable {
        case ascend, descend
        var title: String { self == .ascend ? "Ascend" : "Descend" }
    }

    @Published var sortField: SortField = .creationDate
    @Published var sortOrder: SortOrder = .ascend
    @Published var hideDotFiles = true
    @Published var hideCommonExtensions = true

    /// 原版默认隐藏的常见扩展名（观察到的选项文案："Hide common file extensions
    /// like \".txt\", \".lua\", etc."）。
    static let commonExtensions: Set<String> = [
        "txt", "log", "md", "lua", "json", "xml", "plist", "yml", "yaml", "csv",
    ]

    private let queue = DispatchQueue(label: "com.yoyulyvw.xxtouchreplica.fs", qos: .userInitiated)
    /// 目录切换时作废旧任务，避免旧结果覆盖新目录。
    private var loadToken = 0

    init(root: URL = URL(fileURLWithPath: "/")) {
        self.currentDirectory = root
    }

    func load(_ directory: URL? = nil) {
        if let directory { currentDirectory = directory }
        isLoading = true
        errorMessage = nil
        let dir = currentDirectory
        let field = sortField
        let order = sortOrder
        let hideDots = hideDotFiles
        let hideCommon = hideCommonExtensions

        loadToken += 1
        let token = loadToken

        queue.async { [weak self] in
            var result: [FileEntry] = []
            var message: String?
            do {
                let keys: [URLResourceKey] = [
                    .isDirectoryKey, .fileSizeKey,
                    .contentModificationDateKey, .creationDateKey,
                ]
                let urls = try FileManager.default.contentsOfDirectory(
                    at: dir, includingPropertiesForKeys: keys, options: [])
                for url in urls {
                    let name = url.lastPathComponent
                    if hideDots && name.hasPrefix(".") { continue }
                    let values = try? url.resourceValues(forKeys: Set(keys))
                    let isDir = values?.isDirectory ?? url.hasDirectoryPath
                    let ext = url.pathExtension.lowercased()
                    if hideCommon && !isDir && FileSystemModel.commonExtensions.contains(ext) { continue }
                    result.append(FileEntry(
                        url: url,
                        name: name,
                        kind: FileKind.of(url),
                        isDirectory: isDir,
                        size: values?.fileSize.map(Int64.init),
                        modifiedAt: values?.contentModificationDate
                    ))
                }
            } catch {
                message = error.localizedDescription
            }
            let sorted = FileSystemModel.sort(result, by: field, order: order)

            DispatchQueue.main.async {
                guard let self, self.loadToken == token else { return }
                self.entries = sorted
                self.errorMessage = message
                self.isLoading = false
            }
        }
    }

    static func sort(_ items: [FileEntry], by field: SortField, order: SortOrder) -> [FileEntry] {
        var out = items
        switch field {
        case .creationDate:
            out.sort { ($0.modifiedAt ?? .distantPast) < ($1.modifiedAt ?? .distantPast) }
        case .modificationDate:
            out.sort { ($0.modifiedAt ?? .distantPast) < ($1.modifiedAt ?? .distantPast) }
        case .displayName:
            out.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .itemType:
            out.sort { $0.kind.rawValue < $1.kind.rawValue }
        case .itemSize:
            out.sort { ($0.size ?? 0) < ($1.size ?? 0) }
        }
        if order == .descend { out.reverse() }
        return out
    }
}
