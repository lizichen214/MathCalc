import Foundation

public enum UnaryOperator: String, Equatable {
    case negate = "-"
    case positive = "+"
}

public enum BinaryOperator: String, Equatable {
    case add = "+"
    case subtract = "-"
    case multiply = "×"
    case divide = "÷"
    case power = "^"
}

/// 表达式的抽象语法树。只描述结构，不带求值状态。
public indirect enum Expression: Equatable {
    case number(Double)
    /// 内置常量（pi、e、tau、phi）。单独成 case 是为了让精确值计算知道它不是有理数。
    case constant(name: String, value: Double)
    case variable(String)
    case unary(UnaryOperator, Expression)
    case binary(BinaryOperator, Expression, Expression)
    case call(String, [Expression])
    case percent(Expression)
    case factorial(Expression)

    /// 自由变量：按首次出现的顺序去重。常量（pi、e…）在解析时已经折叠成 `.number`，不会出现在这里。
    public var freeVariables: [String] {
        var order: [String] = []
        var seen = Set<String>()
        collectVariables(into: &order, seen: &seen)
        return order
    }

    private func collectVariables(into order: inout [String], seen: inout Set<String>) {
        switch self {
        case .number, .constant:
            break
        case .variable(let name):
            if seen.insert(name).inserted { order.append(name) }
        case .unary(_, let operand):
            operand.collectVariables(into: &order, seen: &seen)
        case .binary(_, let lhs, let rhs):
            lhs.collectVariables(into: &order, seen: &seen)
            rhs.collectVariables(into: &order, seen: &seen)
        case .call(_, let args):
            for arg in args { arg.collectVariables(into: &order, seen: &seen) }
        case .percent(let operand), .factorial(let operand):
            operand.collectVariables(into: &order, seen: &seen)
        }
    }
}
