import Foundation

/// 本地计算引擎统一抛出的错误。`description` 直接面向界面展示（中文）。
public enum MathError: Error, Equatable, LocalizedError {
    case emptyInput
    case unexpectedCharacter(Character, Int)
    case unexpectedToken(String, Int)
    case unexpectedEnd
    case missingClosingParenthesis(Int)
    case unknownFunction(String)
    case functionNeedsParentheses(String)
    case unboundVariable(String)
    case invalidArgumentCount(function: String, expected: String, got: Int)
    case divisionByZero
    case domainError(String)
    case syntaxError(String)
    case overflow
    /// 语法本地能识别，但属于「方程 / 不等式」等暂未接入的能力，交给上层决定（通常是转 AI）。
    case statementNotSupported(String)

    public var description: String {
        switch self {
        case .emptyInput:
            return "请输入数学式子"
        case .unexpectedCharacter(let ch, let pos):
            return "第 \(pos) 个字符无法识别：「\(ch)」"
        case .unexpectedToken(let text, let pos):
            return "第 \(pos) 个字符处出现了意外的「\(text)」"
        case .unexpectedEnd:
            return "式子不完整：末尾缺少运算数或右括号"
        case .missingClosingParenthesis(let pos):
            return "第 \(pos) 个字符处的左括号没有闭合"
        case .unknownFunction(let name):
            return "不认识的函数：\(name)"
        case .functionNeedsParentheses(let name):
            return "函数 \(name) 后面要跟括号，例如 \(name)(x)（单个字母才是变量）"
        case .unboundVariable(let name):
            return "变量 \(name) 还没有赋值"
        case .invalidArgumentCount(let function, let expected, let got):
            return "函数 \(function) 需要 \(expected) 个参数，实际给了 \(got) 个"
        case .divisionByZero:
            return "除以 0 没有定义"
        case .domainError(let message):
            return message
        case .syntaxError(let message):
            return message
        case .overflow:
            return "结果超出可表示范围"
        case .statementNotSupported(let message):
            return message
        }
    }

    public var errorDescription: String? { description }
}
