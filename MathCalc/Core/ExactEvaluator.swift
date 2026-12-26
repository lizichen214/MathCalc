import Foundation

/// 精确值求值：只对手里有理数能确定的表达式给结果；遇到 π、e、开方、函数调用等一律返回 nil。
public enum ExactEvaluator {
    public static func evaluate(_ expression: Expression, exactVariables: [String: Fraction]) -> Fraction? {
        switch expression {
        case .number(let value):
            return Fraction.fromDouble(value)

        case .constant:
            return nil

        case .variable(let name):
            return exactVariables[name]

        case .unary(let op, let operand):
            guard let value = evaluate(operand, exactVariables: exactVariables) else { return nil }
            switch op {
            case .negate: return Fraction.negate(value)
            case .positive: return value
            }

        case .binary(let op, let lhs, let rhs):
            guard let a = evaluate(lhs, exactVariables: exactVariables),
                  let b = evaluate(rhs, exactVariables: exactVariables) else { return nil }
            switch op {
            case .add: return Fraction.add(a, b)
            case .subtract: return Fraction.subtract(a, b)
            case .multiply: return Fraction.multiply(a, b)
            case .divide: return Fraction.divide(a, b)
            case .power:
                guard b.isInteger, let exponent = Int(exactly: b.numerator) else { return nil }
                return Fraction.power(a, exponent)
            }

        case .percent(let operand):
            guard let value = evaluate(operand, exactVariables: exactVariables),
                  let hundred = Fraction(numerator: 100, denominator: 1) else { return nil }
            return Fraction.divide(value, hundred)

        case .factorial(let operand):
            guard let value = evaluate(operand, exactVariables: exactVariables),
                  value.isInteger, value.numerator >= 0, value.numerator <= 20 else { return nil }
            var result = Fraction(numerator: 1, denominator: 1)
            let n = value.numerator
            if n >= 2 {
                for i in 2...n {
                    guard let factor = Fraction(numerator: i, denominator: 1),
                          let next = result.flatMap({ Fraction.multiply($0, factor) }) else { return nil }
                    result = next
                }
            }
            return result

        case .call:
            return nil
        }
    }
}
