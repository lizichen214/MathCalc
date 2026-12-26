import Foundation

public struct AIResultPayload: Equatable {
    /// 最终答案的 LaTeX（已去掉外层 `$`、`\( \)`、`\[ \]`）；解析失败时为 nil
    public let answerLatex: String?
    /// 中文解答（Markdown + LaTeX）
    public let solution: String
    /// 模型原始正文
    public let raw: String

    public init(answerLatex: String?, solution: String, raw: String) {
        self.answerLatex = answerLatex
        self.solution = solution
        self.raw = raw
    }
}

/// 解析模型返回的 JSON：`{"answer": "...", "solution": "..."}`。
/// 模型偶尔会包 ```json 围栏或在前后加说明文字，这里按「围栏内 → 整段 → 第一个 { 到最后一个 }」依次尝试；
/// 全部失败时退回原文作为解答，answerLatex 为 nil，界面提示「解答见右侧」。
public enum AIResultParser {
    public static func parse(_ content: String) -> AIResultPayload {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        for candidate in jsonCandidates(from: trimmed) {
            let repaired = repairJSONEscapes(candidate)
            let variants = repaired == candidate ? [candidate] : [repaired, candidate]
            for variant in variants {
                guard let data = variant.data(using: .utf8),
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                let answerRaw = (object["answer"] as? String) ?? (object["answer_latex"] as? String)
                let solutionRaw = (object["solution"] as? String)
                    ?? (object["explanation"] as? String)
                    ?? (object["steps"] as? String)
                    ?? ""
                let answer = sanitizeAnswer(answerRaw)
                let solution = solutionRaw.trimmingCharacters(in: .whitespacesAndNewlines)
                if answer != nil || !solution.isEmpty {
                    return AIResultPayload(
                        answerLatex: answer,
                        solution: solution.isEmpty ? trimmed : solution,
                        raw: content
                    )
                }
            }
        }
        return AIResultPayload(answerLatex: nil, solution: trimmed, raw: content)
    }

    /// 模型经常把 LaTeX 反斜杠直接塞进 JSON 字符串（`\frac`、`\approx`、`\left`），
    /// 严格 JSON 解码会失败，或者把 `\frac` 拆成换页符 + `rac`。这里只在 JSON 字符串内部做修复：
    /// - `\"` `\\` `\/` `\uXXXX` 保留为 JSON 转义；
    /// - `\b` `\f` `\n` `\r` `\t` 后面紧跟的字母若拼成常见 LaTeX 命令（`frac`、`neq`、`right`、`times`…），当成 LaTeX 补成字面反斜杠；
    ///   否则保留为真正的 JSON 转义（换行 / 制表符）；
    /// - 其余反斜杠（`\approx`、`\left`、`\(` …）一律当作字面反斜杠（`\\`）；
    /// - 字符串里的裸换行 / 制表符转成 `\n` / `\t`。
    private static let latexCommandsStartingWithEscape: Set<String> = [
        // b
        "beta", "bar", "binom", "begin", "bmod", "boxed", "big", "bigl", "bigr", "Big", "Bigl",
        "Bigr", "bigg", "biggl", "biggr", "bullet", "bot", "bf", "bm", "because", "backslash",
        // f
        "frac", "forall", "flat", "frown", "floor", "fbox", "footnotesize",
        // n
        "ne", "neq", "nu", "nabla", "not", "notin", "ni", "nless", "ngtr", "nleq", "ngeq",
        "newline", "nonumber", "notag", "nparallel", "nmid", "nsim", "ncong", "neg", "nolimits",
        // r
        "rho", "right", "rightarrow", "Rightarrow", "rangle", "rfloor", "rceil", "rm", "rvert", "rVert",
        // t
        "tan", "tau", "text", "textbf", "textrm", "textit", "textstyle", "times", "tfrac", "tilde",
        "to", "top", "triangle", "triangleleft", "triangleright", "triangleq", "theta", "tanh", "tiny"
    ]

    private static func repairJSONEscapes(_ text: String) -> String {
        let chars = Array(text)
        var out = ""
        out.reserveCapacity(chars.count + 32)
        var i = 0
        var inString = false

        while i < chars.count {
            let c = chars[i]

            if !inString {
                if c == "\"" { inString = true }
                out.append(c)
                i += 1
                continue
            }

            if c == "\"" {
                inString = false
                out.append(c)
                i += 1
                continue
            }
            if c == "\n" { out += "\\n"; i += 1; continue }
            if c == "\r" { out += "\\r"; i += 1; continue }
            if c == "\t" { out += "\\t"; i += 1; continue }

            if c == "\\" {
                guard i + 1 < chars.count else {
                    out += "\\\\"
                    i += 1
                    continue
                }
                let next = chars[i + 1]

                if next == "\\" || next == "\"" || next == "/" {
                    out.append("\\")
                    out.append(next)
                    i += 2
                    continue
                }
                if next == "u", i + 5 < chars.count,
                   chars[(i + 2)...(i + 5)].allSatisfy({ $0.isHexDigit }) {
                    out += String(chars[i..<(i + 6)])
                    i += 6
                    continue
                }
                if "bfnrt".contains(next) {
                    var j = i + 1
                    while j < chars.count && chars[j].isASCII && chars[j].isLetter { j += 1 }
                    let word = String(chars[(i + 1)..<j])
                    if latexCommandsStartingWithEscape.contains(word) {
                        out += "\\\\"
                        i += 1
                        continue
                    }
                    out.append("\\")
                    out.append(next)
                    i += 2
                    continue
                }
                out += "\\\\"
                i += 1
                continue
            }

            out.append(c)
            i += 1
        }
        return out
    }

    private static func jsonCandidates(from text: String) -> [String] {
        var candidates: [String] = []
        if let fenced = fencedContent(text) { candidates.append(fenced) }
        candidates.append(text)
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end {
            candidates.append(String(text[start...end]))
        }
        return candidates
    }

    /// 取出 ```json ... ``` 围栏内的正文
    private static func fencedContent(_ text: String) -> String? {
        guard let open = text.range(of: "```") else { return nil }
        let afterOpen = text[open.upperBound...]
        guard let firstNewline = afterOpen.firstIndex(of: "\n") else { return nil }
        let body = afterOpen[afterOpen.index(after: firstNewline)...]
        guard let close = body.range(of: "```") else { return nil }
        return String(body[..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 去掉模型偶尔自带的数学定界符
    private static func sanitizeAnswer(_ raw: String?) -> String? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let pairs = [("\\[", "\\]"), ("\\(", "\\)"), ("$$", "$$"), ("$", "$")]
        for (open, close) in pairs {
            if text.hasPrefix(open), text.hasSuffix(close), text.count > open.count + close.count {
                text = String(text.dropFirst(open.count).dropLast(close.count))
                text = text.trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        return text.isEmpty ? nil : text
    }
}
