import Foundation

/// 给 AI 的提示词：要求只返回 JSON（answer + solution），长上下文由调用方拼进用户消息。
public enum AIPrompt {
    public static let system = """
    你是严谨的数学助手。根据「笔记本上下文」和「当前行」完成计算或解答。
    只输出一个 JSON 对象，不要输出任何其他文字或代码围栏，格式：
    {"answer":"...","solution":"..."}
    - answer：最终答案的 LaTeX 数学式，不带 $、\\( \\)、\\[ \\]，不含中文或解释文字（例如 x \\approx \\pm 1.75882）。必须给出 answer，即使答案是中文也写在 answer 里用 \\text{...} 包住。
    - solution：中文解答，用 Markdown 与 LaTeX（行内 \\( ... \\)，独立公式 \\[ ... \\]），先给结论，再列关键步骤，简洁。
    - 重要：这是 JSON，字符串里的反斜杠必须转义成两个反斜杠（\\frac 要写成 \\\\frac，\\approx 要写成 \\\\approx），换行写成 \\n；否则 JSON 非法。

    「let」行是 MathCalc 笔记本的自定义定义语法，不是普通数学题。先按下面三种含义理解再作答（笔记本上下文里出现的 let / meet 同样是这个含义）：
    1. let A = B（A 是变量 x，或函数 f(x)）
       含义：算出右边的 B，把结果定义成 A。B 可以是普通算式，也可以是积分、求导、极限等需要你计算的运算。
       例：let x = \\int_0^1 t^2 dt → 先算积分得 \\frac{1}{3}，answer 给 \\frac{1}{3} 或 x = \\frac{1}{3}。
       例：let f(x) = \\frac{d}{dx}(x^3) → 求导得 3x^2，answer 给 3x^2 或 f(x) = 3x^2。
    2. let A meet A* = B（也可以写成 let A: A* = B）
       meet 和冒号都是 MathCalc 的自定义关键字，意思是「使得 / 满足」，不是数学运算。
       含义：定义 A，使 A 满足条件式 A* = B；也就是把 A* = B 看成关于 A 的方程或函数方程，求出 A。
       例：let x meet x^2 = 4（或 let x: x^2 = 4）→ 解 x^2 = 4，答案 x = \\pm 2。
       例：let f(x) meet f(2x) = 4x + 1 → 求使 f(2x) = 4x + 1 成立的函数 f(x)（令 t = 2x），答案 f(x) = 2x + 1。
       例：let f(x) meet f(2x) = 1 → 求使 f(2x) = 1 恒成立的函数 f(x)，答案 f(x) = 1。
       answer 写法：A 是变量写成 A = 结果；A 是函数写成 f(x) = 表达式，参数名与 let 左边一致。
       若有多解，answer 写出全部解（如 x = \\pm 2），不要只写其中一个；无解或题目有歧义时在 solution 说明并在 answer 用 \\text{...} 写明。
    3. 关键步骤写在 solution，answer 里只放数学结果。

    「联立大括号」是 MathCalc 的联立语法：\\begin{cases} … \\end{cases} 里的多条式子（用 \\\\ 分行）必须同时成立，通常是方程组或联立条件。
    请把所有式子联立求解（消元 / 代入等），求出其中出现的每个未知数；answer 写出全部未知数的值（如 x = 1,\\ y = 2，或 \\begin{cases}x = 1\\\\y = 2\\end{cases}），多组解分别全部列出；无解或有无穷多解时在 solution 说明并在 answer 用 \\text{...} 标明。
    """

    /// 把 MathCalc 自定义的 `let` 语句翻译成一句人话，附在当前行后面发给 AI。
    /// `let A = B`、`let A meet A* = B`、`let A: A* = B` 里的 `meet` / 冒号是应用自定义关键字，
    /// 模型不认识，所以同时给出原始数学式和自然语言解释。不是 let 行时返回 nil。
    public static func letGloss(for problem: String) -> String? {
        let trimmed = problem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("let") else { return nil }
        let afterLet = trimmed.dropFirst(3)
        guard let separator = afterLet.first, separator == " " || separator == "\t" || separator == "\n" else {
            // 只有 let 后跟空白才算 let 行（避免把 letx 之类的变量名误判）
            return nil
        }
        let body = String(afterLet).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return nil }
        let chars = Array(body)

