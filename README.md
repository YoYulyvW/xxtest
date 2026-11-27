# XXTouch 复刻 / TrollStore 打包

三条路线，都不需要任何 Apple 开发者证书。

## 路线 A：重打包现成 .tipa（最快，Linux 就能跑）

上游已经放出**未加密**的 `.tipa`：
<https://xxtouch.app/tipafiles/app.xxtouch.ios_1.3.8-20261118121118.tipa>

它的问题只是签名为 ad-hoc 且带 Apple 私有 entitlement，普通安装器装不上。
TrollStore 走 CoreTrust 漏洞，不校验证书链，只要 `.app` 内每个 Mach-O 带
一份自洽的 ad-hoc 签名即可。

```bash
./scripts/troll-repack.sh app.tipa XXTExplorer-troll.tipa
```

实测（本机跑通）：

| 项 | 值 |
|---|---|
| 输入 | 48,366,069 字节，sha256 `69ac3c705e8d19819ccec4f9b5a7539bc53f02e89a40e060bf1e4239ca5b6a10` |
| Mach-O 数量 | 24 |
| 带 entitlement 的 | 10（主程序 378 条、Widget 扩展 113 条、XXTUIService 182 条） |
| 保留的关键 entitlement | `platform-application` / `task_for_pid-allow` / `get-task-allow` / `no-sandbox` / `no-container` |
| 输出 | 48,850,639 字节，24/24 Mach-O 签名校验通过 |

**要点**：必须先 `ldid -e` 读出每个二进制原本的 entitlement，再 `ldid -S` 写回。
直接 `ldid -S` 空 plist 会把私有权限全清掉，装上也没用。

CI：`.github/workflows/repack-trollstore.yml`（ubuntu-latest，含每日定时任务拉最新版重打）

## 路线 B：从上游 MIT 源码编译

上游仓库：<https://github.com/XXTouchNG/XXTouchApp>（MIT，v1.1.3，2018-05-04）

```bash
git clone --depth 1 https://github.com/XXTouchNG/XXTouchApp.git src
./scripts/build-from-source.sh src out/XXTExplorer-fromsrc-troll.tipa
```

脚本会做三处适配（现代 Xcode 拒收 2018 年的工程）：

1. `IPHONEOS_DEPLOYMENT_TARGET 7.0 -> 13.0`
2. `VALID_ARCHS "armv7 arm64" -> arm64`（armv7 已废弃）
3. 关掉 Xcode 签名，后面用 ldid 补

CI：`.github/workflows/build-from-source.yml`（macos-14）

## 路线 C：本仓库的 SwiftUI 复刻版

`app/Sources` 是按观察证据重写的 SwiftUI 实现：

| 文件 | 内容 | 证据来源 |
|---|---|---|
| `Support/ObservedSettings.swift` | 从 plist 驱动的设置模型 | `en.lproj/XXTEBuiltInDefaults.plist`（GLOBAL_DEFAULTS / EXPLORER_USER_DEFAULTS / REMOTE_USER_DEFAULTS / SECTION_META / EXPLORER_HOME_SERIES） |
| `Explorer/FileEntry.swift` | 18 种文件类型 → 查看器分派 | `XXTEAppDefines.plist` 的 `AVAILABLE_VIEWER` |
| `Explorer/FileSystemModel.swift` | 目录读取 + 排序（创建/修改/名称/类型/大小，升降序） | 同上 plist 的 `XXTExplorerViewEntryListSortFieldKey` / `...SortOrderKey` |
| `Explorer/ExplorerView.swift` | 文件浏览器 + Home 入口 + swipe 复制路径 | `EXPLORER_HOME_SERIES` / `XXTExplorerViewEntryHomeEnabledKey` / `...HideOperationLabelKey` |
| `Explorer/TextViewer.swift` | 文本查看/编辑 + 主题/字号 | `SKTheme.plist`（24 个 .tmTheme）、`SKFont.plist`（SourceCodePro）、`SKLanguage.plist` |
| `Settings/SettingsModel.swift` | UserDefaults 读写，key 与默认值与原版一致 | `XXTEBuiltInDefaults.plist` |
| `Settings/SettingsView.swift` | 三个设置组 | `SECTION_META` |
| `Scripts/ScriptsView.swift` | Lua 脚本列表 | `XXTEAppDefines.plist` 的 MAIN_PATH、`1ferver/lua/XXTEnv.lua` |

```bash
./scripts/build-swiftui.sh app out/XXTExplorer-replica-troll.tipa
```

CI：`.github/workflows/build-swiftui.yml`（macos-14，push 到 main 也触发）

### 已知边界

- 复刻版是**文件浏览器 + 设置 + 脚本列表**，不含原版的 Lua 运行时、OCR、
  注入、远控、加密格式这些重功能。原版的核心能力靠越狱环境下的
  `1ferver` daemon 和 tweak 注入，复刻版只在有 daemon 的机器上能跑脚本。
- 原版的图标是自带 PNG 图标集（`xxte-white-icons.plist`），复刻版用 SF Symbols 代替。
- 原版的语法高亮用 Sublime Text 风格的 `.tmLanguage`，复刻版用等宽字体代替。
- 复刻版只在本机用 `swiftc -parse` / `-typecheck`（Swift 5.10.1, Linux）验过语法，
  **未在 iOS SDK 下编译过**——真正的编译在 CI 的 macOS runner 上做。

## 工具

- `ldid`：<https://github.com/ProcursusTeam/ldid/releases>（v2.1.5-procursus8）
  Linux 用 `ldid_linux_x86_64`，macOS 用 `ldid_macosx_arm64`
- 本机路径：`/workspace/tools/ldid`
