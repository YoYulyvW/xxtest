import Foundation

/// 文件浏览器里的一行。
///
/// 原版按扩展名/类型挑查看器（`XXTEAppDefines.plist` 的 `AVAILABLE_VIEWER`，
/// 观察到的 16 种查看器），并给每种类型配一个图标。这里按同一套分类走。
enum FileKind: String, CaseIterable, Sendable {
    case folder
    case luaScript
    case json
    case xml
    case plainText
    case image
    case media
    case web
    case archive
    case propertyList
    case database
    case uiDefinition
    case package
    case installer
    case log
    case executable
    case unknown

    /// 图标名。用 SF Symbols 代替原版自带 PNG 图标集（`xxte-white-icons.plist`），
    /// 因为那是原作者的美术资源。
    var symbolName: String {
        switch self {
        case .folder: return "folder.fill"
        case .luaScript: return "curlybraces"
        case .json: return "curlybraces.square"
        case .xml: return "chevron.left.forwardslash.chevron.right"
        case .plainText: return "doc.plaintext"
        case .image: return "photo"
        case .media: return "play.rectangle"
        case .web: return "globe"
        case .archive: return "archivebox"
        case .propertyList: return "list.bullet.rectangle"
        case .database: return "cylinder"
        case .uiDefinition: return "square.grid.2x2"
        case .package: return "shippingbox"
        case .installer: return "arrow.down.app"
        case .log: return "text.alignleft"
        case .executable: return "terminal"
        case .unknown: return "doc"
        }
    }

    /// 原版 `AVAILABLE_VIEWER` 里能打开它的查看器。
    var viewer: ViewerKind {
        switch self {
        case .folder: return .explorer
        case .luaScript, .plainText, .log: return .text
        case .json, .xml, .propertyList: return .text
        case .image: return .image
        case .media: return .mediaPlayer
        case .web: return .web
        case .archive, .package, .installer: return .archive
        case .database: return .database
        case .uiDefinition: return .ui
        case .executable: return .executable
        case .unknown: return .unknown
        }
    }

    /// 从扩展名判断。原版按扩展名分派查看器。
    static func of(_ url: URL) -> FileKind {
        if url.hasDirectoryPath { return .folder }
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "lua": return .luaScript
        case "json": return .json
        case "xml": return .xml
        case "txt", "md", "markdown": return .plainText
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "bmp": return .image
        case "mp4", "mov", "m4v", "mp3", "wav", "m4a", "aac": return .media
        case "html", "htm": return .web
        case "zip", "tar", "gz", "rar", "7z": return .archive
        case "plist": return .propertyList
        case "db", "sqlite", "sqlite3": return .database
        case "xui", "xuic": return .uiDefinition
        case "deb", "ipa", "tipa": return .installer
        case "log": return .log
        case "": return .unknown
        default: return .unknown
        }
    }
}

/// 原版的查看器种类（`XXTEAppDefines.plist` 的 `AVAILABLE_VIEWER` 观察到的子集）。
enum ViewerKind: String, CaseIterable, Sendable {
    case explorer
    case text
    case image
    case mediaPlayer
    case web
    case archive
    case database
    case ui
    case executable
    case unknown

    var displayName: String {
        switch self {
        case .explorer: return "File Browser"
        case .text: return "Text Editor"
        case .image: return "Image Viewer"
        case .mediaPlayer: return "Media Player"
        case .web: return "Web Viewer"
        case .archive: return "Archive Viewer"
        case .database: return "Database Viewer"
        case .ui: return "UI Definition Viewer"
        case .executable: return "Executable Viewer"
        case .unknown: return "Unknown"
        }
    }
}

/// 文件浏览器的一行。
struct FileEntry: Identifiable, Hashable {
    let url: URL
    let name: String
    let kind: FileKind
    let isDirectory: Bool
    let size: Int64?
    let modifiedAt: Date?

    var id: String { url.path }

    init(url: URL, name: String, kind: FileKind, isDirectory: Bool, size: Int64?, modifiedAt: Date?) {
        self.url = url
        self.name = name
        self.kind = kind
        self.isDirectory = isDirectory
        self.size = size
        self.modifiedAt = modifiedAt
    }
}