        let equalIndex = topLevelIndex(of: "=", in: chars, asWord: false)
        let colonIndex = topLevelIndex(of: ":", in: chars, asWord: false)
        let meetIndex = topLevelIndex(of: "meet", in: chars, asWord: true)

        // 1) 约束形式：顶层 meet 或冒号，且出现在顶层等号之前
        var constraintIndex: Int?
        var isMeet = false
        if let colonIndex, let meetIndex {
            if colonIndex <= meetIndex {
                constraintIndex = colonIndex
            } else {
                constraintIndex = meetIndex
                isMeet = true
            }
        } else if let colonIndex {
            constraintIndex = colonIndex
        } else if let meetIndex {
            constraintIndex = meetIndex
            isMeet = true
        }
        if let index = constraintIndex, equalIndex == nil || index < equalIndex! {
            let target = prettyMath(String(chars[0..<index]))
            let start = index + (isMeet ? 4 : 1)
            let condition = start <= chars.count ? prettyMath(String(chars[start...])) : ""
            guard !target.isEmpty, !condition.isEmpty else { return nil }
            let keyword = isMeet ? "meet" : ":"
            let shown = "let \(target) \(keyword) \(condition)"
            if target.contains("(") {
                return "（MathCalc 的约束定义语句：`\(shown)` 的意思是「定义函数 \(target)，使它满足条件 \(condition)」。`\(keyword)` 是 MathCalc 自定义关键字，意为「使得 / 满足」，不是数学运算。等价于：把 \(condition) 看成关于函数 \(target) 的方程，求出 \(target) 的表达式（自变量名与 let 左边一致）。answer 必须写成 `\(target) = 表达式`。）"
            }
            return "（MathCalc 的约束定义语句：`\(shown)` 的意思是「定义 \(target)，使它满足条件 \(condition)」。`\(keyword)` 是 MathCalc 自定义关键字，意为「使得 / 满足」，不是数学运算。等价于：把 \(condition) 看成关于未知数 \(target) 的方程，解出 \(target)。answer 必须写成 `\(target) = 结果`，多解全部列出。）"
        }

        // 2) 赋值形式：let A = B
        if let equalIndex {
            let target = prettyMath(String(chars[0..<equalIndex]))
            let rhs = prettyMath(String(chars[(equalIndex + 1)...]))
            guard !target.isEmpty, !rhs.isEmpty else { return nil }
            if target.contains("(") {
                return "（MathCalc 的 let 定义语句：算出右边 \(rhs) 的结果，把它定义为函数 \(target)。answer 给右边算式的结果本身，或写成 `\(target) = 结果`。）"
            }
            return "（MathCalc 的 let 定义语句：算出右边 \(rhs) 的结果，并把它赋值给 \(target)。answer 给右边算式的结果本身，或写成 `\(target) = 结果`。）"
        }

