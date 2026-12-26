import Foundation

/// `let` 右边的内容：本地能直接解析成表达式，或者需要交给 AI 计算。
public enum LetRHS: Equatable {
    case expression(Expression)
    case needsAI(String)
}

/// 一行输入解析后的语句类型（笔记本语义层用）。
public enum MathStatement: Equatable {
    case empty
    /// `let x = B` / `let f(x) = B`：parameters 为 nil 表示变量定义
    case letBinding(name: String, parameters: [String]?, rhs: LetRHS)
    /// `let A: A* = B` 或 `let A meet A* = B`：用含 A 的条件式定义 A
    case letConstraint(name: String, parameters: [String]?, constraint: String)
    /// 普通求值式
    case expression(Expression)
    /// 方程 / 不等式（本地不求解，交给 AI）
    case relation(String)
    /// 自然语言或包含本地不支持的数学符号（希腊…以外的高级记法），交给 AI
    case prose(String)
    case failure(String)
}

enum LaTeXToken: Equatable {
    case number(Double)
    case identifier(String)
    case command(String)
    case lbrace, rbrace, lparen, rparen, lbracket, rbracket, pipe
    case plus, minus, star, slash, caret, underscore, bang, percent, comma, colon
    case equal, less, greater, lessEqual, greaterEqual, notEqual
    case unsupported(String)
    case unknownCommand(String)

    var isRelation: Bool {
        switch self {
        case .equal, .less, .greater, .lessEqual, .greaterEqual, .notEqual:
            return true
        default:
            return false
        }
    }

    var display: String {
        switch self {
        case .number(let value): return MathFormat.string(value)
        case .identifier(let name): return name
        case .command(let name): return "\\" + name
        case .lbrace: return "{"
        case .rbrace: return "}"
        case .lparen: return "("
        case .rparen: return ")"
        case .lbracket: return "["
        case .rbracket: return "]"
        case .pipe: return "|"
        case .plus: return "+"
        case .minus: return "-"
        case .star: return "×"
        case .slash: return "÷"
        case .caret: return "^"
        case .underscore: return "_"
        case .bang: return "!"
        case .percent: return "%"
        case .comma: return ","
        case .colon: return ":"
        case .equal: return "="
        case .less: return "<"
        case .greater: return ">"
        case .lessEqual: return "≤"
        case .greaterEqual: return "≥"
        case .notEqual: return "≠"
        case .unsupported(let name): return name
        case .unknownCommand(let name): return "\\" + name
        }
    }
}

/// 把 MathLive 输出的 LaTeX 切成 Token。
///
/// 与纯文本 Tokenizer 的分工：
/// - 字母在 LaTeX 里天然是单个 token（`xy` → x、y），`x1` 这种紧挨数字的保留为下标感变量；
/// - `\frac`、`\sqrt`、`\left`、`\right` 是命令 token，由 Parser 做结构解析；
/// - `\cdot` `\times` `\div` `\le` `\ge` `\ne` 归一成运算符；
/// - 希腊字母、`\pi`、`\tau`、`\phi` 映射成引擎里的标识符；
/// - 本地不支持的常见高级记号（`\lim`、`\sum`、`\int`、`\infty`、`\partial`、`'` …）归为 `.unsupported`，由上层交给 AI；
/// - 认不出的命令 → `.unknownCommand`，报「未知命令」。
struct LaTeXLexer {
    private static let greekLetters: [String: String] = [
        "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "varepsilon": "ε",
        "zeta": "ζ", "eta": "η", "theta": "θ", "vartheta": "θ", "iota": "ι", "kappa": "κ",
        "lambda": "λ", "mu": "μ", "nu": "ν", "xi": "ξ", "rho": "ρ", "varrho": "ρ",
        "sigma": "σ", "varsigma": "ς", "upsilon": "υ", "chi": "χ", "psi": "ψ", "omega": "ω",
        "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Xi": "Ξ",
        "Pi": "Π", "Sigma": "Σ", "Phi": "Φ", "Psi": "Ψ", "Omega": "Ω"
    ]

    private static let spacingCommands: Set<String> = [
        "quad", "qquad", "enspace", "thinspace", "medspace", "thickspace", "negthinspace",
        "displaystyle", "textstyle", "scriptstyle", "limits", "nolimits"
    ]

    private static let unsupportedCommands: Set<String> = [
        "lim", "sum", "prod", "int", "oint", "to", "rightarrow", "leftarrow", "leftrightarrow",
        "Rightarrow", "Leftarrow", "Leftrightarrow", "implies", "iff", "infty", "partial", "nabla",
        "forall", "exists", "in", "notin", "subset", "subseteq", "cup", "cap",
        "approx", "equiv", "sim", "simeq", "propto", "pm", "mp",
        "ldots", "cdots", "dots", "vdots", "ddots",
        "begin", "end", "matrix", "pmatrix", "bmatrix", "vmatrix", "array", "cases",
        "vec", "hat", "bar", "overline", "tilde", "widetilde", "widehat", "dot", "ddot",
        "text", "textrm", "textbf", "mbox", "mathrm", "mathbf", "mathbb", "mathcal", "operatorname",
        "overbrace", "underbrace", "boxed", "color", "tag", "label", "notag", "nonumber",
        "stackrel", "overset", "underset", "langle", "rangle", "lfloor", "rfloor", "lceil", "rceil",
        "lvert", "rvert", "lVert", "rVert", "bigl", "bigr", "Bigl", "Bigr", "biggl", "biggr",
        "binom", "choose"
    ]

    private static func isDigit(_ c: Character) -> Bool {
        c.isASCII && c.isNumber
    }

