# entitlements

| 文件 | 用途 |
|---|---|
| `minimal.entitlements.plist` | **复刻版实际使用的**。`build-swiftui.sh` 默认读它。application-identifier 是 `com.yoyulyvw.xxtouchreplica`，与原版不同，所以能和原版共存安装。 |
| `original-XXTExplorer.entitlements.plist` | 从原版 `XXTExplorer` 二进制里提取的完整 378 条 entitlement，**只作参考**，任何脚本都不会用它。保留它是为了能对照原版私有权限清单。 |

复刻版需要的私有权限就这 7 条：

- `platform-application` —— 以系统应用身份运行
- `task_for_pid-allow` —— 调试/注入别的进程（原版靠这个做输入注入）
- `get-task-allow` —— 允许附加调试器
- `com.apple.private.security.no-sandbox` —— 关闭沙盒
- `com.apple.private.security.no-container` —— 不进容器
- `com.apple.private.security.storage.AppBundles` / `.AppDataContainers` —— 跨容器访问

TrollStore 不校验证书链，只要这些 entitlement 在、签名自洽就能装。
