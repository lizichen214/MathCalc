import Foundation

/// 对语法树求值。所有失败都以 `MathError` 抛出，不产生 NaN / Inf 结果。
public struct Evaluator {
    public let variables: [String: Double]
    /// 用户自定义函数（笔记本里 `f(x) = …` 定义的那些）
    public let userFunctions: [String: UserFunction]
    private let depth: Int

    public init(
        variables: [String: Double] = [:],
        userFunctions: [String: UserFunction] = [:],
        depth: Int = 0
    ) {
        self.variables = variables
        self.userFunctions = userFunctions
        self.depth = depth
    }

    public func evaluate(_ expression: Expression) throws -> Double {
        switch expression {
        case .number(let value):
            return value

        case .constant(_, let value):
            return value

        case .variable(let name):
            guard let value = variables[name] else { throw MathError.unboundVariable(name) }
            return value

        case .unary(let op, let operand):
            let value = try evaluate(operand)
            switch op {
            case .negate: return -value
            case .positive: return value
            }

        case .binary(let op, let lhs, let rhs):
            let a = try evaluate(lhs)
            let b = try evaluate(rhs)
            switch op {
            case .add: return try Self.finite(a + b)
            case .subtract: return try Self.finite(a - b)
            case .multiply: return try Self.finite(a * b)
            case .divide:
                if b == 0 { throw MathError.divisionByZero }
                return try Self.finite(a / b)
            case .power:
                return try Builtins.power(a, b)
            }

        case .call(let name, let args):
            let values = try args.map { try evaluate($0) }
            if let function = Builtins.functions[name] {
                if args.count < function.minArgs || (function.maxArgs.map { args.count > $0 } ?? false) {
                    throw MathError.invalidArgumentCount(function: name, expected: function.arityText, got: args.count)
                }
                return try function.apply(values)
            }
            if let userFunction = userFunctions[name] {
                guard depth < 64 else {
                    throw MathError.domainError("函数调用层数过深（可能存在无限递归）")
                }
                guard values.count == userFunction.parameters.count else {
                    throw MathError.invalidArgumentCount(
                        function: name,
                        expected: "\(userFunction.parameters.count)",
                        got: values.count
                    )
                }
                var scope = variables
                for (parameter, value) in zip(userFunction.parameters, values) {
                    scope[parameter] = value
                }
                return try Evaluator(variables: scope, userFunctions: userFunctions, depth: depth + 1)
                    .evaluate(userFunction.body)
            }
            throw MathError.unknownFunction(name)

        case .percent(let operand):
            return try evaluate(operand) / 100

        case .factorial(let operand):
            return try Builtins.factorial(try evaluate(operand))
        }
    }

    private static func finite(_ value: Double) throws -> Double {
        if value.isNaN { throw MathError.domainError("运算结果没有定义") }
        if value.isInfinite { throw MathError.overflow }
        return value
    }
}