    static func tokenize(_ input: String) throws -> [LaTeXToken] {
        let chars = Array(input)
        var tokens: [LaTeXToken] = []
        var i = 0

        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace || c == "~" {
                i += 1
                continue
            }

            // 数字
            if isDigit(c) || (c == "." && i + 1 < chars.count && isDigit(chars[i + 1])) {
                let start = i
                while i < chars.count && isDigit(chars[i]) { i += 1 }
                if i < chars.count && chars[i] == "." {
                    i += 1
                    while i < chars.count && isDigit(chars[i]) { i += 1 }
                }
                if i < chars.count && (chars[i] == "e" || chars[i] == "E") {
                    var j = i + 1
                    if j < chars.count && (chars[j] == "+" || chars[j] == "-") { j += 1 }
                    if j < chars.count && isDigit(chars[j]) {
                        i = j
                        while i < chars.count && isDigit(chars[i]) { i += 1 }
                    }
                }
                let text = String(chars[start..<i])
                guard let value = Double(text), value.isFinite else { throw MathError.overflow }
                tokens.append(.number(value))
                continue
            }

            // 反斜杠命令
            if c == "\\" {
                guard i + 1 < chars.count else {
                    throw MathError.unexpectedCharacter(c, i + 1)
                }
                let next = chars[i + 1]
                if next.isASCII && next.isLetter {
                    var j = i + 1
                    while j < chars.count && chars[j].isASCII && chars[j].isLetter { j += 1 }
                    let name = String(chars[(i + 1)..<j])
                    i = j
                    // `\operatorname{atan2}` 这类标准函数写法：名字含数字（如 atan2），不能当 TeX 命令补反斜杠
                    if name == "operatorname" {
                        var k = i
                        while k < chars.count, chars[k].isWhitespace { k += 1 }
                        if k < chars.count, chars[k] == "{" {
                            var m = k + 1
                            var inner = ""
                            while m < chars.count, chars[m] != "}" {
                                inner.append(chars[m])
                                m += 1
                            }
                            let trimmedName = inner.trimmingCharacters(in: .whitespacesAndNewlines)
                            if m < chars.count, chars[m] == "}", Builtins.isFunction(trimmedName) {
                                tokens.append(.identifier(trimmedName))
                                i = m + 1
                                continue
                            }
                        }
                        tokens.append(.unsupported("\\operatorname"))
                        continue
                    }
                    if let token = mapCommand(name) { tokens.append(token) }
                    continue
                }
                i += 2
                switch next {
                case ",", ";", ":", "!", " ":
                    continue
                case "{":
                    tokens.append(.lbrace)
                case "}":
                    tokens.append(.rbrace)
                case "%":
                    tokens.append(.percent)
                case "|":
                    tokens.append(.pipe)
                case "\\":
                    tokens.append(.unsupported("\\\\"))
                default:
                    tokens.append(.unsupported("\\" + String(next)))
                }
                continue
            }

            // Unicode 符号
            switch c {
            case "π":
                tokens.append(.identifier("pi"))
                i += 1
                continue
            case "×", "·":
                tokens.append(.star)
                i += 1
                continue
            case "÷":
                tokens.append(.slash)
                i += 1
                continue
            case "−":
                tokens.append(.minus)
                i += 1
                continue
            case "≤":
                tokens.append(.lessEqual)
                i += 1
                continue
            case "≥":
                tokens.append(.greaterEqual)
                i += 1
                continue
            case "≠":
                tokens.append(.notEqual)
                i += 1
                continue
            default:
                break
            }

            // 字母：ASCII 单字母（可带紧跟的数字，如 x1）；非 ASCII 字母（希腊等）单独成标识符
            if c.isLetter {
                if c.isASCII {
                    let start = i
                    i += 1
                    while i < chars.count && isDigit(chars[i]) { i += 1 }
                    tokens.append(.identifier(String(chars[start..<i])))
                } else {
                    tokens.append(.identifier(String(c)))
                    i += 1
                }
                continue
            }

            // 符号
            switch c {
            case "+": tokens.append(.plus); i += 1
            case "-": tokens.append(.minus); i += 1
            case "*": tokens.append(.star); i += 1
            case "/": tokens.append(.slash); i += 1
            case "^": tokens.append(.caret); i += 1
            case "_": tokens.append(.underscore); i += 1
            case "!": tokens.append(.bang); i += 1
            case "%": tokens.append(.percent); i += 1
            case "(": tokens.append(.lparen); i += 1
            case ")": tokens.append(.rparen); i += 1
            case "[": tokens.append(.lbracket); i += 1
            case "]": tokens.append(.rbracket); i += 1
            case "{": tokens.append(.lbrace); i += 1
            case "}": tokens.append(.rbrace); i += 1
            case ",": tokens.append(.comma); i += 1
            case ":": tokens.append(.colon); i += 1
            case "=": tokens.append(.equal); i += 1
            case "|": tokens.append(.pipe); i += 1
            case "<":
                if i + 1 < chars.count && chars[i + 1] == "=" {
                    tokens.append(.lessEqual); i += 2
                } else {
                    tokens.append(.less); i += 1
                }
            case ">":
                if i + 1 < chars.count && chars[i + 1] == "=" {
                    tokens.append(.greaterEqual); i += 2
                } else {
                    tokens.append(.greater); i += 1
                }
            case "'", "&", "$":
                tokens.append(.unsupported(String(c)))
                i += 1
            default:
                throw MathError.unexpectedCharacter(c, i + 1)
            }
        }
        return tokens
    }

    private static func mapCommand(_ name: String) -> LaTeXToken? {
        if spacingCommands.contains(name) { return nil }
        switch name {
        case "frac", "dfrac", "tfrac", "cfrac": return .command("frac")
        case "sqrt": return .command("sqrt")
        case "colon": return .colon
        case "left": return .command("left")
        case "right": return .command("right")
        case "cdot", "times": return .star
        case "div": return .slash
        case "le", "leq", "leqslant": return .lessEqual
        case "ge", "geq", "geqslant": return .greaterEqual
        case "ne", "neq": return .notEqual
        case "pi": return .identifier("pi")
        case "tau": return .identifier("tau")
        case "phi", "varphi": return .identifier("phi")
        default: break
        }
        if let greek = greekLetters[name] { return .identifier(greek) }
        if Builtins.isFunction(name) { return .identifier(name) }
        if unsupportedCommands.contains(name) { return .unsupported("\\" + name) }
        return .unknownCommand(name)
    }
}

