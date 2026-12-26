import Foundation

/// 有理数（精确值用）。所有运算溢出时返回 nil，表示放弃精确形式，而不是给出错误答案。
public struct Fraction: Equatable {
    public let numerator: Int64
    public let denominator: Int64

    public init?(numerator: Int64, denominator: Int64) {
        guard denominator != 0, numerator != Int64.min, denominator != Int64.min else { return nil }
        var n = numerator
        var d = denominator
        if d < 0 {
            n = -n
            d = -d
        }
        if n == 0 {
            self.numerator = 0
            self.denominator = 1
            return
        }
        let g = Self.gcd(n < 0 ? -n : n, d)
        self.numerator = n / g
        self.denominator = d / g
    }

    public var isInteger: Bool { denominator == 1 }

    /// 把十进制文本（"0.1"、"1e-3"、"-2.5"）转成精确分数。
    public static func fromDecimalString(_ text: String) -> Fraction? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        var body = Substring(trimmed)
        var negative = false
        if body.hasPrefix("-") {
            negative = true
            body = body.dropFirst()
        } else if body.hasPrefix("+") {
            body = body.dropFirst()
        }

        var exponent = 0
        if let eIndex = body.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            guard let parsed = Int(body[body.index(after: eIndex)...]) else { return nil }
            exponent = parsed
            body = body[..<eIndex]
        }

        var digits = ""
        var decimalCount = 0
        var seenDot = false
        for ch in body {
            if ch == "." {
                if seenDot { return nil }
                seenDot = true
                continue
            }
            guard ch.isASCII, ch.isNumber, let digit = ch.wholeNumberValue else { return nil }
            digits.append(String(digit))
            if seenDot { decimalCount += 1 }
        }
        guard !digits.isEmpty else { return nil }

        var start = digits.startIndex
        while start < digits.index(before: digits.endIndex) && digits[start] == "0" {
            start = digits.index(after: start)
        }
        digits = String(digits[start...])
        if digits == "0" { return Fraction(numerator: 0, denominator: 1) }

        let scale = exponent - decimalCount
        if scale >= 0 {
            guard let factor = powerOfTen(scale), let value = Int64(digits),
                  let product = multiplyInt64(value, factor) else { return nil }
            return Fraction(numerator: negative ? -product : product, denominator: 1)
        } else {
            guard let denominator = powerOfTen(-scale), let value = Int64(digits) else { return nil }
            return Fraction(numerator: negative ? -value : value, denominator: denominator)
        }
    }

    /// 数值的十进制最短表示转分数（0.1 → 1/10，而不是二进制近似）。
    public static func fromDouble(_ value: Double) -> Fraction? {
        guard value.isFinite else { return nil }
        if value == value.rounded(), abs(value) < 9e15 {
            return Fraction(numerator: Int64(value), denominator: 1)
        }
        let text = String(format: "%.15g", locale: Locale(identifier: "en_US_POSIX"), value)
        return fromDecimalString(text)
    }

    public static func add(_ a: Fraction, _ b: Fraction) -> Fraction? {
        let (left, o1) = a.numerator.multipliedReportingOverflow(by: b.denominator)
        let (right, o2) = b.numerator.multipliedReportingOverflow(by: a.denominator)
        guard !o1, !o2 else { return nil }
        let (sum, o3) = left.addingReportingOverflow(right)
        let (den, o4) = a.denominator.multipliedReportingOverflow(by: b.denominator)
        guard !o3, !o4 else { return nil }
        return Fraction(numerator: sum, denominator: den)
    }

    public static func negate(_ a: Fraction) -> Fraction? {
        guard a.numerator != Int64.min else { return nil }
        return Fraction(numerator: -a.numerator, denominator: a.denominator)
    }

    public static func subtract(_ a: Fraction, _ b: Fraction) -> Fraction? {
        guard let negated = negate(b) else { return nil }
        return add(a, negated)
    }

    public static func multiply(_ a: Fraction, _ b: Fraction) -> Fraction? {
        let (n, o1) = a.numerator.multipliedReportingOverflow(by: b.numerator)
        let (d, o2) = a.denominator.multipliedReportingOverflow(by: b.denominator)
        guard !o1, !o2 else { return nil }
        return Fraction(numerator: n, denominator: d)
    }

    public static func divide(_ a: Fraction, _ b: Fraction) -> Fraction? {
        guard b.numerator != 0, b.numerator != Int64.min else { return nil }
        let (n, o1) = a.numerator.multipliedReportingOverflow(by: b.denominator)
        let (d, o2) = a.denominator.multipliedReportingOverflow(by: b.numerator)
        guard !o1, !o2 else { return nil }
        return Fraction(numerator: n, denominator: d)
    }

    public static func power(_ base: Fraction, _ exponent: Int) -> Fraction? {
        if exponent == 0 { return Fraction(numerator: 1, denominator: 1) }
        if exponent < 0 {
            guard exponent != Int.min,
                  let one = Fraction(numerator: 1, denominator: 1),
                  let inverted = divide(one, base) else { return nil }
            return power(inverted, -exponent)
        }
        var result = Fraction(numerator: 1, denominator: 1)
        var current = base
        var remaining = exponent
        while remaining > 0 {
            if remaining & 1 == 1 {
                guard let next = result.flatMap({ multiply($0, current) }) else { return nil }
                result = next
            }
            remaining >>= 1
            if remaining > 0 {
                guard let squared = multiply(current, current) else { return nil }
                current = squared
            }
        }
        return result
    }

    /// LaTeX 形式：整数直接写，否则 `\frac{p}{q}`。
    public var latex: String {
        if denominator == 1 { return "\(numerator)" }
        let sign = numerator < 0 ? "-" : ""
        let magnitude = numerator < 0 ? -numerator : numerator
        return "\(sign)\\frac{\(magnitude)}{\(denominator)}"
    }

    // MARK: - 私有

    private static func gcd(_ a: Int64, _ b: Int64) -> Int64 {
        var x = a
        var y = b
        while y != 0 {
            let t = x % y
            x = y
            y = t
        }
        return x == 0 ? 1 : x
    }

    private static func powerOfTen(_ exponent: Int) -> Int64? {
        guard exponent >= 0, exponent <= 18 else { return nil }
        var result: Int64 = 1
        for _ in 0..<exponent { result *= 10 }
        return result
    }

    private static func multiplyInt64(_ a: Int64, _ b: Int64) -> Int64? {
        let (result, overflow) = a.multipliedReportingOverflow(by: b)
        return overflow ? nil : result
    }
}
