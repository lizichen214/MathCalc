import SwiftUI

/// 「怎么用」语法速查面板。以后新增语法只要往 `topics` 里加条目。
struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("MathCalc 怎么用")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                    Text("语法速查 · 以后新增的语法也会收在这里")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Button("完成") { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ForEach(Self.topics) { topic in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(topic.title)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Color.accentColor)

                            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                                ForEach(topic.items) { item in
                                    GridRow(alignment: .firstTextBaseline) {
                                        HelpCode(code: item.code)
                                            .frame(maxWidth: 300, alignment: .leading)
                                        Text(item.note)
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }

                            if let footnote = topic.footnote {
                                Text(footnote)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, 2)
                            }
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 700, height: 760)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - 语法条目

    private static let topics: [HelpTopic] = [
        HelpTopic(
            title: "1 · let 定义（赋值 / 函数）",
            items: [
                HelpItem(code: "let x = 2·9+4", note: "定义变量 x = 22；下面的行可以直接用 x。"),
                HelpItem(code: "let a = \\frac{1}{3}", note: "精确分数也会带进环境：a + 1/3 → 2/3。"),
                HelpItem(code: "let f(x) = x^2 + 2x", note: "定义函数，下面 f(3) → 15；定义行不显示输出。"),
                HelpItem(code: "let g(x, y) = x + y", note: "多参数函数：g(2, 3) → 5。"),
                HelpItem(code: "let f(x) = \\frac{\\mathrm{d}}{\\mathrm{d}x}(x^2)", note: "右边本地算不了（求导 / 积分等）时按 ⌘↩ 交给 AI；AI 算出 2x 自动成为 f(x) 的定义。")
            ],
            footnote: "不带冒号的 let 后面必须直接接 =。左边 A 只能是变量名（x、y、z、x_1）或函数定义（f(x)、f(t)、g(x)）；2x、f(2x)、f'(x)、3f(x)、f(f(x)) 都不合法。let 必须写在行首，出现在式子中间会报违规，也是保留字。"
        ),
        HelpTopic(
            title: "2 · let 约束定义：用含 A 的式子求 A",
            items: [
                HelpItem(code: "let x: x^2 = 4", note: "冒号形式：让 AI 解含 x 的方程。let x meet x^2 = 4 等价。"),
                HelpItem(code: "let x: x + 2 = 5", note: "唯一解时自动绑定：x = 3，下面 x + 1 → 4。"),
                HelpItem(code: "let f(x) meet f(2x) = 1", note: "用含 f 的条件式求函数：AI 解出 f(x) = 1 并绑定 f，f(5) → 1。"),
                HelpItem(code: "let f(t): f(2t) = 4t^2", note: "定义 f(t) = t^2，下面 f(3) → 9。")
            ],
            footnote: "A 可以是变量名或函数定义，约束里允许 A 参与部分运算（同样可以写 f(2x)、f'(x) 等）。meet 与 : 等价，写在 A 后面。多解（如 x = ±2）只在行尾显示 AI 答案，不会绑定成单一变量；解出唯一数值或表达式时才写入下面的环境。"
        ),
        HelpTopic(
            title: "3 · 普通 = 是方程，不是赋值",
            items: [
                HelpItem(code: "x = 2·9+4", note: "这是方程（求解 x），按 ⌘↩ 交给 AI。要赋值请写 let x = 2·9+4。"),
                HelpItem(code: "x^2 - 5x + 6 = 0", note: "方程，按 ⌘↩；AI 答案显示在行尾，解答在右栏。")
            ],
            footnote: "同一个等号的身份由行首有没有 let 决定，所以不会再出现“到底是解方程还是赋值”的歧义。"
        ),
        HelpTopic(
            title: "4 · 联立大括号（方程组）",
            items: [
                HelpItem(code: "Shift+Enter", note: "在普通行按 Shift+Enter：当前内容变成大括号里第一条式子，下面增加一条空式子并聚焦。"),
                HelpItem(code: "x + y = 3  ⇧↩  x - y = 1", note: "大括号里再按 Shift+Enter 继续追加式子；Tab / Shift+Tab 在式子之间切换。"),
                HelpItem(code: "⌘↩", note: "把整组联立式交给 AI 联立求解；全部未知数的解显示在行尾，步骤在右栏。"),
                HelpItem(code: "Backspace", note: "光标在空式子里按 Backspace 删掉这一条；只剩一条时自动收拢回普通行。")
            ],
            footnote: "大括号保存为 LaTeX 的 cases 环境（\\begin{cases} … \\end{cases}），重新打开笔记本会自动还原成多条输入框。普通 Enter 仍在大括号下方新起一行；let / meet 行按 Shift+Enter 不生效（保持定义语义）。"
        ),
        HelpTopic(
            title: "5 · 直接计算（本地引擎）",
            items: [
                HelpItem(code: "1/2 + 1/4", note: "主题色精确值 3/4，灰色小字小数近似 0.75。"),
                HelpItem(code: "\\sin(\\pi/2) + \\log_2 8", note: "本地立即求值，例如这个 → 4。"),
                HelpItem(code: "\\log(9, 3)", note: "带底数的对数：前面的数是底数，log(9, 3) = log₉ 3 = 1/2，与 \\log_{9}(3) 等价。"),
                HelpItem(code: "\\sqrt{2}", note: "没有精确形式时，主题色直接给小数近似。"),
                HelpItem(code: "x^2 + 2x + 1", note: "含变量的代数式：本地能化简就化简（展开括号、合并同类项）；变量已定义时主题色主显示不代入的化简式，灰色小字显示代入后的数值（如 let x = 2 时下方显示 9）。"),
                HelpItem(code: "\\frac{x^2-1}{x-1}", note: "本地化简不了的（符号分母、根式、三角等）显示「⌘↩ 化简」，点一下或按 ⌘↩ 交给 AI；大型运算面板「常用 AI 运算 → 化简」也在这里。")
            ],
            footnote: "本地支持四则、乘方、阶乘、百分号、三角 / 反三角 / 双曲、对数与指数、根式、取整与符号、最值、组合数等；底部函数面板列出了全部内置函数，点击即可插入模板。含未定义变量的多项式代数式不再提示「变量未定义」：本地先尝试多项式化简（精确有理系数），成功就直接显示化简式，失败则交给 AI 化简。"
        ),
        HelpTopic(
            title: "6 · 交给 AI（⌘↩）",
            items: [
                HelpItem(code: "\\int_0^1 x^2\\,dx", note: "积分、导数、极限、求和、求积等本地不做的运算，填好后按 ⌘↩。"),
                HelpItem(code: "化简 (x+1)^2 - x^2", note: "自然语言也可以；请求会自动带上笔记本上下文。"),
                HelpItem(code: "解方程组 …", note: "方程、不等式、高级代数都走 AI；方程组用 Shift+Enter 展开大括号写多行。")
            ],
            footnote: "AI 的答案显示在当前行右下角（主题色），详细解答与思考过程在右侧面板。首轮解答完成后，右侧面板底部可以「追问 AI」：每次追问都会带上当前行、首轮答案和之前的全部聊天记录（可选一条删除或清空）；修改这一行或重新生成答案会清空追问记录。普通 AI 结果不会改变本地环境；只有写在 let 定义行里的 AI 结果会被绑定成变量 / 函数。"
        ),
        HelpTopic(
            title: "7 · 操作与快捷键",
            items: [
                HelpItem(code: "Enter", note: "新建下一行并聚焦。"),
                HelpItem(code: "Shift+Enter", note: "展开 / 追加联立大括号里的式子（普通行变联立块）。"),
                HelpItem(code: "Backspace", note: "空行时删除本行并回到上一行（× 按钮也能删行）；联立块里删掉空式子。"),
                HelpItem(code: "⌘N", note: "在当前文件夹新建一本 `.mcalc`（默认名「笔记本 N」）并切换过去。"),
                HelpItem(code: "⇧⌘N", note: "新建窗口：每个窗口可各自打开不同 `.mcalc` 文件。"),
                HelpItem(code: "⌘O", note: "打开任意 `.mcalc` 文件（侧栏随之切到它所在目录）。"),
                HelpItem(code: "⌘S", note: "立即保存当前文件（平时编辑 / Enter / ⌘↩ 也会自动写回）。"),
                HelpItem(code: "⇧⌘S", note: "另存为新的 `.mcalc` 文件并切换过去（保留原文件）。"),
                HelpItem(code: "⌘W", note: "关闭当前窗口（⇧⌘N 可再开新窗口）。"),
                HelpItem(code: "⌘↩", note: "把当前行交给 AI；let 定义行用 AI 计算结果完成定义。"),
                HelpItem(code: "⇧⌘T", note: "显示 / 隐藏底部函数面板与大型运算面板。"),
                HelpItem(code: "⇧⌘A", note: "显示 / 隐藏右侧 AI 面板。"),
                HelpItem(code: "⌘/", note: "打开这份「怎么用」语法速查；⌘, 打开设置。"),
                HelpItem(code: "点击红色 let", note: "取消这一行的 let 定义模式。"),
                HelpItem(code: "点击红色 meet", note: "取消 meet 条件拆分，把左右两边拼回一个输入框（右框行首按 Backspace 也一样）。")
            ],
            footnote: "修改或删除任意一行后，下面所有行会自动重算；删掉定义行后，依赖它的 let 定义行会提示未定义，普通表达式则按符号化简显示。函数面板 / 大型运算面板点击按钮会把模板插入当前行光标处，填好占位框再计算。"
        ),
        HelpTopic(
            title: "8 · 笔记本文件（.mcalc）",
            items: [
                HelpItem(code: "启动欢迎页", note: "打开 App 先看到欢迎页（不会直接进入空白编辑器）；点「新建文件」「打开文件…」或从左侧列表选择已有文件后，才能开始编辑。"),
                HelpItem(code: "每本一个文件", note: "每个笔记本就是一个外部 `.mcalc` 文件（UTF-8 JSON：format = mathcalc.notebook、version = 1、title、lines，含已有的 AI 答案 / 解答 / 追问）；每次修改、Enter 换行、⌘↩、⌘S 都会写回文件，没有导出 / 导入。"),
                HelpItem(code: "⌘S / ⇧⌘S", note: "⌘S 立即保存当前文件；⇧⌘S 另存为新的 `.mcalc` 文件并切换过去（原文件保留）。"),
                HelpItem(code: "默认位置", note: "新建的文件放在 `~/MathCalc/`；启动默认记住上次打开的文件夹；首次启动新版本会把旧内部库里的笔记本自动迁成 `.mcalc` 文件。"),
                HelpItem(code: "同目录列表", note: "侧栏列出当前文件所在目录的全部 `.mcalc` 文件，点击切换；在 Finder 里增删文件后切回 App 会自动刷新。"),
                HelpItem(code: "⌘N / 侧栏 +", note: "在当前目录新建一本 `.mcalc`，默认名「笔记本 1、2…」。"),
                HelpItem(code: "⌘O / 侧栏文件夹", note: "选择任意 `.mcalc` 文件打开；侧栏随之扫描该文件所在目录。"),
                HelpItem(code: "双击 .mcalc", note: "已注册到本 App；Finder 双击或「打开方式」直接打开到当前窗口。"),
                HelpItem(code: "侧栏右键", note: "重命名…（直接改磁盘文件名，重名自动加编号）、在 Finder 中显示、删除（移到废纸篓，可恢复）。")
            ],
            footnote: "所有内容始终保存在你磁盘上的 `.mcalc` 文件里；修改自动写回，⌘S 可随时强制保存，没有导出概念。多个窗口可以各自打开不同文件。"
        )
    ]
}

private struct HelpTopic: Identifiable {
    let id = UUID()
    let title: String
    let items: [HelpItem]
    let footnote: String?
}

private struct HelpItem: Identifiable {
    let id = UUID()
    let code: String
    let note: String
}

/// 代码样式：`let ` 前缀红色等宽粗体，其余等宽。
private struct HelpCode: View {
    let code: String

    var body: some View {
        Group {
            if code.hasPrefix("let ") {
                (Text("let").font(.system(size: 12.5, weight: .heavy, design: .monospaced)).foregroundColor(.red)
                    + Text(String(code.dropFirst(3))).font(.system(size: 12.5, design: .monospaced)))
            } else {
                Text(code).font(.system(size: 12.5, design: .monospaced))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }
}
