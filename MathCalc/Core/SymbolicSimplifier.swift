import Foundation

/// 本地代数式化简器：把含未定义变量的表达式当多项式做精确有理系数化简
/// （展开括号、合并同类项、处理常数分母与整数次幂）。
///
/// 只接受「多项式」范畴：变量、有理数系数、加减乘、除以常数、非负整数次幂。
/// 遇到符号分母（如 `(x^2-1)/(x-1)`）、根式、三角/对数等函数、非整数或负指数时返回 nil，
/// 由调用方退回 AI 化简，避免给出错误结果。
public struct SymbolicSimplifier {
    public init() {}

    /// 化简 AST 表达式，返回最简形式的 LaTeX；不支持的结构或运算溢出返回 nil。
    public func simplify(_ expression: Expression) -> String? {
        guard let polynomial = SymbolicPolynomial(expression) else { return nil }
        return polynomial.latex()
    }
}

// MARK: - 单项式

private struct SymbolicMonomial: Hashable, Comparable {
    var exponents: [String: Int] = [:]

    static let one = SymbolicMonomial()

    static func variable(_ name: String) -> SymbolicMonomial {
        SymbolicMonomial(exponents: [name: 1])
    }

    var degree: Int { exponents.values.reduce(0, +) }

    func multiplied(by other: SymbolicMonomial) -> SymbolicMonomial? {
        var result = exponents
        for (name, exponent) in other.exponents {
            let sum = (result[name] ?? 0) + exponent
            guard sum <= 64 else { return nil }
            result[name] = sum
        }
        return SymbolicMonomial(exponents: result)
    }

    /// 次数高的项在前；同次数按变量名顺序比较指数，指数大的在前。
    static func < (lhs: SymbolicMonomial, rhs: SymbolicMonomial) -> Bool {
        if lhs.degree != rhs.degree { return lhs.degree < rhs.degree }
        let names = Set(lhs.exponents.keys).union(rhs.exponents.keys).sorted()
        for name in names {
            let left = lhs.exponents[name] ?? 0
            let right = rhs.exponents[name] ?? 0
            if left != right { return left < right }
        }
        return false
    }

    static func == (lhs: SymbolicMonomial, rhs: SymbolicMonomial) -> Bool {
        lhs.exponents == rhs.exponents
    }

    func hash(into hasher: inout Hasher) {
        for name in exponents.keys.sorted() {
            hasher.combine(name)
            hasher.combine(exponents[name])
        }
    }

    func latex() -> String {
        var output = ""
        for name in exponents.keys.sorted() {
            guard let exponent = exponents[name], exponent > 0 else { continue }
            let base = Self.latexName(name)
            if exponent == 1 {
                output += base
            } else {
                output += "\(base)^{\(exponent)}"
            }
        }
        return output
    }

    private static func latexName(_ name: String) -> String {
        guard let underscore = name.firstIndex(of: "_") else { return name }
        let base = String(name[..<underscore])
        let subscriptText = String(name[name.index(after: underscore)...])
        guard !base.isEmpty, !subscriptText.isEmpty else { return name }
        return "\(base)_{\(subscriptText)}"
    }
}

// MARK: - 多项式

private struct SymbolicPolynomial {
    /// 非零项：单项式 → 有理系数。空字典即零多项式。
    var terms: [SymbolicMonomial: Fraction]

    init(terms: [SymbolicMonomial: Fraction]) {
        self.terms = terms
    }

    static let zero = SymbolicPolynomial(terms: [:])
    static let one = SymbolicPolynomial(terms: [.one: Fraction(numerator: 1, denominator: 1)!])

    var isZero: Bool { terms.isEmpty }

    var isConstant: Bool {
        terms.keys.allSatisfy { $0.exponents.isEmpty }
    }

    var constantValue: Fraction? {
        guard isConstant else { return nil }
        return terms[.one] ?? Fraction(numerator: 0, denominator: 1)
    }

    static func constant(_ value: Fraction) -> SymbolicPolynomial {
        value.numerator == 0 ? .zero : SymbolicPolynomial(terms: [.one: value])
    }

    // MARK: 构造（来自表达式 AST）