/// LaTeX → `MathStatement` / `Expression` 的解析器。
///
/// 语句规则：
/// - `name = expr`（name 为单个标识符，可带下标）→ 变量赋值；
/// - `name(p1, p2, …) = expr`（括号可为普通 `()` 或 `\left( \right)`）→ 函数定义；
/// - 其它带关系符号（`=` `<` `>` `\le` `\ge` `\ne`）的式子 → `.relation`（方程/不等式，交给 AI）；
/// - 含中文等自然语言字符，或 `\lim` `\sum` `\int` `\infty` `'` 等本地不支持的记号 → `.prose`（交给 AI）；
/// - 其余按普通表达式解析。
public enum LaTeXParser {
    public static func parseStatement(_ input: String, knownFunctions: Set<String> = []) -> MathStatement {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }
        if trimmed.contains("\\placeholder") { return .empty }

        // 联立大括号（\begin{cases} … \end{cases}）：括号内多个式子同时成立，本地不求解，交给 AI
        if isCasesEnvironment(trimmed) {
            return .prose("联立式（大括号内多个式子同时成立），按 ⌘↩ 交给 AI")
        }

        // let 定义：必须在行首（后面接空白）
        if let rest = stripLeadingLet(trimmed) {
            return parseLet(rest: rest, knownFunctions: knownFunctions)
        }

        if containsProseCharacters(trimmed) { return .prose("自然语言，按 ⌘↩ 交给 AI") }
        if isDerivativeNotation(trimmed) { return .prose("求导，按 ⌘↩ 交给 AI") }

        let tokens: [LaTeXToken]
        do {
            tokens = try LaTeXLexer.tokenize(normalizeCompactCommands(stripPlaceholders(trimmed)))
        } catch let error as MathError {
            return .failure(error.description)
        } catch {
            return .failure(error.localizedDescription)
        }
        if tokens.isEmpty { return .empty }

        if let index = letKeywordIndex(in: tokens) {
            if index == 0 {
                return .failure("let 后面要留一个空格，例如 let x = 3")
            }
            return .failure("let 只能写在行首，不能出现在式子中间")
        }

        if let unsupported = tokens.compactMap({ token -> String? in
            if case .unsupported(let name) = token { return name }
            return nil
        }).first {
            return .prose("本地暂不支持 \(unsupported)，按 ⌘↩ 交给 AI")
        }
        if let unknown = tokens.compactMap({ token -> String? in
            if case .unknownCommand(let name) = token { return name }
            return nil
        }).first {
            return .failure("未知命令：\\\(unknown)")
        }

        let relations = topLevelRelationIndices(tokens)
        if relations.isEmpty {
            do {
                let expression = try parseWhole(tokens, knownFunctions: knownFunctions)
                return .expression(expression)
            } catch let error as MathError {
                return .failure(error.description)
            } catch {
                return .failure(error.localizedDescription)
            }
        }

        guard relations.count == 1, tokens[relations[0]] == .equal else {
            return .relation("方程或不等式，按 ⌘↩ 交给 AI")
        }

        let equalIndex = relations[0]
        let lhs = Array(tokens[..<equalIndex])
        let rhs = Array(tokens[(equalIndex + 1)...])
        if lhs.isEmpty || rhs.isEmpty { return .failure("等号两边都要有内容") }

