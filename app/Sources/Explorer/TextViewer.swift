import SwiftUI

/// 文本查看 / 编辑。
///
/// 原版的编辑页有主题选择（`SKTheme.plist` 里 24 个 .tmTheme：Monokai、
/// Solarized Dark/Light、Oceanic、Twilight ...）、字体（`SKFont.plist`，
/// 内置 SourceCodePro 四款 .otf）和语法定义（`SKLanguage.plist` +
/// json/lua/txt/xml.tmLanguage）。原版用的是 Sublime Text 风格语法定义，
/// 这里用等宽字体代替。
///
/// iOS 15：`SystemFont.system(size:design:)` 的 `.monospaced` 设计是 iOS 16 才有的，
/// 这里改用 `UIFont.monospacedSystemFont(ofSize:weight:)` 包一层。
struct TextViewer: View {
    let entry: FileEntry
    @State private var text: String = ""
    @State private var isEditing = false
    @State private var themeName: String = "Monokai"
    @State private var fontSize: Double = 14

    /// 原版 `SKTheme.plist` 里的主题名。
    static let themeNames = [
        "Monokai", "Solarized (Dark)", "Solarized (Light)", "Oceanic",
        "Oceanic (Eighties)", "Twilight", "Cobalt", "Tomorrow Night (Blue)",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isEditing {
                TextEditor(text: $text)
                    .font(monoFont)
                    .padding(8)
            } else {
                ScrollView {
                    Text(text)
                        .font(monoFont)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle(entry.name)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(isEditing ? L("Done") : L("Edit")) { isEditing.toggle() }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    ForEach(Self.themeNames, id: \.self) { name in
                        Button(name) { themeName = name }
                    }
                    Divider()
                    ForEach([12, 14, 16, 18, 20], id: \.self) { s in
                        Button("\(Int(s))pt") { fontSize = s }
                    }
                } label: { Label(L("Style"), systemImage: "paintbrush") }
            }
        }
        .onAppear(perform: load)
    }

    /// iOS 15 没有 `.monospaced` 这个 Font.Design，用 UIKit 的等宽字体包装。
    private var monoFont: Font {
        Font(UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular))
    }

    private func load() {
        guard let data = try? Data(contentsOf: entry.url) else { return }
        text = String(data: data, encoding: .utf8) ?? ""
    }
}