    init?(_ expression: Expression) {
        switch expression {
        case .number(let value):
            guard let fraction = Fraction.fromDouble(value), abs(fraction.denominator) <= 1_000_000 else {
                return nil
            }
            self = .constant(fraction)

        case .constant:
            // pi / e 等无理常数不进多项式，交给 AI
            return nil

        case .variable(let name):
            self = SymbolicPolynomial(terms: [.variable(name): Fraction(numerator: 1, denominator: 1)!])

        case .unary(let op, let operand):
            guard let inner = SymbolicPolynomial(operand) else { return nil }
            switch op {
            case .positive:
                self = inner
            case .negate:
                guard let negated = inner.negated() else { return nil }
                self = negated
            }

        case .binary(let op, let lhs, let rhs):
            guard let left = SymbolicPolynomial(lhs), let right = SymbolicPolynomial(rhs) else { return nil }
            let result: SymbolicPolynomial?
            switch op {
            case .add:
                result = left.adding(right)
            case .subtract:
                result = left.subtracting(right)
            case .multiply:
                result = left.multiplied(by: right)
            case .divide:
                // 只允许除以非零常数；符号分母（有理式约分）交给 AI
                guard let divisor = right.constantValue, divisor.numerator != 0,
                      let inverse = Fraction.divide(Fraction(numerator: 1, denominator: 1)!, divisor) else {
                    return nil
                }
                result = left.scaled(by: inverse)
            case .power:
                guard let exponentFraction = right.constantValue,
                      exponentFraction.isInteger,
                      let exponent = Int(exactly: exponentFraction.numerator),
                      exponent >= 0, exponent <= 32 else { return nil }
                result = left.powered(exponent)
            }
            guard let result else { return nil }
            self = result

        case .call, .percent, .factorial:
            return nil
        }
    }

    // MARK: 运算

    func negated() -> SymbolicPolynomial? {
        var output: [SymbolicMonomial: Fraction] = [:]
        for (monomial, coefficient) in terms {
            guard let value = Fraction.negate(coefficient) else { return nil }
            output[monomial] = value
        }
        return SymbolicPolynomial(terms: output)
    }

    func scaled(by factor: Fraction) -> SymbolicPolynomial? {
        if factor.numerator == 0 || isZero { return .zero }
        var output: [SymbolicMonomial: Fraction] = [:]
        for (monomial, coefficient) in terms {
            guard let product = Fraction.multiply(coefficient, factor) else { return nil }
            if product.numerator != 0 { output[monomial] = product }
        }
        return SymbolicPolynomial(terms: output)
    }

    func adding(_ other: SymbolicPolynomial) -> SymbolicPolynomial? {
        var output = terms
        for (monomial, coefficient) in other.terms {
            if let existing = output[monomial] {
                guard let sum = Fraction.add(existing, coefficient) else { return nil }
                if sum.numerator == 0 { output.removeValue(forKey: monomial) } else { output[monomial] = sum }
            } else {
                output[monomial] = coefficient
            }
        }
        return SymbolicPolynomial(terms: output)
    }

    func subtracting(_ other: SymbolicPolynomial) -> SymbolicPolynomial? {
        guard let negated = other.negated() else { return nil }
        return adding(negated)
    }

    func multiplied(by other: SymbolicPolynomial) -> SymbolicPolynomial? {
        if isZero || other.isZero { return .zero }
        guard terms.count * other.terms.count <= 4096 else { return nil }
        var output: [SymbolicMonomial: Fraction] = [:]
        for (leftMonomial, leftCoefficient) in terms {
            for (rightMonomial, rightCoefficient) in other.terms {
                guard let monomial = leftMonomial.multiplied(by: rightMonomial),
                      let product = Fraction.multiply(leftCoefficient, rightCoefficient) else { return nil }
                if let existing = output[monomial] {
                    guard let sum = Fraction.add(existing, product) else { return nil }
                    if sum.numerator == 0 { output.removeValue(forKey: monomial) } else { output[monomial] = sum }
                } else if product.numerator != 0 {
                    output[monomial] = product
                }
                guard output.count <= 300 else { return nil }
            }
        }
        return SymbolicPolynomial(terms: output)
    }

    func powered(_ exponent: Int) -> SymbolicPolynomial? {
        guard exponent >= 0, exponent <= 32 else { return nil }
        if exponent == 0 { return .one }
        var result = SymbolicPolynomial.one
        var base = self
        var remaining = exponent
        while remaining > 0 {
            if remaining & 1 == 1 {
                guard let next = result.multiplied(by: base) else { return nil }
                result = next
            }
            remaining >>= 1
            if remaining > 0 {
                guard let squared = base.multiplied(by: base) else { return nil }
                base = squared
            }
        }
        return result
    }

    // MARK: 输出

    func latex() -> String {
        if terms.isEmpty { return "0" }
        let sorted = terms.sorted { $0.key > $1.key }
        var output = ""
        for (index, item) in sorted.enumerated() {
            let monomial = item.key
            let coefficient = item.value
            let negative = coefficient.numerator < 0
            if index == 0 {
                if negative { output += "-" }
            } else {
                output += negative ? " - " : " + "
            }

            let magnitude = coefficient.numerator < 0 ? -coefficient.numerator : coefficient.numerator
            let hasVariables = !monomial.exponents.isEmpty
            if coefficient.denominator == 1 {
                if !(magnitude == 1 && hasVariables) {
                    output += "\(magnitude)"
                }
            } else {
                output += "\\frac{\(magnitude)}{\(coefficient.denominator)}"
            }
            output += monomial.latex()
        }
        return output
    }
}
