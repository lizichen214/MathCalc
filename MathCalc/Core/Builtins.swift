import Foundation

/// 常量与内置函数表。函数实现里自带定义域检查，失败一律抛 `MathError`。
public enum Builtins {
    public static let constants: [String: Double] = [
        "pi": .pi,
        "e": M_E,
        "tau": 2 * .pi,
        "phi": (1 + 5.0.squareRoot()) / 2
    ]

    public struct Function {
        public let name: String
        public let minArgs: Int
        public let maxArgs: Int?
        /// 给报错用的参数个数描述，如 "1"、"1~2"、"至少 1"
        public let arityText: String
        public let apply: ([Double]) throws -> Double
    }

    // MARK: - 共享数值工具（Evaluator 也用）

    public static func power(_ base: Double, _ exponent: Double) throws -> Double {
        if base == 0 && exponent < 0 { throw MathError.divisionByZero }
        if base == 0 && exponent == 0 { return 1 }
        if base < 0 && exponent != exponent.rounded() {
            throw MathError.domainError("负数 \(MathFormat.string(base)) 的 \(MathFormat.string(exponent)) 次方在实数范围内没有定义")
        }
        let result = Foundation.pow(base, exponent)
        if result.isNaN {
            throw MathError.domainError("\(MathFormat.string(base)) ^ \(MathFormat.string(exponent)) 在实数范围内没有定义")
        }
        if result.isInfinite { throw MathError.overflow }
        return result
    }

    public static func factorial(_ x: Double) throws -> Double {
        guard x >= 0, x == x.rounded() else {
            throw MathError.domainError("阶乘只对非负整数有定义（得到 \(MathFormat.string(x))）")
        }
        guard x <= 170 else { throw MathError.overflow }
        var result = 1.0
        var i = 2.0
        while i <= x {
            result *= i
            i += 1
        }
        return result
    }

    internal static func checked(_ value: Double, _ label: @autoclosure () -> String) throws -> Double {
        if value.isNaN { throw MathError.domainError("\(label()) 在实数范围内没有定义") }
        if value.isInfinite { throw MathError.overflow }
        return value
    }

    // MARK: - 函数表

