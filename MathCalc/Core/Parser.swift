import Foundation

/// 递归下降解析器，优先级从低到高：
///
///     expression := term (("+" | "-") term)*
///     term       := unary (("*" | "/" | 隐式乘法) unary)*
///     unary      := ("-" | "+") unary | power
///     power      := postfix ("^" unary)?            // 右结合：2^3^2 = 2^(3^2)；-2^2 = -(2^2)
///     postfix    := primary ("!" | "%")*
///     primary    := number | identifier "(" args ")" | identifier | "(" expression ")"
///
/// 隐式乘法与 `*` 同级、左结合：`1/2x` = (1/2)·x，`2x^2` = 2·(x^2)。
/// 只有「已知函数名 + 紧跟 (」才当作函数调用；其他 identifier 后跟 ( 视为变量乘括号：`x(x+1)`。
public struct Parser {
    private let tokens: [Token]
    private var index = 0

    public init(tokens: [Token]) {
        self.tokens = tokens
    }

    public static func parse(_ input: String) throws -> Expression {
        let tokens = try Tokenizer.tokenize(input)
        if tokens.isEmpty { throw MathError.emptyInput }
        if let relation = tokens.first(where: { $0.kind.isRelation }) {
            throw MathError.statementNotSupported("检测到「\(relation.text)」：这更像方程或不等式，本地求解模块还没接入 —— 按 ⌘↩ 交给 AI 解析。")
        }
        var parser = Parser(tokens: tokens)
        let expression = try parser.parseExpression()
        if let extra = parser.peek() {
            throw MathError.unexpectedToken(extra.text, extra.position)
        }
        return expression
    }

    // MARK: - 辅助

    private func peek() -> Token? {
        index < tokens.count ? tokens[index] : nil
    }

    private mutating func consume() -> Token {
        let token = tokens[index]
        index += 1
        return token
    }

    // MARK: - 语法规则

    private mutating func parseExpression() throws -> Expression {
        var left = try parseTerm()
        while let token = peek() {
            if token.kind == .plus {
                index += 1
                left = .binary(.add, left, try parseTerm())
            } else if token.kind == .minus {
                index += 1
                left = .binary(.subtract, left, try parseTerm())
            } else {
                break
            }
        }
        return left
    }

    private mutating func parseTerm() throws -> Expression {
        var left = try parseUnary()
        while let token = peek() {
            switch token.kind {
            case .star:
                index += 1
                left = .binary(.multiply, left, try parseUnary())
            case .slash:
                index += 1
                left = .binary(.divide, left, try parseUnary())
            case .number, .identifier, .lparen:
                // 隐式乘法：2x、3(x+1)、2sin(x)、(a)(b)
                left = .binary(.multiply, left, try parseUnary())
            default:
                return left
            }
        }
        return left
    }

    private mutating func parseUnary() throws -> Expression {
        guard let token = peek() else { throw MathError.unexpectedEnd }
        if token.kind == .minus {
            index += 1
            return .unary(.negate, try parseUnary())
        }
        if token.kind == .plus {
            index += 1
            return .unary(.positive, try parseUnary())
        }
        return try parsePower()
    }

    private mutating func parsePower() throws -> Expression {
        let base = try parsePostfix()
        if let token = peek(), token.kind == .caret {
            index += 1
            let exponent = try parseUnary()
            return .binary(.power, base, exponent)
        }
        return base
    }

    private mutating func parsePostfix() throws -> Expression {
        var expression = try parsePrimary()
        while let token = peek() {
            if token.kind == .bang {
                index += 1
                expression = .factorial(expression)
            } else if token.kind == .percent {
                index += 1
                expression = .percent(expression)
            } else {
                break
            }
        }
        return expression
    }

    private mutating func parsePrimary() throws -> Expression {
        guard let token = peek() else { throw MathError.unexpectedEnd }

        switch token.kind {
        case .number(let value):
            index += 1
            return .number(value)

        case .identifier(let name):
            index += 1
            if let next = peek(), next.kind == .lparen, Builtins.isFunction(name) {
                return try parseCall(name: name, at: token.position)
            }
            if Builtins.isFunction(name) {
                // 词法层把 "sinx" 拆成了 sin、x；单独的函数名必须写括号
                throw MathError.functionNeedsParentheses(name)
            }
            if let constant = Builtins.constants[name] {
                return .constant(name: name, value: constant)
            }
            return .variable(name)

        case .lparen:
            index += 1
            let inner = try parseExpression()
            guard let close = peek(), close.kind == .rparen else {
                throw MathError.missingClosingParenthesis(token.position)
            }
            index += 1
            return inner

        default:
            throw MathError.unexpectedToken(token.text, token.position)
        }
    }

    /// 当前 token 是 `(`，解析到匹配的 `)` 为止。
    private mutating func parseCall(name: String, at position: Int) throws -> Expression {
        index += 1 // 吃掉 "("
        var args: [Expression] = []
        if let close = peek(), close.kind == .rparen {
            index += 1
            return .call(name, args)
        }
        while true {
            args.append(try parseExpression())
            if let separator = peek(), separator.kind == .comma {
                index += 1
                continue
            }
            break
        }
        guard let close = peek(), close.kind == .rparen else {
            throw MathError.missingClosingParenthesis(position)
        }
        index += 1
        return .call(name, args)
    }
}
