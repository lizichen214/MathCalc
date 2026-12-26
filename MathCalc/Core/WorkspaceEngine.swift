import Foundation

/// 用户自定义函数：`let f(x, y) = x^2 + y`
public struct UserFunction: Equatable {
    public let name: String
    public let parameters: [String]
    public let body: Expression

    public init(name: String, parameters: [String], body: Expression) {
        self.name = name
        self.parameters = parameters
        self.body = body
    }
}

/// 笔记本的逐行环境：上面定义过的变量与函数，下面的行可见。
public struct MathEnvironment {
    public var variables: [String: Double] = [:]
    /// 变量对应的精确有理数（定义时算出来的；无精确形式则没有条目）
    public var exactVariables: [String: Fraction] = [:]
    public var functions: [String: UserFunction] = [:]

    public init() {}
}

/// 一行输入在本地能得到的结论。
public enum LineOutcome: Equatable {
    case empty
    /// `let` 定义行（定义性命令不显示输出）
    case definition(String)
    /// 求值结果：近似值 + 可选的精确值 LaTeX（如 `\frac{5}{6}`）
    case value(approximate: Double, exactLatex: String?)
    /// 含未定义变量的代数式：本地多项式化简结果（LaTeX）
    case symbolic(String)
    /// 含已定义变量的代数式：主显示是不代入的化简式，副显示是代入后的数值
    case symbolicValue(symbolicLatex: String, approximate: Double, exactLatex: String?)
    /// 本地不处理，提示按 ⌘↩ 交给 AI（方程、不等式、自然语言、高级记法、let 的 AI 计算）
    case needsAI(String)
    /// 引用了未定义的变量 / 函数（只用于 let 右侧 / 函数体等必须求成数值的场合）
    case undefined([String])
    /// AI 给了答案但无法绑定成单一变量 / 函数（例如多解 x = ±2）：答案照常显示，不写入环境
    case unbound(String)
    case failure(String)
}

/// 逐行求值的纯函数引擎：输入 `[LaTeX 行]`，输出每行的 `LineOutcome`。
///
/// 语义：
/// - 环境自顶向下；只有前面的行能影响后面的行；
/// - `let x = 3` 绑定变量，`let f(x) = x^2` 绑定函数，同名重定义覆盖旧定义；
/// - 普通 `x = 3` 一律视为方程（交给 AI），不再隐式赋值；
/// - `let A: A* = B` / `let A meet A* = B`：把含 A 的条件式交给 AI，答案回填后绑定 A；
/// - `let` 右边本地不支持的复杂计算也可交给 AI，AI 答案经 `aiAnswers` 回填后完成定义；
/// - 某一行求值失败或未定义时，不把新绑定写进环境（该行错误不影响它上面已成立的定义）；
/// - 删掉定义行后再整体重算，下面依赖它的行自然变成 `undefined`。
public struct WorkspaceEngine {
    public init() {}

    public func evaluate(lines: [String], aiAnswers: [String?] = []) -> [LineOutcome] {
        var environment = MathEnvironment()
        var outcomes: [LineOutcome] = []
        outcomes.reserveCapacity(lines.count)
        for (index, line) in lines.enumerated() {
            let answer = index < aiAnswers.count ? aiAnswers[index] : nil
            outcomes.append(evaluateLine(line, aiAnswer: answer, environment: &environment))
        }
        return outcomes
    }

    public func evaluateLine(_ source: String, aiAnswer: String? = nil, environment: inout MathEnvironment) -> LineOutcome {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .empty }
        // MathLive 模板还没填完（含 `\placeholder{}`）：不算错误，等填好再求值
        if trimmed.contains("\\placeholder") { return .empty }

        let statement = LaTeXParser.parseStatement(trimmed, knownFunctions: Set(environment.functions.keys))

