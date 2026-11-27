import Foundation

/// 功能开关。
///
/// 原版有一层「激活授权」：`XXTEMoreActivationController` / `XXTEMoreLicenseCell`，
/// 12/16 位授权码绑定设备、解绑次数、试用授权、`Buy License` 购买入口。
/// 复刻版**不实现也不需要**这一层：所有功能直接可用。
///
/// 保留这个类型只有一个目的：把「原来被卡住的功能」显式列出来，
/// 方便对照原版确认没有漏，也没有多加。
enum FeatureGate {

    /// 本复刻版的 Bundle ID。与原版 `com.xxtouch.XXTExplorer` 不同，
    /// 这样两个 app 能在同一台设备上共存。
    static let bundleIdentifier = "com.yoyulyvw.xxtouchreplica"

    /// 永远为真。没有授权码，没有设备绑定，没有解绑次数，没有试用倒计时。
    static let isUnlocked: Bool = true

    /// 原版的功能清单。
    ///
    /// 证据（上游 MIT 源码 v1.1.3）：
    ///   - `XXLocalDataService.purchasedProduct` = `isJailbroken() || 已购`
    ///   - `XXScriptListTableViewController` 按 purchasedProduct 决定
    ///     Terminal / UI / Web / Image / Media / Unarchive 六种 Activity 是否可用
    ///   - `XXBaseTextEditorViewController` 三处按 purchasedProduct 开放编辑能力
    ///   - `XXToolbar.defaultToolbarButtons`：daemon 没装时把购买按钮放在扫描按钮位置
    ///
    /// 复刻版：全部直接可用。
    enum Capability: String, CaseIterable {
        case fileExplorer        // 文件浏览
        case textEditor          // 文本查看 / 编辑
        case scriptRunner        // Lua 脚本运行
        case terminalActivity     // 终端
        case uiActivity          // XUI 界面调试
        case webActivity         // Web 调试
        case imageActivity       // 图片查看
        case mediaActivity       // 媒体播放
        case unarchiveActivity   // 解压
        case archiveViewer       // 压缩包浏览
        case databaseViewer      // 数据库浏览
        case executableViewer    // 可执行文件查看
        case ocrRecognition      // OCR（模型文件需另行放入）
        case remoteControl       // 远控（需要 daemon）

        var title: String {
            switch self {
            case .fileExplorer: return "文件浏览"
            case .textEditor: return "文本编辑"
            case .scriptRunner: return "脚本运行"
            case .terminalActivity: return "终端"
            case .uiActivity: return "XUI 界面调试"
            case .webActivity: return "Web 调试"
            case .imageActivity: return "图片查看"
            case .mediaActivity: return "媒体播放"
            case .unarchiveActivity: return "解压"
            case .archiveViewer: return "压缩包浏览"
            case .databaseViewer: return "数据库浏览"
            case .executableViewer: return "可执行文件查看"
            case .ocrRecognition: return "OCR 识别"
            case .remoteControl: return "远控"
            }
        }

        /// 原版里这一项是否受购买状态限制。复刻版全部为 false。
        var wasGatedInOriginal: Bool { false }
    }

    /// 当前可用的功能清单（全部）。
    static var available: [Capability] { Capability.allCases }
}
