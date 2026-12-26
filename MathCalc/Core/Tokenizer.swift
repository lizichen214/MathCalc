import Foundation

/// 词法单元类型。`number` 携带已解析好的数值，其余只做语法区分。
public enum TokenKind: Equatable {
    case number(Double)
    case identifier(String)
    case plus
    case minus
    case star
    case slash
    case caret
    case bang
    case percent
    case lparen
    case rparen
    case comma
    // 关系符号：本地不做求解，识别出来是为了把「方程 / 不等式」引导给 AI
    case equal
    case less
    case greater
    case lessEqual
    case greaterEqual
    case notEqual

    public var isRelation: Bool {
        switch self {
        case .equal, .less, .greater, .lessEqual, .greaterEqual, .notEqual:
            return true
        default:
            return false
        }
    }
}

public struct Token: Equatable {
    public let kind: TokenKind
    /// 用户在原文里写的文本（用于错误消息，保持原样，比如 "×" 而不是归一化后的 "*"）。
    public let text: String
    /// 1-based 字符位置（按 Character 计）。
    public let position: Int

    public init(kind: TokenKind, text: String, position: Int) {
        self.kind = kind
        self.text = text
        self.position = position
    }
}

/// 把输入字符串切成 Token 序列。
///
/// 设计取舍（v0）：
/// - 接受 Unicode 数学符号：π、×、÷、−、≤、≥、≠、全角括号与逗号、上标（x²、2¹⁰）。
/// - `2x`、`3(x+1)`、`2sin(x)` 的隐式乘法不在词法层处理，留给语法层（Parser）。
/// - `e` / `E` 只有后面紧跟数字（可带正负号）时才当作科学计数法指数，因此 `2e` = 2×e。
/// - 数字只认 ASCII 0-9。Swift 的 `Character.isNumber` 对 `²` 等上标也返回 true，不能直接用。
public enum Tokenizer {
    private static let superscriptMap: [Character: Character] = [
        "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4",
        "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9",
        "⁻": "-", "⁺": "+"
    ]

    private static func isDigit(_ c: Character) -> Bool {
        c.isASCII && c.isNumber
    }

    public static func tokenize(_ input: String) throws -> [Token] {
        let chars = Array(input)
        var tokens: [Token] = []
        var i = 0

        while i < chars.count {
            let c = chars[i]
            let pos = i + 1

            if c.isWhitespace {
                i += 1
                continue
            }

            // 数字：整数、小数、.5、科学计数法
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
                tokens.append(Token(kind: .number(value), text: text, position: start + 1))
                continue
            }

            // π 单独成一个标识符，这样 "πr" 能切成 pi · r
            if c == "π" {
                tokens.append(Token(kind: .identifier("pi"), text: "π", position: pos))
                i += 1
                continue
            }

            // 标识符：先取出整段连续词（字母/数字/下划线），再按规则拆成 1~n 个名字
            if c.isLetter || c == "_" {
                let start = i
                while i < chars.count && (chars[i].isLetter || chars[i] == "_" || isDigit(chars[i])) {
                    i += 1
                }
                let word = String(chars[start..<i])
                for piece in splitIdentifier(word) {
                    let position = start + piece.offset + 1
                    tokens.append(Token(kind: .identifier(piece.raw), text: piece.raw, position: position))
                }
                continue
            }

            // 上标：x² → x ^ 2，x⁻¹ → x ^ -1
            if superscriptMap[c] != nil {
                let start = i
                var digits = ""
                while i < chars.count, let mapped = superscriptMap[chars[i]] {
                    digits.append(mapped)
                    i += 1
                }
                guard let n = Int(digits) else { throw MathError.unexpectedCharacter(c, start + 1) }
                tokens.append(Token(kind: .caret, text: "^", position: start + 1))
                tokens.append(Token(kind: .number(Double(n)), text: digits, position: start + 1))
                continue
            }

            switch c {
            case "+":
                tokens.append(Token(kind: .plus, text: "+", position: pos))
                i += 1
            case "-", "−", "–":
                tokens.append(Token(kind: .minus, text: String(c), position: pos))
                i += 1
            case "*", "×", "·", "∗":
                if c == "*" && i + 1 < chars.count && chars[i + 1] == "*" {
                    tokens.append(Token(kind: .caret, text: "**", position: pos))
                    i += 2
                } else {
                    tokens.append(Token(kind: .star, text: String(c), position: pos))
                    i += 1
                }
            case "/", "÷":
                tokens.append(Token(kind: .slash, text: String(c), position: pos))
                i += 1
            case "^":
                tokens.append(Token(kind: .caret, text: "^", position: pos))
                i += 1
            case "!":
                tokens.append(Token(kind: .bang, text: "!", position: pos))
                i += 1
            case "%":
                tokens.append(Token(kind: .percent, text: "%", position: pos))
                i += 1
            case "(", "（", "[", "【", "{":
                tokens.append(Token(kind: .lparen, text: String(c), position: pos))
                i += 1
            case ")", "）", "]", "】", "}":
                tokens.append(Token(kind: .rparen, text: String(c), position: pos))
                i += 1
            case ",", "，":
                tokens.append(Token(kind: .comma, text: String(c), position: pos))
                i += 1
            case "=":
                tokens.append(Token(kind: .equal, text: "=", position: pos))
                i += 1
            case "<":
                if i + 1 < chars.count && chars[i + 1] == "=" {
                    tokens.append(Token(kind: .lessEqual, text: "<=", position: pos))
                    i += 2
                } else {
                    tokens.append(Token(kind: .less, text: "<", position: pos))
                    i += 1
                }
            case ">":
                if i + 1 < chars.count && chars[i + 1] == "=" {
                    tokens.append(Token(kind: .greaterEqual, text: ">=", position: pos))
                    i += 2
                } else {
                    tokens.append(Token(kind: .greater, text: ">", position: pos))
                    i += 1
                }
            case "≤":
                tokens.append(Token(kind: .lessEqual, text: "≤", position: pos))
                i += 1
            case "≥":
                tokens.append(Token(kind: .greaterEqual, text: "≥", position: pos))
                i += 1
            case "≠":
                tokens.append(Token(kind: .notEqual, text: "≠", position: pos))
                i += 1
            default:
                throw MathError.unexpectedCharacter(c, pos)
            }
        }

