import Foundation

/// 一次「输入 → 本地能给出什么」的判断结果，界面直接按 case 渲染。
public enum Evaluation: Equatable {
    /// 输入为空
    case empty
    /// 算出了一个确定的数值
    case value(Double)
    /// 式子合法，但还有这些变量没有有效的数值
    case needsVariables([String])
    /// 本地暂不处理（例如方程、不等式），提示用户交给 AI
    case deferred(String)
    /// 语法或定义域错误
    case failure(String)
}

/// 本地计算引擎的门面。UI 只依赖这一层，不直接碰 Tokenizer / Parser / Evaluator。
public struct MathEngine {
    public init() {}

    public func parse(_ input: String) throws -> Expression {
        try Parser.parse(input)
    }

    public func evaluate(_ input: String, variables: [String: Double] = [:]) throws -> Double {
        let expression = try parse(input)
        return try Evaluator(variables: variables).evaluate(expression)
    }

    /// 输入里出现的自由变量（按首次出现顺序）。解析失败返回空数组。
    public func freeVariables(in input: String) -> [String] {
        guard let expression = try? parse(input) else { return [] }
        return expression.freeVariables
    }

    /// 把「变量的原始文本输入」转成可用数值；空串、非数字、NaN/Inf 都视为无效。
    public static func numericValue(from raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Double(trimmed), value.isFinite else { return nil }
        return value
    }

    /// 核心入口：实时判断当前输入能算出什么。
    public func analyze(_ input: String, variableValues: [String: String] = [:]) -> Evaluation {
        if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .empty }

        let expression: Expression
        do {
            expression = try parse(input)
        } catch let error as MathError {
            if case .statementNotSupported(let message) = error { return .deferred(message) }
            return .failure(error.description)
        } catch {
            return .failure(error.localizedDescription)
        }

        let free = expression.freeVariables
        let missing = free.filter { Self.numericValue(from: variableValues[$0] ?? "") == nil }
        if !missing.isEmpty { return .needsVariables(missing) }

        var numeric: [String: Double] = [:]
        for name in free {
            numeric[name] = Self.numericValue(from: variableValues[name] ?? "")
        }

        do {
            return .value(try Evaluator(variables: numeric).evaluate(expression))
        } catch let error as MathError {
            return .failure(error.description)
        } catch {
            return .failure(error.localizedDescription)
        }
    }
}