    public static let functions: [String: Function] = {
        var table: [String: Function] = [:]

        func add(_ name: String, minArgs: Int, maxArgs: Int?, _ body: @escaping ([Double]) throws -> Double) {
            let arity: String
            if let maxArgs {
                arity = minArgs == maxArgs ? "\(minArgs)" : "\(minArgs)~\(maxArgs)"
            } else {
                arity = "至少 \(minArgs)"
            }
            table[name] = Function(name: name, minArgs: minArgs, maxArgs: maxArgs, arityText: arity, apply: body)
        }
        func unary(_ name: String, _ body: @escaping (Double) throws -> Double) {
            add(name, minArgs: 1, maxArgs: 1) { args in try body(args[0]) }
        }
        func binary(_ name: String, _ body: @escaping (Double, Double) throws -> Double) {
            add(name, minArgs: 2, maxArgs: 2) { args in try body(args[0], args[1]) }
        }

        // 三角与双曲
        unary("sin") { try checked(Foundation.sin($0), "sin(\(MathFormat.string($0)))") }
        unary("cos") { try checked(Foundation.cos($0), "cos(\(MathFormat.string($0)))") }
        unary("tan") { try checked(Foundation.tan($0), "tan(\(MathFormat.string($0)))") }
        unary("cot") { x in
            let s = Foundation.sin(x)
            if abs(s) < 1e-300 { throw MathError.divisionByZero }
            return try checked(Foundation.cos(x) / s, "cot(\(MathFormat.string(x)))")
        }
        unary("sec") { x in
            let c = Foundation.cos(x)
            if c == 0 { throw MathError.divisionByZero }
            return try checked(1 / c, "sec(\(MathFormat.string(x)))")
        }
        unary("csc") { x in
            let s = Foundation.sin(x)
            if s == 0 { throw MathError.divisionByZero }
            return try checked(1 / s, "csc(\(MathFormat.string(x)))")
        }
        let arcsin: (Double) throws -> Double = { x in
            guard x >= -1, x <= 1 else { throw MathError.domainError("arcsin 的定义域是 [-1, 1]（得到 \(MathFormat.string(x))）") }
            return Foundation.asin(x)
        }
        let arccos: (Double) throws -> Double = { x in
            guard x >= -1, x <= 1 else { throw MathError.domainError("arccos 的定义域是 [-1, 1]（得到 \(MathFormat.string(x))）") }
            return Foundation.acos(x)
        }
        unary("asin", arcsin)
        unary("arcsin", arcsin)
        unary("acos", arccos)
        unary("arccos", arccos)
        unary("atan") { Foundation.atan($0) }
        unary("arctan") { Foundation.atan($0) }
        binary("atan2") { y, x in Foundation.atan2(y, x) }
        unary("sinh") { try checked(Foundation.sinh($0), "sinh(\(MathFormat.string($0)))") }
        unary("cosh") { try checked(Foundation.cosh($0), "cosh(\(MathFormat.string($0)))") }
        unary("tanh") { Foundation.tanh($0) }
        unary("asinh") { Foundation.asinh($0) }
        unary("acosh") { x in
            guard x >= 1 else { throw MathError.domainError("arcosh 的定义域是 [1, +∞)（得到 \(MathFormat.string(x))）") }
            return Foundation.acosh(x)
        }
        unary("atanh") { x in
            guard x > -1, x < 1 else { throw MathError.domainError("artanh 的定义域是 (-1, 1)（得到 \(MathFormat.string(x))）") }
            return Foundation.atanh(x)
        }

        // 对数与指数
        let naturalLog: (Double) throws -> Double = { x in
            guard x > 0 else { throw MathError.domainError("对数的真数必须大于 0（得到 \(MathFormat.string(x))）") }
            return Foundation.log(x)
        }
        unary("ln", naturalLog)
        unary("log", naturalLog)
        add("log", minArgs: 1, maxArgs: 2) { args in
            if args.count == 1 { return try naturalLog(args[0]) }
            // 两个参数时前面的数是底数：log(9, 3) = log_9(3) = 1/2（与 \log_{9}(3) 一致）
            let b = args[0], x = args[1]
            guard x > 0 else { throw MathError.domainError("对数的真数必须大于 0（得到 \(MathFormat.string(x))）") }
            guard b > 0, b != 1 else { throw MathError.domainError("对数的底必须大于 0 且不等于 1（得到 \(MathFormat.string(b))）") }
            return Foundation.log(x) / Foundation.log(b)
        }
        unary("lg") { x in
            guard x > 0 else { throw MathError.domainError("常用对数的真数必须大于 0（得到 \(MathFormat.string(x))）") }
            return Foundation.log10(x)
        }
        unary("log10") { x in
            guard x > 0 else { throw MathError.domainError("常用对数的真数必须大于 0（得到 \(MathFormat.string(x))）") }
            return Foundation.log10(x)
        }
        unary("log2") { x in
            guard x > 0 else { throw MathError.domainError("以 2 为底的对数真数必须大于 0（得到 \(MathFormat.string(x))）") }
            return Foundation.log2(x)
        }
        unary("exp") { try checked(Foundation.exp($0), "exp(\(MathFormat.string($0)))") }
        binary("pow") { base, exponent in try power(base, exponent) }

        // 根式
        unary("sqrt") { x in
            guard x >= 0 else { throw MathError.domainError("√ 的被开方数不能为负（得到 \(MathFormat.string(x))）") }
            return Foundation.sqrt(x)
        }
        unary("cbrt") { Foundation.cbrt($0) }
        binary("root") { x, n in
            guard n != 0 else { throw MathError.domainError("开方次数不能为 0") }
            if x < 0 {
                guard n == n.rounded() && abs(n.truncatingRemainder(dividingBy: 2)) == 1 else {
                    throw MathError.domainError("负数 \(MathFormat.string(x)) 没有实的 \(MathFormat.string(n)) 次方根")
                }
                return -Foundation.pow(-x, 1 / n)
            }
            return try checked(Foundation.pow(x, 1 / n), "root(\(MathFormat.string(x)), \(MathFormat.string(n)))")
        }

        // 取整与符号
        unary("abs") { Foundation.fabs($0) }
        unary("floor") { Foundation.floor($0) }
        unary("ceil") { Foundation.ceil($0) }
        unary("round") { Foundation.round($0) }
        unary("trunc") { Foundation.trunc($0) }
        unary("sign") { $0 > 0 ? 1 : ($0 < 0 ? -1 : 0) }
        unary("deg") { $0 * 180 / .pi }
        unary("rad") { $0 * .pi / 180 }

        // 最值（可变参数）
        add("min", minArgs: 1, maxArgs: nil) { args in args.min()! }
        add("max", minArgs: 1, maxArgs: nil) { args in args.max()! }

        // 整除、组合、阶乘
        binary("mod") { a, b in
            if b == 0 { throw MathError.divisionByZero }
            return Foundation.fmod(a, b)
        }
        binary("gcd") { a, b in
            guard a == a.rounded(), b == b.rounded() else {
                throw MathError.domainError("gcd 只接受整数（得到 \(MathFormat.string(a))、\(MathFormat.string(b))）")
            }
            var x = abs(a), y = abs(b)
            while y != 0 {
                let t = Foundation.fmod(x, y)
                x = y
                y = t
            }
            return x
        }
        binary("lcm") { a, b in
            guard a == a.rounded(), b == b.rounded() else {
                throw MathError.domainError("lcm 只接受整数（得到 \(MathFormat.string(a))、\(MathFormat.string(b))）")
            }
            let x = abs(a), y = abs(b)
            if x == 0 || y == 0 { return 0 }
            var p = x, q = y
            while q != 0 {
                let t = Foundation.fmod(p, q)
                p = q
                q = t
            }
            return try checked(x / p * y, "lcm(\(MathFormat.string(a)), \(MathFormat.string(b)))")
        }
        unary("fact") { try factorial($0) }
        // 注意：不提供单字母函数别名（如 C、P），保证所有单字母都能当变量用；组合数用 nCr / nPr
        binary("nCr") { n, r in try combination(n, r) }
        binary("nPr") { n, r in try permutation(n, r) }

        return table
    }()