        return tokens
    }

    // MARK: - 标识符拆分

    /// 已知的函数名与常量名（按长度从长到短排序，贪心时优先最长匹配，如 sinh 先于 sin、log2 先于 log）
    private static let knownWords: [String] = {
        let words = Set(Builtins.functions.keys).union(Builtins.constants.keys)
        return words.sorted { $0.count != $1.count ? $0.count > $1.count : $0 < $1 }
    }()

    private static func longestKnownPrefix(of rest: String) -> String? {
        knownWords.first { rest.hasPrefix($0) }
    }

    /// 把一段连续词拆成标识符。规则：
    /// - 整段就是已知函数/常量名（sin、sinh、log2、pi、e…）→ 整体一个标识符；
    /// - 否则贪心取「最长的已知名字前缀」整块保留，前提是它后面是词尾或字母（`xsin(x)` → x、sin、x）；
    /// - 剩下的每个字母算一个独立变量；字母后面紧跟的数字/下划线是下标，粘在该字母上（`x1`、`x_1`、`x_1y` → x_1、y）；
    /// - 下划线开头的段（如 `_k`）整段保留为一个内部变量名。
    ///
    /// 所以 `xy` → x、y（两个变量相乘），`2xy` → 2、x、y，`pix` → pi、x。
    static func splitIdentifier(_ word: String) -> [(raw: String, offset: Int)] {
        if knownWords.contains(word) {
            return [(word, 0)]
        }

        let chars = Array(word)
        var pieces: [(raw: String, offset: Int)] = []
        var k = 0

        while k < chars.count {
            let rest = String(chars[k...])

            if let match = longestKnownPrefix(of: rest) {
                let after = k + match.count
                // 前缀后面紧跟数字（例如 "sin2"）不算函数调用意图，退回按字母拆
                if after == chars.count || chars[after].isLetter {
                    pieces.append((match, k))
                    k = after
                    continue
                }
            }

            if chars[k].isLetter {
                // 单字母变量 + 可选下标（数字/下划线）
                var end = k + 1
                while end < chars.count && (chars[end] == "_" || isDigit(chars[end])) {
                    end += 1
                }
                pieces.append((String(chars[k..<end]), k))
                k = end
                continue
            }

            // 下划线开头的内部变量名：整段保留
            var end = k + 1
            while end < chars.count && (chars[end].isLetter || chars[end] == "_" || isDigit(chars[end])) {
                end += 1
            }
            pieces.append((String(chars[k..<end]), k))
            k = end
        }

        return pieces
    }
}
