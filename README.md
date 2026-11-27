# XXTouch 复刻 + TrollStore 打包

三条路线，都**不需要任何 Apple 开发者证书**。

| 路线 | 做什么 | runner | 状态 |
|---|---|---|---|
| A · 重打包 | 把上游已解密的 `.tipa` 用 ldid 重签成 TrollStore 可装包 | ubuntu-latest | 已跑通 |
| B · 源码编译 | 从上游 MIT 源码编译，再用 ldid 补签名 | macos-15 | 可用 |
| C · SwiftUI 复刻 | 本仓库 `app/` 的 SwiftUI 源码 → iOS arm64 → ldid → `.tipa` | macos-15 | **已跑通**，产物在 [dist/](dist/) |

## 快速下载

复刻版产物（CI 自动发布）：

- https://github.com/YoYulyvW/xxtest/raw/main/dist/XXTouchReplica-troll.tipa

复刻版的身份与原版完全分开，可以同机共存：

| | 原版 | 复刻版 |
|---|---|---|
| Bundle ID | `com.xxtouch.XXTExplorer` | `com.yoyulyvw.xxtouchreplica` |
| 显示名 | X.X.T. | XXTouch Replica |
| 可执行文件 | XXTExplorer | XXTouchReplica |
| 版本 | 1.3.8 (206) | 0.1.0 (1) |

构建记录：https://github.com/YoYulyvW/xxtest/blob/main/dist/BUILD.md

原版重打包（本地跑过，见下文「路线 A」）：

```bash
./scripts/troll-repack.sh app.tipa XXTouch-original-troll.tipa
```

## 路线 C：SwiftUI 复刻版

`app/Sources` 是按观察证据重写的 SwiftUI 实现，不是凭空发挥：

| 文件 | 内容 | 证据来源 |
|---|---|---|
| `Support/ObservedSettings.swift` | plist 驱动的设置模型 | `en.lproj/XXTEBuiltInDefaults.plist`（GLOBAL_DEFAULTS / EXPLORER_USER_DEFAULTS / REMOTE_USER_DEFAULTS / SECTION_META / EXPLORER_HOME_SERIES） |
| `Support/FeatureGate.swift` | 功能清单 + 本 app 的 Bundle ID，**不做激活授权** | 见下文「授权已去掉」 |
| `Explorer/FileEntry.swift` | 18 种文件类型 → 查看器分派 | `XXTEAppDefines.plist` 的 `AVAILABLE_VIEWER` |
| `Explorer/FileSystemModel.swift` | 目录读取 + 排序（创建/修改/名称/类型/大小，升降序） | `XXTExplorerViewEntryListSortFieldKey` / `...SortOrderKey` |
| `Explorer/ExplorerView.swift` | 文件浏览器 + Home 入口 + swipe 复制路径 | `EXPLORER_HOME_SERIES` / `XXTExplorerViewEntryHomeEnabledKey` / `...HideOperationLabelKey` |
| `Explorer/TextViewer.swift` | 文本查看/编辑 + 主题 + 字号 | `SKTheme.plist`（24 个 .tmTheme）、`SKFont.plist`（SourceCodePro）、`SKLanguage.plist` |
| `Settings/SettingsModel.swift` | UserDefaults 读写，key 与默认值与原版一致 | `XXTEBuiltInDefaults.plist` |
| `Settings/SettingsView.swift` | 三个设置组 | `SECTION_META` |
| `Scripts/ScriptsView.swift` | Lua 脚本列表 | `XXTEAppDefines.plist` 的 MAIN_PATH、`1ferver/lua/XXTEnv.lua` |

本地编译：

```bash
./scripts/build-swiftui.sh app out/XXTouchReplica-troll.tipa
```

CI：`.github/workflows/build-swiftui.yml`（macos-15，push 到 main 且改动 app/ 时触发，
产物同时上传 Actions artifact 并 commit 到 `dist/`）。

### 授权已去掉

原版有一层激活授权：`XXTEMoreActivationController` / `XXTEMoreLicenseCell`，
12/16 位授权码绑定设备、解绑次数、试用授权、`Buy License` 购买入口。
上游 MIT 源码里对应的是 `XXLocalDataService.purchasedProduct`（= `isJailbroken() || 已购`），
它决定 Terminal / UI / Web / Image / Media / Unarchive 六种 Activity 和编辑器的三处能力是否开放。

复刻版**不实现这一层**：没有授权码、没有设备绑定、没有解绑次数、没有试用倒计时、
没有购买入口，功能全部直接可用。`app/Resources/XXTEAppDefines.plist` 里的
`XXTOUCH_BUY_URL` 与 `LICENSE_LOG_PATH` 也已剔除。

有脚本守着这件事，防止以后又被加回去：

```bash
./scripts/check-no-license.sh
```

### 检查脚本

| 脚本 | 作用 |
|---|---|
| `scripts/check-ios15-apis.sh` | 扫 iOS 16+ API、UIColor-only 成员误用，确认部署目标与 Lua 运行时就位 |
| `scripts/check-no-license.sh` | 扫授权机制标识（注释行不算） |
| `scripts/typecheck-core.sh` | 在 Linux 上用 CommonCrypto stub 做类型检查，不用等 CI |
| `scripts/build-swiftui.sh` | Swift + Lua 交叉编译，打包签名 |
| `scripts/troll-repack.sh` | 把原版 tipa 重签成 TrollStore 可装包 |
| `scripts/build-from-source.sh` | 从上游 MIT 源码编译 |

### 已知边界