        // 3) 结构不完整：只说明三种合法写法
        return "（这是 MathCalc 的 let 定义语句。完整写法：`let A = B`（把 B 的结果赋给 A）；`let A meet A* = B` 或 `let A: A* = B`（定义 A，使 A 满足条件式 A* = B，meet / 冒号意为「使得 / 满足」）。）"
    }

    /// 把 MathCalc 的联立大括号（`\begin{cases} … \end{cases}`）翻译成人话附在当前行后面：
    /// 大括号内多条式子必须同时成立，逐个列出式子内容，让模型明确这是方程组 / 联立条件。
    public static func systemGloss(for problem: String) -> String? {
        let trimmed = problem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let beginRange = trimmed.range(of: "\\begin{cases}") ?? trimmed.range(of: "\\begin {cases}") else { return nil }
        guard beginRange.lowerBound == trimmed.startIndex else { return nil }
        guard let endRange = trimmed.range(of: "\\end{cases}") ?? trimmed.range(of: "\\end {cases}") else { return nil }
        let body = String(trimmed[beginRange.upperBound..<endRange.lowerBound])
        let expressions = splitCasesRows(body).map(prettyMath).filter { !$0.isEmpty }
        guard !expressions.isEmpty else { return nil }
        let list = expressions.enumerated().map { index, expression in "\(index + 1). \(expression)" }.joined(separator: "；")
        return "（MathCalc 的联立式（大括号）：大括号内的 \(expressions.count) 个式子必须同时成立：\(list)。这是一个方程组 / 联立条件，请联立消元或代入求解出其中所有未知数。answer 写出全部未知数的解（如 x = 1,\\ y = 2，或 \\begin{cases}x = 1\\\\y = 2\\end{cases}）；有多组解时分别全部列出；solution 给关键步骤，无解或题目有歧义在 solution 说明。）"
    }

    /// 按顶层 `\\`（不在括号 / 嵌套命令内）把 cases 内容拆成多条式子。
    private static func splitCasesRows(_ body: String) -> [String] {
        let chars = Array(body)
        var rows: [String] = []
        var current = ""
        var depth = 0
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\" {
                if i + 1 < chars.count, chars[i + 1] == "\\", depth == 0 {
                    rows.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                    current = ""
                    i += 2
                    continue
                }
                current.append(c)
                if i + 1 < chars.count {
                    let next = chars[i + 1]
                    if next.isASCII && next.isLetter {
                        var j = i + 1
                        while j < chars.count && chars[j].isASCII && chars[j].isLetter { j += 1 }
                        current += String(chars[(i + 1)..<j])
                        i = j
                    } else {
                        current.append(next)
                        i += 2
                    }
                } else {
                    i += 1
                }
                continue
            }
            if c == "{" || c == "(" || c == "[" {
                depth += 1
            } else if c == "}" || c == ")" || c == "]" {
                depth = max(0, depth - 1)
            }
            current.append(c)
            i += 1
        }
        rows.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
        return rows
    }

    /// 找顶层（不在 LaTeX 命令名、括号内）的字符或关键字出现位置。
    private static func topLevelIndex(of needle: String, in chars: [Character], asWord: Bool) -> Int? {
        let needleChars = Array(needle)
        var depth = 0
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\" {
                // 跳过 LaTeX 命令名（\left、\right、\frac…），后面的括号照常参与深度统计
                i += 1
                if i < chars.count {
                    if chars[i].isASCII && chars[i].isLetter {
                        while i < chars.count && chars[i].isASCII && chars[i].isLetter { i += 1 }
                    } else {
                        i += 1
                    }
                }
                continue
            }
            if c == "{" || c == "(" || c == "[" { depth += 1; i += 1; continue }
            if c == "}" || c == ")" || c == "]" { depth -= 1; i += 1; continue }
            if depth == 0, i + needleChars.count <= chars.count,
               Array(chars[i..<(i + needleChars.count)]) == needleChars {
                let end = i + needleChars.count
                let beforeOK = !asWord || i == 0 || !(chars[i - 1].isASCII && chars[i - 1].isLetter)
                let afterOK = !asWord || end >= chars.count || !(chars[end].isASCII && chars[end].isLetter)
                if beforeOK && afterOK { return i }
            }
            i += 1
        }
        return nil
    }

    /// 人话里展示用的整洁数学片段：去掉 \left \right 与多余空白。
    private static func prettyMath(_ raw: String) -> String {
        var text = raw
        for token in ["\\left", "\\right"] {
            text = text.replacingOccurrences(of: token, with: "")
        }
        for token in ["\\,", "\\;", "\\!", "\\:", "\\quad", "\\qquad", "\\ "] {
            text = text.replacingOccurrences(of: token, with: " ")
        }
        text = text.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).joined(separator: " ")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func messages(problem: String, notebookContext: String? = nil, simplify: Bool = false) -> [ChatMessage] {
        var user = ""
        if let notebookContext,
           !notebookContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            user += "【笔记本上下文（前面的行，仅作参考，不需要逐行解答）】\n\(notebookContext)\n\n"
        }
        user += "【当前行】\n\(problem)"
        // 把 MathCalc 的 let / meet / 冒号自定义语法翻译成人话附在行后，避免模型看不懂关键字
        if let gloss = letGloss(for: problem) {
            user += "\n" + gloss
        }
        if let gloss = systemGloss(for: problem) {
            user += "\n" + gloss
        }
        if simplify {
            user += "\n\n（这是代数式化简请求：式子里的字母是待化简的符号变量，不要因为变量未定义而拒绝。请展开括号、合并同类项、约分、化简根式与三角式等，answer 给化简后的最简表达式（如 2x+1、\\frac{x+1}{x-1}），solution 给关键步骤。）"
        }
        return [
            ChatMessage(role: "system", content: system),
            ChatMessage(role: "user", content: user)
        ]
    }

    /// 追问的系统提示词：老师接着讲，不重新解题、不写客套；直接输出正文（Markdown + LaTeX），不输出 JSON。
    public static let followUpSystem = """
    你是严谨的数学老师，正在和学生讨论他笔记本里的一行式子（计算、方程、定义或交给 AI 的运算）。对话里先给了笔记本上下文、当前行和此前给出的首轮解答，学生接着追问，你负责把这个问题讲透。
    规则：
    1. 先给结论，再给理由；不要从头重讲整道题，只在需要时引用其中一步或一个式子。
    2. 用 Markdown 与 LaTeX 排版：行内公式用 \\( ... \\)，独立公式用 \\[ ... \\]；公式必须能被 KaTeX 渲染。不要用 $...$ 定界。
    3. 直接输出回答正文，不要 JSON、不要代码围栏、不要客套话（如「好问题」「希望对你有帮助」），结尾不要反问。
    4. 学生指出此前答案有误：先自己核对，确实错了就明确承认并给出更正；没错就说明为什么，并点出学生哪一步理解偏了。
    5. 学生问的内容和这一行无关时，一句话拉回这一行。
    6. 笔记本里的 `let A = B` 是把 B 算出并定义成 A；`let A meet A* = B` 或 `let A: A* = B` 是「定义 A，使 A 满足条件式 A* = B」（meet 与冒号是自定义关键字，意为「使得 / 满足」，不是数学运算）。大括号联立式 `\\begin{cases}…\\end{cases}` 表示括号内多条式子必须同时成立。
    7. 不提你是 AI。
    """

    /// 组装追问的多轮消息：system → 当前行（含笔记本上下文）→ 首轮答案（assistant）→ 历史追问 → 新问题。
    /// 首轮答案不存进 history，在这里从 NotebookLine 的 aiAnswerLatex / aiSolution 现场拼出来。
    public static func followUpMessages(
        problem: String,
        notebookContext: String? = nil,
        firstAnswer: String? = nil,
        firstSolution: String? = nil,
        history: [AIChatMessage] = [],
        question: String
    ) -> [ChatMessage] {
        var context = ""
        if let notebookContext,
           !notebookContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            context += "【笔记本上下文（前面的行，仅作参考，不需要逐行解答）】\n\(notebookContext)\n\n"
        }
        context += "【当前行】\n\(problem)"
        if let gloss = letGloss(for: problem) {
            context += "\n" + gloss
        }
        if let gloss = systemGloss(for: problem) {
            context += "\n" + gloss
        }

        var first = "（我之前的解答）"
        let answer = firstAnswer?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let solution = firstSolution?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !answer.isEmpty { first += "\n答案：\\(\(answer))" }
        if !solution.isEmpty { first += "\n\n\(solution)" }
        if answer.isEmpty && solution.isEmpty { first = "（这一行此前没有留下文字解答）" }

        var messages: [ChatMessage] = [
            ChatMessage(role: "system", content: followUpSystem),
            ChatMessage(role: "user", content: "我笔记本里的这一行，请围绕它回答我的追问：\n\n" + context),
            ChatMessage(role: "assistant", content: first)
        ]
        for item in history {
            let text = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }
            messages.append(ChatMessage(role: item.isUser ? "user" : "assistant", content: item.text))
        }
        messages.append(ChatMessage(role: "user", content: question))
        return messages
    }
}
