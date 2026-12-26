import Foundation

/// 数值格式化：界面展示与错误消息共用，保证同一个数只有一种写法。
public enum MathFormat {
    /// 最多 12 位有效数字；极大 / 极小数转科学计数法；去掉 "-0"。
    public static func string(_ x: Double) -> String {
        if x.isNaN { return "NaN" }
        if x.isInfinite { return x > 0 ? "∞" : "-∞" }
        if x == 0 { return "0" }
        let a = abs(x)
        if a >= 1e15 || a < 1e-9 {
            return String(format: "%.10g", x)
        }
        var s = String(format: "%.12g", x)
        if s == "-0" { s = "0" }
        return s
    }

    /// 数值的 LaTeX 写法（给 KaTeX 渲染）：科学计数法转成 `m\times 10^{e}`。
    public static func latex(_ x: Double) -> String {
        if x.isNaN { return "\\text{NaN}" }
        if x.isInfinite { return x > 0 ? "+\\infty" : "-\\infty" }
        let s = string(x)
        guard let eIndex = s.firstIndex(of: "e") else { return s }
        let mantissa = String(s[..<eIndex])
        var exponent = String(s[s.index(after: eIndex)...])
        if exponent.hasPrefix("+") { exponent.removeFirst() }
        return "\(mantissa)\\times 10^{\(exponent)}"
    }
}