        // 普通等号一律按方程处理：赋值 / 函数定义必须写 let
        return .relation("方程，按 ⌘↩ 交给 AI；要定义变量或函数，请用 let 开头")
    }

    // MARK: - let 语句

    private struct LetTarget {
        let name: String
        /// nil 表示变量定义；非 nil 表示函数定义（参数名列表）
        let parameters: [String]?
    }

    /// 整行是不是 MathCalc 的联立大括号：`\begin{cases} … \end{cases}`。
    static func isCasesEnvironment(_ text: String) -> Bool {
        let compact = text.components(separatedBy: .whitespacesAndNewlines).joined()
        return compact.hasPrefix("\\begin{cases}") && compact.contains("\\end{cases}")
    }

    /// `let` 必须是行首关键字，后面紧跟空白
    private static func stripLeadingLet(_ text: String) -> String? {
        guard text.hasPrefix("let") else { return nil }
        let after = text.dropFirst(3)
        guard after.isEmpty || after.first?.isWhitespace == true else { return nil }
        return after.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 在 token 序列里找 `l e t` 三个连续标识符（LaTeX 词法把每个 ASCII 字母切成独立标识符）
    private static func letKeywordIndex(in tokens: [LaTeXToken]) -> Int? {
        guard tokens.count >= 3 else { return nil }
        for index in 0...(tokens.count - 3) {
            if tokens[index] == .identifier("l"),
               tokens[index + 1] == .identifier("e"),
               tokens[index + 2] == .identifier("t") {
                return index
            }
        }
        return nil
    }

    private static func parseLet(rest rawRest: String, knownFunctions: Set<String>) -> MathStatement {
        let rest = rawRest.trimmingCharacters(in: .whitespacesAndNewlines)
        if rest.isEmpty { return .empty }
        let chars = Array(rest)

        let equalIndex = firstTopLevelIndex(of: "=", in: chars)
        let colonIndex = firstTopLevelIndex(of: ":", in: chars)
        let meetIndex = firstMeetSplit(in: chars)

        // 冒号 / meet 的位置；若等号更靠前，则按 `let A = B` 处理
        var constraintIndex: Int?
        var constraintIsColon = false
        if let colonIndex, let meetIndex {
            if colonIndex <= meetIndex { constraintIndex = colonIndex; constraintIsColon = true }
            else { constraintIndex = meetIndex; constraintIsColon = false }
        } else if let colonIndex {
            constraintIndex = colonIndex; constraintIsColon = true
        } else if let meetIndex {
            constraintIndex = meetIndex; constraintIsColon = false
        }

        if let index = constraintIndex, (equalIndex == nil || index < equalIndex!) {
            let lhsRaw = String(chars[0..<index])
            let constraintStart = index + (constraintIsColon ? 1 : 4)
            let constraint = constraintStart <= chars.count
                ? String(chars[constraintStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            let parsed = parseLetTarget(lhsRaw)
            if let message = parsed.message { return .failure(message) }
            guard let target = parsed.target else { return .failure("let 左边不合法") }
            if constraint.isEmpty {
                return .failure(constraintIsColon
                    ? "冒号后面缺少条件式，例如 let x: x^2 = 4"
                    : "meet 后面缺少条件式，例如 let f(x) meet f(2x) = 1")
            }
            if let tokens = try? LaTeXLexer.tokenize(normalizeCompactCommands(stripPlaceholders(constraint))),
               letKeywordIndex(in: tokens) != nil {
                return .failure("let 只能写在行首，不能出现在式子中间")
            }
            return .letConstraint(name: target.name, parameters: target.parameters, constraint: constraint)
        }

        if let index = equalIndex {
            let lhsRaw = String(chars[0..<index])
            let rhsRaw = String(chars[(index + 1)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let parsed = parseLetTarget(lhsRaw)
            if let message = parsed.message { return .failure(message) }
            guard let target = parsed.target else { return .failure("let 左边不合法") }
            if rhsRaw.isEmpty { return .failure("let 等号右边缺少内容，例如 let x = 3") }
            return parseLetRHS(rhsRaw, target: target, knownFunctions: knownFunctions)
        }

        return .failure("let 写法：let A = B，或 let A: A* = B / let A meet A* = B")
    }

    /// `let` 左边只允许变量名（x、y、z、x_1）或函数定义（f(x)、f(t)、g(x)、f(x, y)）。
    private static func parseLetTarget(_ raw: String) -> (target: LetTarget?, message: String?) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return (nil, "let 左边缺少名称") }
        let tokens: [LaTeXToken]
        do {
            tokens = try LaTeXLexer.tokenize(normalizeCompactCommands(stripPlaceholders(text)))
        } catch let error as MathError {
            return (nil, error.description)
        } catch {
            return (nil, error.localizedDescription)
        }
        if tokens.isEmpty { return (nil, "let 左边缺少名称") }
        if letKeywordIndex(in: tokens) != nil {
            return (nil, "let 只能写在行首，不能出现在式子中间")
        }

        if let header = parseFunctionHeader(tokens) {
            if Builtins.isFunction(header.name) || Builtins.constants[header.name] != nil {
                return (nil, "\(header.name) 是内置名字，不能重新定义")
            }
            if header.params.isEmpty { return (nil, "函数至少要有一个参数，例如 let f(x) = …") }
            if Set(header.params).count != header.params.count { return (nil, "函数参数名重复了") }
            return (LetTarget(name: header.name, parameters: header.params), nil)
        }

        if let name = assignmentTargetName(tokens) {
            if Builtins.isFunction(name) || Builtins.constants[name] != nil {
                return (nil, "\(name) 是内置名字，不能重新定义")
            }
            return (LetTarget(name: name, parameters: nil), nil)
        }

        return (nil, "let 左边只能是变量名（x、y、z、x_1）或函数定义（f(x)、f(t)、g(x)）；2x、f(2x)、f'(x)、3f(x)、f(f(x)) 都不合法")
    }

    private static func parseLetRHS(_ raw: String, target: LetTarget, knownFunctions: Set<String>) -> MathStatement {
        func binding(_ rhs: LetRHS) -> MathStatement {
            .letBinding(name: target.name, parameters: target.parameters, rhs: rhs)
        }

        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .failure("let 等号右边缺少内容，例如 let x = 3") }
        if containsProseCharacters(text) {
            return binding(.needsAI("let 右边是自然语言，按 ⌘↩ 交给 AI 计算"))
        }
        if isDerivativeNotation(text) {
            return binding(.needsAI("let 右边是求导，按 ⌘↩ 交给 AI 计算"))
        }

        let tokens: [LaTeXToken]
        do {
            tokens = try LaTeXLexer.tokenize(normalizeCompactCommands(stripPlaceholders(text)))
        } catch let error as MathError {
            return .failure(error.description)
        } catch {
            return .failure(error.localizedDescription)
        }
        if tokens.isEmpty { return .failure("let 等号右边缺少内容，例如 let x = 3") }
        if letKeywordIndex(in: tokens) != nil {
            return .failure("let 只能写在行首，不能出现在式子中间")
        }
        if let unsupported = tokens.compactMap({ token -> String? in
            if case .unsupported(let name) = token { return name }
            return nil
        }).first {
            return binding(.needsAI("let 右边含 \(unsupported)，按 ⌘↩ 交给 AI 计算"))
        }
        if let unknown = tokens.compactMap({ token -> String? in
            if case .unknownCommand(let name) = token { return name }
            return nil
        }).first {
            return .failure("未知命令：\\\(unknown)")
        }
        if !topLevelRelationIndices(tokens).isEmpty {
            return .failure("let 右边必须是计算式，不能含等号或不等号；用含 A 的条件定义请写 let A: A* = B 或 let A meet A* = B")
        }
        do {
            let expression = try parseWhole(tokens, knownFunctions: knownFunctions)
            return binding(.expression(expression))
        } catch let error as MathError {
            return .failure(error.description)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    /// 第一个顶层（不在花括号 / 括号里、也不在反斜杠命令里）的目标字符位置
    private static func firstTopLevelIndex(of target: Character, in chars: [Character]) -> Int? {
        var depth = 0
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\" {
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
            if depth <= 0 && c == target { return i }
            i += 1
        }
        return nil
    }

    /// 找顶层关键字 `meet`（不在 LaTeX 命令 / 括号内），且它前面是一个合法的 let 目标、后面是非空条件式。
    /// MathLive 输入时可能丢掉空格（`f(x)meetf(2x)=1`），所以不要求 `meet` 两侧有空白。
    private static func firstMeetSplit(in chars: [Character]) -> Int? {
        var depth = 0
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\" {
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
            if depth == 0, i + 3 < chars.count,
               chars[i] == "m", chars[i + 1] == "e", chars[i + 2] == "e", chars[i + 3] == "t" {
                let lhsRaw = String(chars[0..<i])
                let after = String(chars[(i + 4)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                let afterLooksLikeConstraint = after.isEmpty || {
                    guard let first = after.first else { return true }
                    return first != "=" && first != ":" && first != "<" && first != ">"
                }()
                if !lhsRaw.trimmingCharacters(in: .whitespaces).isEmpty,
                   afterLooksLikeConstraint,
                   parseLetTarget(lhsRaw).target != nil {
                    return i
                }
            }
            i += 1
        }
        return nil
    }

    /// 只解析纯表达式（AI 返回的答案、let 右边等）；包含关系符号或本地不支持的记号时返回 nil。
    public static func parseExpression(_ input: String, knownFunctions: Set<String> = []) -> Expression? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !containsProseCharacters(trimmed), !isDerivativeNotation(trimmed) else { return nil }
        guard let tokens = try? LaTeXLexer.tokenize(normalizeCompactCommands(stripPlaceholders(trimmed))) else { return nil }
        guard !tokens.isEmpty else { return nil }
        if letKeywordIndex(in: tokens) != nil { return nil }
        for token in tokens {
            switch token {
            case .unsupported, .unknownCommand, .equal, .less, .greater, .lessEqual, .greaterEqual, .notEqual, .colon:
                return nil
            default:
                break
            }
        }
        return try? parseWhole(tokens, knownFunctions: knownFunctions)
    }

    /// 从 AI 返回的答案中取出可用于赋值 / 函数定义的右边表达式文本。
    /// 支持 `x = 2`、`f(x) = 2x`、`x \approx 1.23` 或裸表达式；多个等号、左边名字对不上目标时返回 nil。
    public static func definitionRHS(from answer: String, name: String, parameters: [String]?) -> String? {
        var text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        let pairs = [("\\[", "\\]"), ("\\(", "\\)"), ("$$", "$$"), ("$", "$")]
        for (open, close) in pairs {
            if text.hasPrefix(open), text.hasSuffix(close), text.count > open.count + close.count {
                text = String(text.dropFirst(open.count).dropLast(close.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        while text.hasSuffix("。") || text.hasSuffix(".") {
            text = String(text.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let chars = Array(text)
        let equals = topLevelEqualPositions(in: chars)
        if equals.count > 1 { return nil }
        if let eq = equals.first {
            let lhs = String(chars[0..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = String(chars[(eq + 1)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if rhs.isEmpty { return nil }
            return lhsMatches(lhs, name: name, parameters: parameters) ? rhs : nil
        }
        // `x \approx 1.23`：去掉目标名与 \approx，取后面的数值
        if parameters == nil, text.hasPrefix(name) {
            let after = String(text.dropFirst(name.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if after.hasPrefix("\\approx") {
                let rhs = String(after.dropFirst("\\approx".count)).trimmingCharacters(in: .whitespacesAndNewlines)
                return rhs.isEmpty ? nil : rhs
            }
        }
        return text
    }

    private static func topLevelEqualPositions(in chars: [Character]) -> [Int] {
        var depth = 0
        var i = 0
        var positions: [Int] = []
        while i < chars.count {
            let c = chars[i]
            if c == "\\" {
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
            if depth <= 0 && c == "=" { positions.append(i) }
            i += 1
        }
        return positions
    }

    private static func lhsMatches(_ raw: String, name: String, parameters: [String]?) -> Bool {
        guard let tokens = try? LaTeXLexer.tokenize(normalizeCompactCommands(stripPlaceholders(raw))) else { return false }
        if let parameters {
            guard let header = parseFunctionHeader(tokens) else { return false }
            return header.name == name && header.params == parameters
        }
        return assignmentTargetName(tokens) == name
    }

    // MARK: - 导数记法

    /// 导数记法：`\frac{\mathrm{d}}{\mathrm{d}x}(...)` 等（包括二阶导、偏导）。本地不做符号求导，交给 AI。
    private static func isDerivativeNotation(_ input: String) -> Bool {
        if input.contains("\\frac{\\mathrm{d}}") || input.contains("\\frac{\\partial") {
            return true
        }
        // MathLive / 手输常见的 d/dx 分式记法（含二阶导）
        if input.contains("\\frac{d}{d") || input.contains("\\frac{d^{") || input.contains("\\frac{\\mathrm{d}^{") {
            return true
        }
        return false
    }

    // MARK: - 紧凑记号归一（MathLive 的 \frac12 写法）

    /// MathLive 在编辑未完成的分式等模板时会在值里留下 `\placeholder{}`；它不是数学内容，直接丢掉，
    /// 否则输入过程中会闪「未知命令：\placeholder」。
    private static func stripPlaceholders(_ input: String) -> String {
        guard input.contains("\\placeholder") else { return input }
        let chars = Array(input)
        var out = ""
        var i = 0
        while i < chars.count {
            if chars[i] == "\\" {
                var j = i + 1
                if j < chars.count, chars[j].isASCII, chars[j].isLetter {
                    while j < chars.count, chars[j].isASCII, chars[j].isLetter { j += 1 }
                    if String(chars[(i + 1)..<j]) == "placeholder" {
                        var k = j
                        while k < chars.count, chars[k].isWhitespace { k += 1 }
                        if k < chars.count, chars[k] == "{",
                           let (_, next) = readTeXArgument(chars, at: k) {
                            i = next
                        } else {
                            i = j
                        }
                        continue
                    }
                }
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }

    private static let fractionCommands: Set<String> = ["frac", "dfrac", "tfrac", "cfrac"]

    /// TeX 允许 `\frac` 的参数不写花括号：`\frac12`、`\frac 1 2`、`\frac\pi2` 都合法。
    /// MathLive 在界面里用 `/` 键做分式后，输出的正是紧凑写法（`\frac12+\frac14`）——
    /// 这里在词法分析前把 `\frac` 的两个参数补成 `{...}`，避免 `12` 被当成一个数、或被报「缺少左花括号」。
    private static func normalizeCompactCommands(_ input: String) -> String {
        let chars = Array(input)
        var out = ""
        out.reserveCapacity(chars.count + 8)
        var i = 0

        while i < chars.count {
            if chars[i] == "\\" {
                var j = i + 1
                if j < chars.count, chars[j].isASCII, chars[j].isLetter {
                    while j < chars.count, chars[j].isASCII, chars[j].isLetter { j += 1 }
                    let name = String(chars[(i + 1)..<j])
                    if fractionCommands.contains(name) {
                        out += "\\" + name
                        i = j
                        for _ in 0..<2 {
                            while i < chars.count, chars[i].isWhitespace { i += 1 }
                            guard i < chars.count,
                                  let (argument, next) = readTeXArgument(chars, at: i) else { break }
                            out += "{" + normalizeCompactCommands(argument) + "}"
                            i = next
                        }
                        continue
                    }
                    out += "\\" + name
                    i = j
                    continue
                }
                // 非字母命令（`\,` `\{` `\%` …）：原样复制两字符
                out.append(chars[i])
                if i + 1 < chars.count {
                    out.append(chars[i + 1])
                    i += 2
                } else {
                    i += 1
                }
                continue
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }

    /// 读取一个 TeX 参数：`{...}`（平衡括号，保留内部原样）、单个控制序列（`\pi`，含嵌套 `\frac` 的整体）、
    /// 或单个字符（数字 / 字母 / 括号等）。返回参数内容（不带外层花括号）和下一个位置。
    private static func readTeXArgument(_ chars: [Character], at start: Int) -> (String, Int)? {
        guard start < chars.count else { return nil }
        let c = chars[start]

        if c == "{" {
            var depth = 0
            var i = start
            var content = ""
            while i < chars.count {
                let ch = chars[i]
                if ch == "\\" {
                    guard i + 1 < chars.count else { return nil }
                    content.append(ch)
                    content.append(chars[i + 1])
                    i += 2
                    continue
                }
                if ch == "{" {
                    depth += 1
                    if depth > 1 { content.append(ch) }
                    i += 1
                    continue
                }
                if ch == "}" {
                    depth -= 1
                    if depth == 0 { return (content, i + 1) }
                    content.append(ch)
                    i += 1
                    continue
                }
                content.append(ch)
                i += 1
            }
            return nil
        }

        if c == "\\" {
            var j = start + 1
            guard j < chars.count else { return nil }
            if chars[j].isASCII, chars[j].isLetter {
                while j < chars.count, chars[j].isASCII, chars[j].isLetter { j += 1 }
                let name = String(chars[(start + 1)..<j])
                if fractionCommands.contains(name) {
                    // 嵌套分式作为参数：连同它的两个参数一起吞下，如 `\frac\frac121`
                    var text = "\\" + name
                    var k = j
                    for _ in 0..<2 {
                        while k < chars.count, chars[k].isWhitespace { k += 1 }
                        guard k < chars.count,
                              let (sub, next) = readTeXArgument(chars, at: k) else { break }
                        text += "{" + sub + "}"
                        k = next
                    }
                    return (text, k)
                }
                return ("\\" + name, j)
            }
            return (String(chars[start...j]), j + 1)
        }

        return (String(c), start + 1)
    }

    /// 识别 `name(params)` 形状的左端；括号可以是 `()` 或 `\left( \right)`（方括号同理）。
    private static func parseFunctionHeader(_ tokens: [LaTeXToken]) -> (name: String, params: [String])? {
        guard case .identifier(let name)? = tokens.first else { return nil }
        let rest = Array(tokens.dropFirst())
        let inner: [LaTeXToken]

        if rest.count >= 2, rest.first == .lparen, rest.last == .rparen, isSingleWrappedParen(rest) {
            inner = Array(rest[1..<(rest.count - 1)])
        } else if rest.count >= 4, rest.first == .command("left"), rest[rest.count - 2] == .command("right") {
            let opener = rest[1]
            let closer = rest[rest.count - 1]
            guard (opener == .lparen && closer == .rparen) || (opener == .lbracket && closer == .rbracket),
                  isSingleWrappedLeftRight(rest) else { return nil }
            inner = Array(rest[2..<(rest.count - 2)])
        } else {
            return nil
        }

        if inner.isEmpty { return (name, []) }
        let parts = splitTopLevel(inner, separator: .comma)
        var params: [String] = []
        for part in parts {
            guard let param = assignmentTargetName(part) else { return nil }
            params.append(param)
        }
        return (name, params)
    }

    private static func isSingleWrappedParen(_ tokens: [LaTeXToken]) -> Bool {
        var depth = 0
        for (index, token) in tokens.enumerated() {
            if token == .lparen { depth += 1 }
            else if token == .rparen { depth -= 1 }
            if depth < 0 { return false }
            if depth == 0 && index != tokens.count - 1 { return false }
        }
        return depth == 0
    }

    private static func isSingleWrappedLeftRight(_ tokens: [LaTeXToken]) -> Bool {
        guard tokens.count >= 2 else { return false }
        var depth = 0
        // 最后一个 token 是右定界符（如 `)`），不参与配对计数
        for (index, token) in tokens.dropLast().enumerated() {
            if token == .command("left") { depth += 1 }
            else if token == .command("right") { depth -= 1 }
            if depth < 0 { return false }
            if depth == 0 && index != tokens.count - 2 { return false }
        }
        return depth == 0
    }

    private static func splitTopLevel(_ tokens: [LaTeXToken], separator: LaTeXToken) -> [[LaTeXToken]] {
        var pieces: [[LaTeXToken]] = []
        var current: [LaTeXToken] = []
        var depth = 0
        for token in tokens {
            switch token {
            case .lbrace, .lparen, .lbracket, .command("left"):
                depth += 1
                current.append(token)
            case .rbrace, .rparen, .rbracket, .command("right"):
                depth -= 1
                current.append(token)
            case separator where depth == 0:
                pieces.append(current)
                current = []
            default:
                current.append(token)
            }
        }
        pieces.append(current)
        return pieces
    }

    /// 赋值目标：`a` 或 `x_1` / `x_{12}` 这类带下标的单个名字。
    private static func assignmentTargetName(_ tokens: [LaTeXToken]) -> String? {
        guard let first = tokens.first, case .identifier(let name) = first else { return nil }
        if tokens.count == 1 { return name }
        guard tokens.count >= 3, tokens[1] == .underscore else { return nil }
        guard let sub = subscriptLiteral(Array(tokens[2...])) else { return nil }
        return name + "_" + sub
    }

    private static func subscriptLiteral(_ tokens: [LaTeXToken]) -> String? {
        guard !tokens.isEmpty else { return nil }
        if tokens.count == 1 {
            switch tokens[0] {
            case .number(let value): return MathFormat.string(value)
            case .identifier(let name): return name
            default: return nil
            }
        }
        if tokens.first == .lbrace, tokens.last == .rbrace, tokens.count >= 3 {
            var text = ""
            for token in tokens.dropFirst().dropLast() {
                switch token {
                case .number(let value): text += MathFormat.string(value)
                case .identifier(let name): text += name
                case .minus: text += "-"
                default: return nil
                }
            }
            return text.isEmpty ? nil : text
        }
        return nil
    }

    private static func parseWhole(_ tokens: [LaTeXToken], knownFunctions: Set<String>) throws -> Expression {
        var parser = LaTeXParserImpl(tokens: tokens, knownFunctions: knownFunctions)
        let expression = try parser.parseExpression()
        if let leftover = parser.peek() {
            throw MathError.syntaxError("「\(leftover.display)」前面缺少运算符")
        }
        return expression
    }

    private static func topLevelRelationIndices(_ tokens: [LaTeXToken]) -> [Int] {
        var depth = 0
        var indices: [Int] = []
        for (index, token) in tokens.enumerated() {
            switch token {
            case .lbrace, .lparen, .lbracket:
                depth += 1
            case .rbrace, .rparen, .rbracket:
                depth -= 1
            default:
                if depth <= 0 && token.isRelation { indices.append(index) }
            }
        }
        return indices
    }

    private static func containsProseCharacters(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x3000...0x303F, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0xFF00...0xFFEF:
                return true
            default:
                continue
            }
        }
        return false
    }
}

// MARK: - 表达式解析实现

private struct LaTeXParserImpl {
    let tokens: [LaTeXToken]
    let knownFunctions: Set<String>
    var index = 0
    var stopAtPipe = false

    init(tokens: [LaTeXToken], knownFunctions: Set<String>) {
        self.tokens = tokens
        self.knownFunctions = knownFunctions
    }

    func peek() -> LaTeXToken? {
        index < tokens.count ? tokens[index] : nil
    }

    func isCallable(_ name: String) -> Bool {
        Builtins.isFunction(name) || knownFunctions.contains(name)
    }

    func isImplicitStart(_ token: LaTeXToken) -> Bool {
        switch token {
        case .number, .identifier, .lparen, .lbracket, .pipe:
            return true
        case .command(let name):
            return name == "frac" || name == "sqrt" || name == "left"
        default:
            return false
        }
    }

    mutating func parseExpression() throws -> Expression {
        var left = try parseTerm()
        while let token = peek() {
            if token == .plus {
                index += 1
                left = .binary(.add, left, try parseTerm())
            } else if token == .minus {
                index += 1
                left = .binary(.subtract, left, try parseTerm())
            } else {
                break
            }
        }
        return left
    }

    mutating func parseTerm() throws -> Expression {
        var left = try parseUnary()
        while let token = peek() {
            if token == .star {
                index += 1
                left = .binary(.multiply, left, try parseUnary())
            } else if token == .slash {
                index += 1
                left = .binary(.divide, left, try parseUnary())
            } else if isImplicitStart(token) && !(stopAtPipe && token == .pipe) {
                left = .binary(.multiply, left, try parseUnary())
            } else {
                return left
            }
        }
        return left
    }

    mutating func parseUnary() throws -> Expression {
        guard let token = peek() else { throw MathError.syntaxError("式子不完整：末尾缺少内容") }
        if token == .minus {
            index += 1
            return .unary(.negate, try parseUnary())
        }
        if token == .plus {
            index += 1
            return .unary(.positive, try parseUnary())
        }
        return try parsePower()
    }

    mutating func parsePower() throws -> Expression {
        let base = try parsePostfix()
        if peek() == .caret {
            index += 1
            let exponent: Expression
            if peek() == .lbrace {
                exponent = try parseGroup()
            } else {
                exponent = try parseUnary()
            }
            return .binary(.power, base, exponent)
        }
        return base
    }

    mutating func parsePostfix() throws -> Expression {
        var expression = try parsePrimary()
        while let token = peek() {
            if token == .bang {
                index += 1
                expression = .factorial(expression)
            } else if token == .percent {
                index += 1
                expression = .percent(expression)
            } else {
                break
            }
        }
        return expression
    }

    mutating func parsePrimary() throws -> Expression {
        guard let token = peek() else { throw MathError.syntaxError("式子不完整：末尾缺少内容") }

        switch token {
        case .number(let value):
            index += 1
            return .number(value)

        case .lbrace:
            return try parseGroup()

        case .lparen:
            index += 1
            if peek() == .rparen { throw MathError.syntaxError("空括号 () 里缺少内容") }
            let inner = try parseExpression()
            guard peek() == .rparen else { throw MathError.syntaxError("括号没有闭合") }
            index += 1
            return inner

        case .lbracket:
            index += 1
            let inner = try parseExpression()
            guard peek() == .rbracket else { throw MathError.syntaxError("方括号没有闭合") }
            index += 1
            return inner

        case .pipe:
            index += 1
            let previous = stopAtPipe
            stopAtPipe = true
            let inner = try parseExpression()
            stopAtPipe = previous
            guard peek() == .pipe else { throw MathError.syntaxError("绝对值符号 | 没有配对") }
            index += 1
            return .call("abs", [inner])

        case .command(let name):
            switch name {
            case "frac":
                return try parseFraction()
            case "sqrt":
                return try parseSquareRoot()
            case "left":
                return try parseLeftRight()
            default:
                throw MathError.syntaxError("这里不应出现 \\\(name)")
            }

        case .identifier(let name):
            if isCallable(name) {
                return try parseFunctionCall(name: name)
            }
            index += 1
            var variableName = name
            if peek() == .underscore {
                index += 1
                let sub = try parseSubscriptText()
                variableName += "_" + sub
            }
            if let constant = Builtins.constants[variableName] {
                return .constant(name: variableName, value: constant)
            }
            return .variable(variableName)

        default:
            throw MathError.syntaxError("这里出现了意外的「\(token.display)」")
        }
    }

    // MARK: - 结构解析

    mutating func parseGroup() throws -> Expression {
        guard peek() == .lbrace else { throw MathError.syntaxError("缺少左花括号 {") }
        index += 1
        if peek() == .rbrace { throw MathError.syntaxError("花括号里缺少内容") }
        let inner = try parseExpression()
        guard peek() == .rbrace else { throw MathError.syntaxError("花括号没有闭合") }
        index += 1
        return inner
    }

    mutating func parseFraction() throws -> Expression {
        index += 1
        let numerator = try parseGroup()
        let denominator = try parseGroup()
        return .binary(.divide, numerator, denominator)
    }

    mutating func parseSquareRoot() throws -> Expression {
        index += 1
        var indexExpression: Expression?
        if peek() == .lbracket {
            index += 1
            indexExpression = try parseExpression()
            guard peek() == .rbracket else { throw MathError.syntaxError("\\sqrt[...] 的方括号没有闭合") }
            index += 1
        }
        let radicand: Expression
        if peek() == .lbrace {
            radicand = try parseGroup()
        } else if let next = peek(), isImplicitStart(next) {
            radicand = try parsePrimary()
        } else {
            throw MathError.syntaxError("\\sqrt 后面缺少被开方数")
        }
        if let indexExpression {
            return .call("root", [radicand, indexExpression])
        }
        return .call("sqrt", [radicand])
    }

    mutating func consumeDelimiter() throws -> String {
        guard let token = peek() else { throw MathError.syntaxError("\\left / \\right 后面缺少定界符") }
        switch token {
        case .lparen: index += 1; return "("
        case .rparen: index += 1; return ")"
        case .lbracket: index += 1; return "["
        case .rbracket: index += 1; return "]"
        case .lbrace: index += 1; return "{"
        case .rbrace: index += 1; return "}"
        case .pipe: index += 1; return "|"
        default:
            throw MathError.syntaxError("\\left / \\right 后面的定界符不支持「\(token.display)」")
        }
    }

    mutating func parseLeftRight() throws -> Expression {
        index += 1 // \left
        let opener = try consumeDelimiter()
        let inner = try parseExpression()
        guard peek() == .command("right") else {
            throw MathError.syntaxError("\\left\(opener) 没有配对的 \\right")
        }
        index += 1
        let closer = try consumeDelimiter()
        if opener == "|" && closer == "|" {
            return .call("abs", [inner])
        }
        return inner
    }

    mutating func parseSubscriptText() throws -> String {
        if peek() == .lbrace {
            index += 1
            var text = ""
            while let token = peek(), token != .rbrace {
                switch token {
                case .number(let value):
                    text += MathFormat.string(value)
                    index += 1
                case .identifier(let name):
                    text += name
                    index += 1
                case .minus:
                    text += "-"
                    index += 1
                default:
                    throw MathError.syntaxError("下标里只能放字母和数字")
                }
            }
            guard peek() == .rbrace else { throw MathError.syntaxError("花括号没有闭合") }
            index += 1
            guard !text.isEmpty else { throw MathError.syntaxError("下标不能为空") }
            return text
        }
        guard let token = peek() else { throw MathError.syntaxError("下标后面缺少内容") }
        switch token {
        case .number(let value):
            index += 1
            return MathFormat.string(value)
        case .identifier(let name):
            index += 1
            return name
        default:
            throw MathError.syntaxError("下标里只能放字母和数字")
        }
    }

    mutating func parseFunctionCall(name: String) throws -> Expression {
        index += 1 // 函数名
        var baseExpression: Expression?
        if peek() == .underscore {
            guard name == "log" else {
                throw MathError.syntaxError("函数 \(name) 不支持下标写法")
            }
            index += 1
            baseExpression = try parseScriptAtom()
        }

        var postPower: Expression?
        if peek() == .caret {
            index += 1
            if peek() == .lbrace {
                postPower = try parseGroup()
            } else {
                postPower = try parsePrimary()
            }
        }

        var args: [Expression]
        if peek() == .lparen || peek() == .command("left") {
            args = try parseArguments(functionName: name)
        } else {
            // 无括号写法：\sin x、\sin x^2、\ln e
            guard let next = peek(), isImplicitStart(next), next != .pipe else {
                throw MathError.functionNeedsParentheses(name)
            }
            args = [try parsePower()]
        }

        if let baseExpression {
            guard args.count == 1 else {
                throw MathError.syntaxError("对数带底数时只接受一个真数，例如 \\log_{2}(8)")
            }
            // 与 log(底数, 真数) 的参数顺序一致：底数在前，真数在后
            args = [baseExpression, args[0]]
        }

        let call = Expression.call(name, args)
        if let postPower {
            return .binary(.power, call, postPower)
        }
        return call
    }

    mutating func parseScriptAtom() throws -> Expression {
        guard let token = peek() else { throw MathError.syntaxError("下标后面缺少内容") }
        switch token {
        case .lbrace:
            return try parseGroup()
        case .number, .identifier, .lparen, .command("left"):
            return try parsePrimary()
        default:
            throw MathError.syntaxError("下标后面缺少可用作底数的内容")
        }
    }

    mutating func parseArguments(functionName: String) throws -> [Expression] {
        if peek() == .lparen {
            index += 1
            if peek() == .rparen {
                index += 1
                return []
            }
            var args: [Expression] = []
            while true {
                args.append(try parseExpression())
                if peek() == .comma {
                    index += 1
                    continue
                }
                break
            }
            guard peek() == .rparen else {
                throw MathError.syntaxError("函数 \(functionName) 的括号没有闭合")
            }
            index += 1
            return args
        }

        // \left ... \right
        index += 1 // \left
        let opener = try consumeDelimiter()
        if opener == "|" {
            let inner = try parseExpression()
            guard peek() == .command("right") else {
                throw MathError.syntaxError("\\left| 没有配对的 \\right|")
            }
            index += 1
            _ = try consumeDelimiter()
            return [.call("abs", [inner])]
        }

        var args: [Expression] = []
        if peek() != .command("right") {
            while true {
                args.append(try parseExpression())
                if peek() == .comma {
                    index += 1
                    continue
                }
                break
            }
        }
        guard peek() == .command("right") else {
            throw MathError.syntaxError("函数 \(functionName) 的括号没有闭合")
        }
        index += 1
        _ = try consumeDelimiter()
        return args
    }
}
