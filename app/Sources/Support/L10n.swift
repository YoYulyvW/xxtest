import Foundation

/// 本地化。
///
/// 原版的界面文案全部走 \`NSLocalizedString\`，语言包在
/// \`zh-Hans.lproj/Localizable.strings\`（本复刻版已把授权相关的 45 个 key 剔除）。
/// 这里沿用同一套 key，缺 key 时回退到 key 本身，不至于显示空白。
func L(_ key: String) -> String {
    let value = NSLocalizedString(key, comment: "")
    return value.isEmpty ? key : value
}

/// 带参数的本地化。原版格式串如 \`"New Version: %@"\`。
func Lf(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), arguments: args)
}