    public static func isFunction(_ name: String) -> Bool {
        functions[name] != nil
    }

    private static func integerArgument(_ x: Double, _ label: String) throws -> Int {
        guard x >= 0, x == x.rounded(), x <= 1e6 else {
            throw MathError.domainError("\(label) 只接受非负整数（得到 \(MathFormat.string(x))）")
        }
        return Int(x)
    }

    private static func combination(_ n: Double, _ r: Double) throws -> Double {
        let nn = try integerArgument(n, "组合数的 n")
        let rr = try integerArgument(r, "组合数的 r")
        if rr > nn { return 0 }
        let k = min(rr, nn - rr)
        var result = 1.0
        if k == 0 { return 1 }
        for i in 1...k {
            result = result * Double(nn - k + i) / Double(i)
            if result.isInfinite { throw MathError.overflow }
        }
        return result
    }

    private static func permutation(_ n: Double, _ r: Double) throws -> Double {
        let nn = try integerArgument(n, "排列数的 n")
        let rr = try integerArgument(r, "排列数的 r")
        if rr > nn { return 0 }
        var result = 1.0
        if rr == 0 { return 1 }
        for i in 0..<rr {
            result *= Double(nn - i)
            if result.isInfinite { throw MathError.overflow }
        }
        return result
    }
}