- 复刻版是**文件浏览器 + 脚本 + 设备/远控 + 设置**。内置的是标准 Lua 5.3.6，
  不含原版的 touch/screen/proc/app 等 XXTouch 专有扩展，也不含 OCR 与注入。
  完整能力靠越狱环境下的 `1ferver` daemon + tweak 注入，装了 daemon 时脚本会自动走 daemon。
- 原版的图标是自带 PNG 图标集（`xxte-white-icons.plist`），复刻版用 SF Symbols 代替。
- 原版的语法高亮用 Sublime Text 风格的 `.tmLanguage`，复刻版用等宽字体代替。
- 1.3.8 的 `Settings.Pro.bundle` / `XXTEMoreReferences.bundle` 在上游 MIT 老仓里没有。
- 目标系统 **iOS 15.0+**。早先版本用了 `NavigationStack` / `.topBarLeading` /
  `ContentUnavailableView` 这些 iOS 16/17 API，装到 iOS 15 上直接闪退。现在：
  - 全部换成 iOS 15 原生写法（`NavigationView` + `NavigationLink(destination:)`、
    `UIFont.monospacedSystemFont`、自绘空状态、`Section(header:)`）
  - 编译目标锁在 `arm64-apple-ios15.0`，任何 16+ API 编译期就报错
  - CI 有 `./scripts/check-ios15-apis.sh` 扫一遍，防止 target 被改回去
- 包名与原版不同：`com.yoyulyvw.xxtouchreplica`，可与原版并存安装。


## 路线 C 包含什么

| 能力 | 实现 | 证据来源 |
|---|---|---|
| 云端 API | 阿里云 API 网关完整签名（HMAC-SHA256 + `X-Ca-*` 头体系） | 原版 `XXTECloudApiSdk`，上游 MIT 源码 `Libraries/CloudApiSdk/`；密钥在 `XXTEAppDefines.plist` |
| 本地 daemon API | 19 个动作端点，POST + JSON | 1.3.8 二进制扫出的动作名 + 上游 `XXLocalNetService.m` |
| 设备信息 / 远控 | Device tab，含 `open_remote_access` / `close_remote_access` | 原版 `XXTEMoreMoreView` |
| 多语言界面 | 10 个语言包（zh-Hans/zh-Hant/ja/ko/de/fr/es/ru/vi/pt-BR） | 原版各语言 `Localizable.strings`，剔除了 45 个授权相关 key |
| Lua 运行时 | 内置 Lua 5.3.6（MIT），纯 Lua 可跑 | Lua 官方源码，改造成能在 iOS 编过（`LUA_USE_IOS`） |

### 脚本执行的两条路

```
装了原版 daemon  → 走 daemon 的 launch_script_file（完整的 XXTouch 扩展）
没装 daemon      → 走内置 Lua 5.3.6（纯 Lua，touch/screen 这些扩展没有）
```

界面左上角会显示当前走哪条路（Daemon / Builtin Lua）。

### 签名验证

阿里云签名不是照着文档抄的，是对着原版 `SignUtil.m` 逐行还原的，
并且用 C/openssl 复算过——待签串和 Python 按原版逻辑算的结果一致：

```
sign = 7WdRfe9OiD8itbDK5gZbpyf9nzT5IRVMs15/YK2SSqw=
```

## 路线 A：重打包原版 .tipa

原理：TrollStore 走 CoreTrust 漏洞，不校验证书链。条件是 `.app` 内每个 Mach-O
带一份自洽的 ad-hoc 签名，且需要的私有 entitlement 还在。

**关键坑**：直接 `ldid -S` 空 plist 会把 entitlement 全清掉，私有权限就没了。
必须先 `ldid -e` 读出每个二进制原本的 entitlement，再原样写回。

实测数据：

| 项 | 值 |
|---|---|
| 输入 | 48,366,069 字节，sha256 `69ac3c705e8d19819ccec4f9b5a7539bc53f02e89a40e060bf1e4239ca5b6a10` |
| Mach-O 数量 | 24 |
| 带 entitlement 的 | 10（主程序 378 条、Widget 扩展 113 条、XXTUIService 182 条） |
| 保留的关键 entitlement | `platform-application` / `task_for_pid-allow` / `get-task-allow` / `no-sandbox` / `no-container` |
| 输出 | 48,850,639 字节，24/24 Mach-O 签名校验通过 |

CI：`.github/workflows/repack-trollstore.yml`（ubuntu-latest，含每日定时拉最新版重打）

## 路线 B：从上游 MIT 源码编译

上游仓库：<https://github.com/XXTouchNG/XXTouchApp>（MIT，v1.1.3，2018-05-04）

```bash
git clone --depth 1 https://github.com/XXTouchNG/XXTouchApp.git src
./scripts/build-from-source.sh src out/XXTouch-fromsrc-troll.tipa
```

脚本会做三处适配（现代 Xcode 拒收 2018 年的工程）：

1. `IPHONEOS_DEPLOYMENT_TARGET 7.0 -> 13.0`
2. `VALID_ARCHS "armv7 arm64" -> arm64`（armv7 已废弃）
3. 关掉 Xcode 签名，后面用 ldid 补

CI：`.github/workflows/build-from-source.yml`（macos-15）

## 工具

- `ldid`：<https://github.com/ProcursusTeam/ldid/releases>（v2.1.5-procursus8）
  Linux 用 `ldid_linux_x86_64`，macOS 用 `ldid_macosx_arm64`
- 仓库副本：<https://github.com/YoYulyvW/xxtest>