        switch statement {
        case .empty:
            return .empty

        case .prose(let reason):
            return .needsAI(reason)

        case .relation(let reason):
            return .needsAI(reason)

        case .failure(let message):
            return .failure(message)

        case .letBinding(let name, let parameters, let rhs):
            switch rhs {
            case .expression(let expression):
                return applyLet(name: name, parameters: parameters, expression: expression, environment: &environment)
            case .needsAI(let reason):
                guard let answer = normalizedAIAnswer(aiAnswer) else { return .needsAI(reason) }
                return applyAIAnswer(answer, name: name, parameters: parameters, environment: &environment)
            }

        case .letConstraint(let name, let parameters, _):
            guard let answer = normalizedAIAnswer(aiAnswer) else {
                let display = targetDisplay(name: name, parameters: parameters)
                return .needsAI("求解 \(display)，按 ⌘↩ 交给 AI")
            }
            return applyAIAnswer(answer, name: name, parameters: parameters, environment: &environment)

        case .expression(let expression):
            let missing = missingNames(in: expression, environment: environment)
            if !missing.isEmpty {
                // 变量没定义：不报「未定义」，按代数式化简处理；
                // 本地的多项式化简（展开、合并同类项）会就直接算，算不了再交给 AI。
                if let simplified = SymbolicSimplifier().simplify(expression) {
                    return .symbolic(simplified)
                }
                return .needsAI("化简代数式（含未定义变量：\(missing.joined(separator: "、"))）")
            }
            do {
                let value = try Evaluator(
                    variables: environment.variables,
                    userFunctions: environment.functions
                ).evaluate(expression)
                let fraction = ExactEvaluator.evaluate(expression, exactVariables: environment.exactVariables)
                let exactLatex: String?
                if let fraction, fraction.denominator != 1 {
                    exactLatex = fraction.latex
                } else {
                    exactLatex = nil
                }
                // 即使变量有定义，含变量的代数式也按「不代入的化简式（主）+ 代入后的数值（副）」两行显示，
                // 逻辑同精确值 / 小数近似；本地不是多项式（如 \sin x、有理式）时退回原来的数值显示。
                if !expression.freeVariables.isEmpty,
                   let simplified = SymbolicSimplifier().simplify(expression) {
                    return .symbolicValue(symbolicLatex: simplified, approximate: value, exactLatex: exactLatex)
                }
                return .value(approximate: value, exactLatex: exactLatex)
            } catch let error as MathError {
                return .failure(error.description)
            } catch {
                return .failure(error.localizedDescription)
            }
        }
    }

    // MARK: - let 绑定

    private func normalizedAIAnswer(_ answer: String?) -> String? {
        guard let answer = answer?.trimmingCharacters(in: .whitespacesAndNewlines), !answer.isEmpty else { return nil }
        return answer
    }

    private func targetDisplay(name: String, parameters: [String]?) -> String {
        guard let parameters else { return name }
        return "\(name)(\(parameters.joined(separator: ", ")))"
    }

    /// AI 答案回填：从答案里取出右边表达式，解析后完成变量 / 函数定义。
    private func applyAIAnswer(
        _ answer: String,
        name: String,
        parameters: [String]?,
        environment: inout MathEnvironment
    ) -> LineOutcome {
        let display = targetDisplay(name: name, parameters: parameters)
        guard let rhsText = LaTeXParser.definitionRHS(from: answer, name: name, parameters: parameters) else {
            return .unbound("AI 答案「\(answer)」不宜直接写成 \(display) 的定义（多解或格式不同）；答案已显示，但未绑定")
        }
        guard let expression = LaTeXParser.parseExpression(rhsText, knownFunctions: Set(environment.functions.keys)) else {
            if parameters == nil {
                return .unbound("AI 答案「\(answer)」不是单一数值；答案已显示，但未绑定为变量 \(name)")
            }
            return .unbound("AI 答案「\(answer)」不是可解析的表达式；答案已显示，但未定义为函数 \(display)")
        }
        return applyLet(name: name, parameters: parameters, expression: expression, environment: &environment)
    }

    private func applyLet(
        name: String,
        parameters: [String]?,
        expression: Expression,
        environment: inout MathEnvironment
    ) -> LineOutcome {
        if Builtins.isFunction(name) || Builtins.constants[name] != nil {
            return .failure("\(name) 是内置名字，不能重新定义")
        }

        if let parameters {
            guard !parameters.isEmpty else { return .failure("函数至少要有一个参数，例如 let f(x) = …") }
            if Set(parameters).count != parameters.count { return .failure("函数参数名重复了") }
            let missing = missingNames(in: expression, environment: environment, bound: Set(parameters))
            if !missing.isEmpty { return .undefined(missing) }
            environment.functions[name] = UserFunction(name: name, parameters: parameters, body: expression)
            return .definition("\(name)(\(parameters.joined(separator: ", ")))")
        }

        let missing = missingNames(in: expression, environment: environment)
        if !missing.isEmpty { return .undefined(missing) }
        do {
            let value = try Evaluator(
                variables: environment.variables,
                userFunctions: environment.functions
            ).evaluate(expression)
            environment.variables[name] = value
            if let exact = ExactEvaluator.evaluate(expression, exactVariables: environment.exactVariables) {
                environment.exactVariables[name] = exact
            } else {
                environment.exactVariables.removeValue(forKey: name)
            }
            return .definition("\(name) = \(MathFormat.string(value))")
        } catch let error as MathError {
            return .failure(error.description)
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    private func missingNames(
        in expression: Expression,
        environment: MathEnvironment,
        bound: Set<String> = []
    ) -> [String] {
        expression.freeVariables.filter { name in
            !bound.contains(name) && environment.variables[name] == nil
        }
    }
}
