import Foundation

// MathCalc 本地引擎离线断言测试（不依赖 SwiftUI / AppKit）
// 运行方式见 README.md：swiftc MathCalc/Core/*.swift Tests/main.swift -o .build/core-tests && .build/core-tests

var passed = 0
var failed = 0

func expect(_ condition: Bool, _ message: String, line: Int = #line) {
    if condition {
        passed += 1
    } else {
        failed += 1
        print("✗ \(message)（Tests/main.swift:\(line)）")
    }
}

func expectClose(_ input: String, vars: [String: Double] = [:], _ expected: Double, tol: Double = 1e-9, line: Int = #line) {
    do {
        let value = try MathEngine().evaluate(input, variables: vars)
        if abs(value - expected) <= tol * max(1, abs(expected)) {
            passed += 1
        } else {
            failed += 1
            print("✗ \(input) = \(value)，期望 \(expected)（Tests/main.swift:\(line)）")
        }
    } catch {
        failed += 1
        print("✗ \(input) 抛错：\(error)（Tests/main.swift:\(line)）")
    }
}

func expectError(_ input: String, vars: [String: Double] = [:], contains fragment: String? = nil, line: Int = #line) {
    do {
        let value = try MathEngine().evaluate(input, variables: vars)
        failed += 1
        print("✗ \(input) 应当报错，却得到 \(value)（Tests/main.swift:\(line)）")
    } catch let error as MathError {
        if let fragment, !error.description.contains(fragment) {
            failed += 1
            print("✗ \(input) 报错文案「\(error.description)」不含「\(fragment)」（Tests/main.swift:\(line)）")
        } else {
            passed += 1
        }
    } catch {
        passed += 1
    }
}

func expectAnalyze(_ input: String, vars: [String: String] = [:], check: (Evaluation) -> Bool, _ label: String, line: Int = #line) {
    let actual = MathEngine().analyze(input, variableValues: vars)
    if check(actual) {
        passed += 1
    } else {
        failed += 1
        print("✗ analyze(\(input)) = \(actual)，期望「\(label)」（Tests/main.swift:\(line)）")
    }
}

func expectAnalyzeValue(_ input: String, vars: [String: String] = [:], _ expected: Double, line: Int = #line) {
    let actual = MathEngine().analyze(input, variableValues: vars)
    if case .value(let v) = actual, abs(v - expected) <= 1e-9 * max(1, abs(expected)) {
        passed += 1
    } else {
        failed += 1
        print("✗ analyze(\(input), \(vars)) = \(actual)，期望 ≈ \(expected)（Tests/main.swift:\(line)）")
    }
}

// MARK: - 1. 基础运算与优先级

expectClose("1+2*3", 7)
expectClose("(1+2)*3", 9)
expectClose("10 - 2 - 3", 5)
expectClose("100 / 5 / 2", 10)
expectClose("-2^2", -4)
expectClose("(-2)^2", 4)
expectClose("2^3^2", 512)
expectClose("2^-1", 0.5)
expectClose("2^0", 1)
expectClose("0^0", 1)
expectClose("--3", 3)
expectClose("+5", 5)
expectClose("3!", 6)
expectClose("5!", 120)
expectClose("0!", 1)
expectClose("50%", 0.5)
expectClose("200 * 15%", 30)
expectClose("200 + 15%", 200.15)
expectClose("1.5e3 + 1", 1501)
expectClose(".5 + .25", 0.75)
expectClose("2e", 2 * Double(M_E))

// 隐式乘法
expectClose("2x", vars: ["x": 3], 6)
expectClose("2(3+4)", 14)
expectClose("(1+2)(3+4)", 21)
expectClose("2x^2", vars: ["x": 3], 18)
expectClose("2sin(0)", 0)
expectClose("x(x+1)", vars: ["x": 2], 6)
expectClose("1/2x", vars: ["x": 4], 2) // 左结合：(1/2)·x
expectClose("πr^2", vars: ["r": 2], 4 * Double.pi)
expectClose("2π", 2 * Double.pi)

// Unicode 符号
expectClose("3 × 4 ÷ 2 − 1", 5)
expectClose("3 ** 2", 9)
expectClose("x² + 1", vars: ["x": 3], 10)
expectClose("2¹⁰", 1024)
expectClose("x⁻¹", vars: ["x": 4], 0.25)
expectClose("（2+3）×2", 10)
expectClose("x²y", vars: ["x": 2, "y": 3], 12)

// MARK: - 2. 常量与内置函数

expectClose("sin(pi/6)", 0.5)
expectClose("cos(pi/3)", 0.5)
expectClose("tan(pi/4)", 1)
expectClose("asin(0.5)", Double.pi / 6)
expectClose("acos(0.5)", Double.pi / 3)
expectClose("atan(1)", Double.pi / 4)
expectClose("atan2(1, 1)", Double.pi / 4)
expectClose("sinh(0)", 0)
expectClose("cosh(0)", 1)
expectClose("tanh(0)", 0)
expectClose("sec(0)", 1)
expectClose("csc(pi/2)", 1)
expectClose("cot(pi/4)", 1)
expectClose("ln(e)", 1)
expectClose("ln(e^2)", 2)
expectClose("log(e)", 1)
expectClose("log(2, 8)", 3)
expectClose("log(9, 3)", 0.5)
expectClose("log(8, 2)", 1.0 / 3)
expectClose("lg(1000)", 3)
expectClose("log10(100)", 2)
expectClose("log2(8)", 3)
expectClose("exp(1)", Double(M_E))
expectClose("pow(2, 10)", 1024)
expectClose("sqrt(144)", 12)
expectClose("cbrt(27)", 3)
expectClose("cbrt(-8)", -2)
expectClose("root(32, 5)", 2)
expectClose("root(-32, 5)", -2)
expectClose("abs(-3)", 3)
expectClose("floor(2.7)", 2)
expectClose("ceil(2.1)", 3)
expectClose("round(2.5)", 3)
expectClose("round(-2.5)", -3)
expectClose("trunc(-2.9)", -2)
expectClose("sign(-5)", -1)
expectClose("deg(pi)", 180)
expectClose("rad(180)", Double.pi)
expectClose("min(4, 2, 9)", 2)
expectClose("max(1, 5, 3)", 5)
expectClose("mod(10, 3)", 1)
expectClose("mod(-7, 3)", -1)
expectClose("gcd(12, 18)", 6)
expectClose("lcm(4, 6)", 12)
expectClose("nCr(5, 2)", 10)
expectClose("nCr(6, 2)", 15)
expectClose("nPr(5, 2)", 20)
expectClose("nPr(5, 7)", 0)
expectClose("fact(6)", 720)

// MARK: - 2.5 标识符拆分：多字母 = 乘法，已知名字整体保留

expectClose("xy", vars: ["x": 2, "y": 3], 6)
expectClose("2xy", vars: ["x": 2, "y": 3], 12)
expectClose("xy^2", vars: ["x": 2, "y": 3], 18)
expectClose("ab + cd", vars: ["a": 1, "b": 2, "c": 3, "d": 4], 14)
expectClose("xyz", vars: ["x": 2, "y": 3, "z": 5], 30)
expectClose("xsin(x)", vars: ["x": 2], 2 * Foundation.sin(2.0))
expectClose("xsinh(x)", vars: ["x": 2], 2 * Foundation.sinh(2.0))
expectClose("xlog2(8)", vars: ["x": 2], 6)
expectClose("pix", vars: ["x": 2], 2 * Double.pi)
expectClose("taue", 2 * Double.pi * Double(M_E))
expectClose("x1 + x_1", vars: ["x1": 2, "x_1": 3], 5)
expectClose("x_1y", vars: ["x_1": 2, "y": 3], 6)
expectClose("θ + 1", vars: ["θ": 0.5], 1.5)
expectClose("C + P", vars: ["C": 1, "P": 2], 3) // 没有任何单字母函数别名，单字母都可作变量
expectError("sin", contains: "括号")
expectError("sinx", contains: "括号")
expectError("absx", contains: "括号")
expectError("C", contains: "还没有赋值")

// MARK: - 3. 错误与定义域

expectError("1/0", contains: "除以 0")
expectError("sqrt(-1)", contains: "被开方数")
expectError("(-2)^0.5", contains: "没有定义")
expectError("0^(-1)", contains: "除以 0")
expectError("ln(0)", contains: "大于 0")
expectError("lg(-1)", contains: "大于 0")
expectError("log(1, 8)", contains: "不等于 1")
expectError("log(2, 0)", contains: "大于 0")
expectError("log(-2, 8)", contains: "大于 0")
expectError("fact(-1)", contains: "非负整数")
expectError("fact(1.5)", contains: "非负整数")
expectError("asin(2)", contains: "[-1, 1]")
expectError("acos(-2)", contains: "[-1, 1]")
expectError("acosh(0.5)", contains: "[1")
expectError("atanh(1)", contains: "(-1, 1)")
expectError("sqrt(2", contains: "没有闭合")
expectError("2+", contains: "不完整")
expectError("2+*3", contains: "意外的")
expectError("1 @ 2", contains: "无法识别")
expectError("1)", contains: "意外的")
expectError("sin(1, 2)", contains: "1 个参数")
expectError("sin()", contains: "1 个参数")
expectError("min()", contains: "至少 1 个参数")
expectError("gcd(1.5, 3)", contains: "整数")
expectError("root(8, 0)", contains: "不能为 0")
expectError("root(-8, 2)", contains: "没有实")
expectError("x + 1", contains: "还没有赋值")
expectError("", contains: "请输入")

// 报错位置是 1-based 字符位
do {
    _ = try MathEngine().evaluate("1 + @")
} catch let error as MathError {
    expect(error.description.contains("第 5 个字符"), "错误位置应为第 5 个字符，实际：\(error.description)")
} catch {}

// MARK: - 4. 分析状态（界面用）

expectAnalyze("", check: { $0 == .empty }, "空输入")
expectAnalyze("   \n ", check: { $0 == .empty }, "纯空白")
expectAnalyze("x^2 + 1", check: { $0 == .needsVariables(["x"]) }, "缺变量 x")
expectAnalyze("x + y", check: { $0 == .needsVariables(["x", "y"]) }, "缺变量 x、y（按出现顺序）")
expectAnalyze("x + y", vars: ["x": "3", "y": "abc"], check: { $0 == .needsVariables(["y"]) }, "y 不是数字")
expectAnalyze("x + y", vars: ["x": " 3 ", "y": "-2.5"], check: { $0 == .value(0.5) }, "带空格与负数可解析")
expectAnalyze("x^2 + 1", vars: ["x": "3"], check: { $0 == .value(10) }, "赋值后求值")
expectAnalyzeValue("x^2 - 4x + 4", vars: ["x": "2"], 0)
expectAnalyzeValue("sin(pi/6)", 0.5)
expectAnalyze("x^2 - 5x + 6 = 0", check: {
    if case .deferred = $0 { return true }
    return false
}, "等号 → deferred")
expectAnalyze("x < 3", check: {
    if case .deferred = $0 { return true }
    return false
}, "不等号 → deferred")
expectAnalyze("2 ≠ 3", check: {
    if case .deferred = $0 { return true }
    return false
}, "≠ → deferred")
expectAnalyze("2 +", check: {
    if case .failure = $0 { return true }
    return false
}, "语法错误 → failure")
expectAnalyze("1/0", check: {
    if case .failure(let msg) = $0 { return msg.contains("除以 0") }
    return false
}, "定义域错误 → failure")
expectAnalyze("x^2 + 1", vars: ["x": ""], check: { $0 == .needsVariables(["x"]) }, "空值视为未赋值")
expectAnalyze("xy", vars: ["x": "2", "y": "3"], check: { $0 == .value(6) }, "xy 赋值后求值")
expectAnalyze("xy", vars: ["x": "2"], check: { $0 == .needsVariables(["y"]) }, "xy 只缺 y")
expectAnalyze("sinx", check: {
    if case .failure(let msg) = $0 { return msg.contains("括号") }
    return false
}, "sinx → 提示函数要加括号")

// freeVariables：按出现顺序去重；常量不出现；解析失败返回空
expect(MathEngine().freeVariables(in: "a*b + sin(c) + a") == ["a", "b", "c"], "freeVariables 顺序去重")
expect(MathEngine().freeVariables(in: "xy + z") == ["x", "y", "z"], "xy 拆成 x、y")
expect(MathEngine().freeVariables(in: "2xy") == ["x", "y"], "2xy 的自由变量是 x、y")
expect(MathEngine().freeVariables(in: "sinh(x) + log2(y) + pi + tau + phi") == ["x", "y"], "已知函数名/常量整体识别，不拆字母")
expect(MathEngine().freeVariables(in: "pi + e + x + tau + phi") == ["x"], "常量不算变量")
expect(MathEngine().freeVariables(in: "x^2 - 5x + 6 = 0").isEmpty, "含等号时无法解析，返回空")
expect(MathEngine().freeVariables(in: "2+").isEmpty, "语法错误返回空")

// MARK: - 5. 数字格式

expect(MathFormat.string(42.0) == "42", "整数格式")
expect(MathFormat.string(-0.0) == "0", "-0 归一为 0")
expect(MathFormat.string(0.1 + 0.2) == "0.3", "浮点误差收敛：0.1+0.2 → 0.3")
expect(MathFormat.string(1.0 / 3.0) == "0.333333333333", "1/3 保留 12 位有效数字")
expect(MathFormat.string(sqrt(2.0)) == "1.41421356237", "sqrt(2) 保留 12 位有效数字")
expect(MathFormat.string(1e15) == "1e+15", "大数转科学计数法")
expect(MathFormat.string(1e-10) == "1e-10", "小数转科学计数法")
expect(MathFormat.string(.infinity) == "∞", "+∞ 显示")
expect(MathFormat.string(-.infinity) == "-∞", "-∞ 显示")
expect(MathFormat.string(.nan) == "NaN", "NaN 显示")

// MARK: - 6. LaTeX 解析、精确值与笔记本工作区

func expectValue(_ lines: [String], _ expected: Double, exact: String? = nil, aiAnswers: [String?] = [], line: Int = #line) {
    let outcomes = WorkspaceEngine().evaluate(lines: lines, aiAnswers: aiAnswers)
    guard let last = outcomes.last else {
        failed += 1
        print("✗ \(lines) 没有任何结果（Tests/main.swift:\(line)）")
        return
    }
    var numeric: (Double, String?)?
    if case .value(let approx, let exactLatex) = last {
        numeric = (approx, exactLatex)
    } else if case .symbolicValue(_, let approx, let exactLatex) = last {
        numeric = (approx, exactLatex)
    }
    if let (approx, exactLatex) = numeric,
       abs(approx - expected) <= 1e-9 * max(1, abs(expected)),
       exactLatex == exact {
        passed += 1
    } else {
        failed += 1
        print("✗ \(lines) = \(last)，期望 ≈ \(expected)、exact=\(exact ?? "nil")（Tests/main.swift:\(line)）")
    }
}

func expectOutcome(_ lines: [String], _ label: String, aiAnswers: [String?] = [], line: Int = #line, check: (LineOutcome) -> Bool) {
    let outcomes = WorkspaceEngine().evaluate(lines: lines, aiAnswers: aiAnswers)
    guard let last = outcomes.last else {
        failed += 1
        print("✗ \(lines) 没有任何结果（Tests/main.swift:\(line)）")
        return
    }
    if check(last) {
        passed += 1
    } else {
        failed += 1
        print("✗ \(lines) 最后一行 = \(last)，不满足「\(label)」（Tests/main.swift:\(line)）")
    }
}

// 精确有理数
expect(Fraction.fromDecimalString("0.1") == Fraction(numerator: 1, denominator: 10), "0.1 → 1/10")
expect(Fraction.fromDecimalString("0.25") == Fraction(numerator: 1, denominator: 4), "0.25 → 1/4")
expect(Fraction.fromDecimalString("1e-2") == Fraction(numerator: 1, denominator: 100), "1e-2 → 1/100")
expect(Fraction.fromDecimalString("-0.3") == Fraction(numerator: -3, denominator: 10), "-0.3 → -3/10")
expect(Fraction.fromDecimalString("abc") == nil, "非法文本不转分数")
expect(Fraction.add(Fraction(numerator: 1, denominator: 2)!, Fraction(numerator: 1, denominator: 3)!) == Fraction(numerator: 5, denominator: 6), "1/2+1/3 = 5/6")
expect(Fraction(numerator: 1, denominator: 3)!.latex == "\\frac{1}{3}", "分数 LaTeX")
expect(Fraction(numerator: -2, denominator: 3)!.latex == "-\\frac{2}{3}", "负分数 LaTeX")
expect(Fraction.power(Fraction(numerator: 2, denominator: 3)!, 2) == Fraction(numerator: 4, denominator: 9), "(2/3)^2 = 4/9")
expect(Fraction.power(Fraction(numerator: 2, denominator: 3)!, -1) == Fraction(numerator: 3, denominator: 2), "(2/3)^-1 = 3/2")
expect(Fraction(numerator: Int64.max, denominator: 1).flatMap { Fraction.multiply($0, $0) } == nil, "溢出返回 nil 而不是错误结果")
expect(Fraction(numerator: 1, denominator: 0) == nil, "分母为 0 返回 nil")

// LA-1：LaTeX 基础语法
expectValue(["\\frac{1}{2}+\\sqrt{4}"], 2.5)
expectValue(["\\frac{1}{2}+\\frac{1}{3}"], 5.0 / 6.0, exact: "\\frac{5}{6}")
expectValue(["\\frac{1}{3}"], 1.0 / 3.0, exact: "\\frac{1}{3}")
expectValue(["\\frac{1}{2}+\\frac{1}{2}"], 1, exact: nil)
expectValue(["\\frac{1}{2}+0.25"], 0.75, exact: "\\frac{3}{4}")
expectValue(["50\\%"], 0.5, exact: "\\frac{1}{2}")
expectValue(["\\dfrac{1}{2}"], 0.5, exact: "\\frac{1}{2}")
// 紧凑分式：MathLive 按 `/` 做分式后输出的是 `\frac12`（省略花括号，TeX 标准单 token 参数）
expectValue(["\\frac12+\\frac14"], 0.75, exact: "\\frac{3}{4}")
expectValue(["\\frac1{2}+\\frac1{4}"], 0.75, exact: "\\frac{3}{4}")
expectValue(["\\frac 1 2+\\frac 1 4"], 0.75, exact: "\\frac{3}{4}")
expectValue(["\\dfrac12"], 0.5, exact: "\\frac{1}{2}")
expectValue(["\\frac\\pi2"], Double.pi / 2, exact: nil)
expectValue(["\\frac\\frac123"], 1.0 / 6.0, exact: "\\frac{1}{6}")
expectValue(["let x=1", "\\frac{x+1}2"], 1, exact: nil)
expectValue(["let x=4", "let f\\left(x\\right)=\\frac12x", "f\\left(x\\right)"], 2, exact: nil)
expectValue(["let a=\\frac34", "a"], 0.75, exact: "\\frac{3}{4}")
expectValue(["\\frac{1}{\\frac12}"], 2, exact: nil)
expectOutcome(["\\frac{1}{\\placeholder{}}"], "未填完的模板占位符不报错（等填完）") { outcome in
    outcome == .empty
}
expectOutcome(["\\sin\\left(\\placeholder{}\\right)"], "函数模板未填完不报错") { outcome in
    outcome == .empty
}
expectValue(["\\frac{1}{\\frac{1}{2}}"], 2, exact: nil)
expectValue(["\\sqrt[3]{8}"], 2)
expectValue(["\\sqrt{2+\\sqrt{4}}"], 2)
expectValue(["\\left(1+2\\right)^2"], 9)
expectValue(["2\\cdot3"], 6)
expectValue(["2^{3^{2}}"], 512)
expectValue(["-2^2"], -4)
expectValue(["5!"], 120)
expectValue(["\\left|-3\\right|"], 3)
expectValue(["|-3|"], 3)
expectValue(["\\sin\\left(\\frac{\\pi}{2}\\right)"], 1)
expectValue(["\\cos\\left(\\pi\\right)"], -1)
expectValue(["\\log_{2}\\left(8\\right)"], 3)
expectValue(["\\log_{9}\\left(3\\right)"], 0.5)
expectValue(["\\log\\left(2,8\\right)"], 3)
expectValue(["\\log\\left(9,3\\right)"], 0.5)
expectValue(["\\ln\\left(e\\right)"], 1)
expectValue(["\\pi"], Double.pi)
expectValue(["\\frac{1}{2}\\pi"], Double.pi / 2, exact: nil)
expectValue(["let x=1", "2\\left(x+1\\right)"], 4)
expectValue(["let x=4", "\\frac{1}{2}x"], 2, exact: nil)
expectValue(["let x=3", "\\frac{1}{2}x"], 1.5, exact: "\\frac{3}{2}")
expectValue(["let x=0", "\\sin x+1"], 1)
expectValue(["let x=\\frac{\\pi}{2}", "\\sin^{2}\\left(x\\right)"], 1)

// LA-2：顺序语义（上面的定义下面才可见）
expectValue(["let x=-3", "\\left|x\\right|"], 3)
expectValue(["let x=1", "2\\left(x+1\\right)"], 4)
expectOutcome(["\\left|x\\right|"], "没有 x 时 |x|（非多项式）→ needsAI 化简") { outcome in
    if case .needsAI(let hint) = outcome { return hint.hasPrefix("化简代数式") && hint.contains("x") }
    return false
}
expectOutcome(["x^2-5x+6=0"], "方程 → needsAI") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
expectOutcome(["x^2"], "未定义变量 → 本地化简为 x^{2}") { outcome in outcome == .symbolic("x^{2}") }
expectOutcome(["2+x^2"], "引用了 x 但没定义 → 本地化简") { outcome in outcome == .symbolic("x^{2} + 2") }
expectOutcome(["x^2 + 2x + 1"], "未定义变量的多项式按降幂排列") { outcome in outcome == .symbolic("x^{2} + 2x + 1") }
expectOutcome(["\\left(x+1\\right)^{2}-x^{2}"], "含未定义变量的 (x+1)^2-x^2 → 2x + 1") { outcome in outcome == .symbolic("2x + 1") }
expectOutcome(["2x + 3x"], "合并同类项（未定义变量）") { outcome in outcome == .symbolic("5x") }
expectOutcome(["\\left(x+1\\right)\\left(x-1\\right)"], "平方差展开（未定义变量）") { outcome in outcome == .symbolic("x^{2} - 1") }
expectOutcome(["x - x"], "相同项抵消（未定义变量）") { outcome in outcome == .symbolic("0") }
expectOutcome(["\\frac{1}{2}x + \\frac{1}{3}x"], "分数系数合并（未定义变量）") { outcome in outcome == .symbolic("\\frac{5}{6}x") }
expectOutcome(["\\frac{x}{2} + \\frac{x}{2}"], "常数分母合并（未定义变量）") { outcome in outcome == .symbolic("x") }
expectOutcome(["3xy + 2yx"], "多变量同类项合并") { outcome in outcome == .symbolic("5xy") }
expectOutcome(["\\frac{x^{2}-1}{x-1}"], "符号分母本地不化简 → needsAI 化简") { outcome in
    if case .needsAI(let hint) = outcome { return hint.hasPrefix("化简代数式") }
    return false
}
expectOutcome(["\\sin x"], "三角含未定义变量 → needsAI 化简") { outcome in
    if case .needsAI(let hint) = outcome { return hint.hasPrefix("化简代数式") }
    return false
}
expectOutcome(["x^{-1}"], "负指数不本地化简 → needsAI 化简") { outcome in
    if case .needsAI(let hint) = outcome { return hint.hasPrefix("化简代数式") }
    return false
}
expectOutcome(["\\sqrt{x}"], "根式含未定义变量 → needsAI 化简") { outcome in
    if case .needsAI(let hint) = outcome { return hint.hasPrefix("化简代数式") }
    return false
}

// 含已定义变量：主显示不代入的化简式，副显示代入后的数值（逻辑同精确值 / 小数近似）
expectOutcome(["let x=2", "x^2 + 2x + 1"], "有定义的变量也显示化简式 + 代入值") { outcome in
    outcome == .symbolicValue(symbolicLatex: "x^{2} + 2x + 1", approximate: 9, exactLatex: nil)
}
expectOutcome(["let x=2", "\\left(x+1\\right)^{2}-x^{2}"], "有定义也化简：(x+1)^2-x^2 → 2x+1，代入 5") { outcome in
    outcome == .symbolicValue(symbolicLatex: "2x + 1", approximate: 5, exactLatex: nil)
}
expectOutcome(["let a=3", "\\frac{1}{2}a"], "有定义的分数系数：主 \\frac{1}{2}a，副 3/2") { outcome in
    outcome == .symbolicValue(symbolicLatex: "\\frac{1}{2}a", approximate: 1.5, exactLatex: "\\frac{3}{2}")
}
expectOutcome(["let x=3", "2x + x"], "有定义合并同类项：主 3x，副 9") { outcome in
    outcome == .symbolicValue(symbolicLatex: "3x", approximate: 9, exactLatex: nil)
}
expectOutcome(["let x=0", "\\sin x + 1"], "非多项式有定义变量：退回数值结果") { outcome in
    outcome == .value(approximate: 1, exactLatex: nil)
}
expectOutcome(["let a=2", "a*x + x"], "部分变量有定义：仍显示不代入的化简式") { outcome in
    outcome == .symbolic("ax + x")
}

// LA-3：let 赋值、函数定义与调用
expectOutcome(["let a=3"], "let 变量定义行是 definition（无输出）") { outcome in
    if case .definition(let detail) = outcome { return detail == "a = 3" }
    return false
}
expectOutcome(["let f\\left(x\\right)=x^2+2x"], "let 函数定义行是 definition") { outcome in
    if case .definition(let detail) = outcome { return detail == "f(x)" }
    return false
}
expectValue(["let f\\left(x\\right)=x^2+2x", "f\\left(3\\right)"], 15)
expectValue(["let a=3", "let f\\left(x\\right)=x^2+2x", "f\\left(a\\right)"], 15)
expectValue(["let f(x)=x^2+2x", "f(3)"], 15)
expectValue(["let g(x,y)=x+y", "g(2,3)"], 5)
expectValue(["let a=3", "let b=3a+1", "b"], 10)
expectValue(["let x=3", "x"], 3, exact: nil)
expectValue(["let x=10", "let f(x)=x+1", "f(2)"], 3)          // 参数遮蔽外层同名变量
expectValue(["let a=10", "let f(x)=a*x", "f(2)"], 20)           // 函数体可见外层的 a
expectOutcome(["let f(x)=x+y"], "函数体引用未定义变量 y") { $0 == .undefined(["y"]) }
expectOutcome(["let f(x)=x+y", "f(1)"], "定义失败不写入环境 → f(1) 按符号 f 化简") { $0 == .symbolic("f") }
expectOutcome(["let f\\left(x\\right)=x^2", "f\\left(3\\right)"], "函数可调用") { $0 == .value(approximate: 9, exactLatex: nil) }
expectOutcome(["f\\left(3\\right)"], "删掉定义后重算 → 3f（符号化简）") { $0 == .symbolic("3f") }
expectOutcome(["let x=2", "let f(x)=x^2", "let x=5", "f(x)"], "重定义 x 后 f(x) 按新 x 求值") { $0 == .value(approximate: 25, exactLatex: nil) }

// LA-4：下标变量与精确值带入环境
expectValue(["let x_1=2", "x_1+1"], 3)
expectValue(["let x_{1}=2", "x_{1}\\cdot3"], 6)
expectValue(["let a=\\frac{1}{3}", "a+\\frac{1}{3}"], 2.0 / 3.0, exact: "\\frac{2}{3}")
expectValue(["let a=\\sqrt{2}", "a+1"], 2.414213562373095, exact: nil)

// LA-5：本地不处理 → 交给 AI；未知命令 → failure
expectOutcome(["x^2-5x+6=0"], "方程 → needsAI") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
expectOutcome(["x<3"], "不等式 → needsAI") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
expectOutcome(["\\begin{cases}x+y=3\\\\x-y=1\\end{cases}"], "联立方程组 → needsAI（联立）") { outcome in
    if case .needsAI(let hint) = outcome { return hint.contains("联立") }
    return false
}
expectOutcome(["\\begin{cases} x^2 + y^2 = 5 \\\\ x - y = 1 \\end{cases}"], "带空白的联立式也识别") { outcome in
    if case .needsAI(let hint) = outcome { return hint.contains("联立") }
    return false
}
expectOutcome(["\\begin{cases}x=1\\end{cases}"], "单条 cases 也按联立交给 AI") { outcome in
    if case .needsAI(let hint) = outcome { return hint.contains("联立") }
    return false
}
expectOutcome(["\\frac{1}{2}=\\frac{2}{4}"], "等式恒等 → needsAI") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
expectOutcome(["求 x 的导数"], "自然语言 → needsAI") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
expectOutcome(["\\lim_{x\\to 0}\\frac{\\sin x}{x}"], "\\lim → needsAI") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
expectOutcome(["f'(x)"], "导数撇号 → needsAI") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
expectOutcome(["\\int_0^1 x^2 dx"], "\\int → needsAI") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
expectOutcome(["\\unknowncmd{2}"], "未知命令 → failure") { outcome in
    if case .failure(let message) = outcome { return message.contains("未知命令") }
    return false
}
expectOutcome(["let \\sin=3"], "内置函数名不能重定义") { outcome in
    if case .failure(let message) = outcome { return message.contains("内置名字") }
    return false
}
expectOutcome(["let \\pi=3"], "内置常量名不能重定义") { outcome in
    if case .failure(let message) = outcome { return message.contains("内置名字") }
    return false
}
expectOutcome(["let x=0", "\\frac{1}{x}"], "除以 0 → failure") { outcome in
    if case .failure(let message) = outcome { return message.contains("除以 0") }
    return false
}
expectOutcome(["a="], "等号右边为空 → failure") { outcome in
    if case .failure(let message) = outcome { return message.contains("等号两边") }
    return false
}
expectOutcome(["\\frac{1}{x"], "未闭合花括号 → failure") { outcome in
    if case .failure = outcome { return true }
    return false
}

// LA-5b：let 语义（= 不再隐式赋值；冒号 / meet 约束定义；AI 回填）
expectOutcome(["let x = 2\\cdot9+4", "x"], "let 赋值可被下面引用（主显示 x，副显示 22）") { $0 == .symbolicValue(symbolicLatex: "x", approximate: 22, exactLatex: nil) }
expectOutcome(["x = 2\\cdot9+4"], "普通 = 是方程，交给 AI") { outcome in
    if case .needsAI(let hint) = outcome { return hint.contains("let") }
    return false
}
expectOutcome(["f(x) = x^2", "f(3)"], "普通 f(x)=… 不再是函数定义 → 3f") { $0 == .symbolic("3f") }
expectOutcome(["x = 3"], "普通 x=3 不赋值") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
// 非法左端
for bad in ["let 2x = 3", "let f(2x) = x", "let f'(x) = x", "let 3f(x) = x", "let f(f(x)) = x"] {
    expectOutcome([bad], "非法 let 左端：\(bad)") { outcome in
        if case .failure(let message) = outcome {
            return message.contains("let 左边") || message.contains("不合法")
        }
        return false
    }
}
// let 只能出现在行首
expectOutcome(["x + let"], "行中 let → 违规") { outcome in
    if case .failure(let message) = outcome { return message.contains("行首") }
    return false
}
expectOutcome(["let x = let"], "右边再写 let → 违规") { outcome in
    if case .failure(let message) = outcome { return message.contains("行首") }
    return false
}
expectOutcome(["let"], "只有 let → 空") { $0 == .empty }
expectOutcome(["let "], "let + 空白 → 空") { $0 == .empty }
expectOutcome(["let x"], "let 后无 = 或约束 → failure") { outcome in
    if case .failure(let message) = outcome { return message.contains("let 写法") || message.contains("let") }
    return false
}
// 函数定义 / 多参数 / 内部调用
expectValue(["let f(t)=t^2", "f(4)"], 16)
expectValue(["let g(x)=x+1", "let f(x)=2g(x)", "f(3)"], 8)
expectValue(["let f(x)=x^2", "let g(x)=f(x)+1", "g(3)"], 10)
expectOutcome(["let f() = 1"], "f() 没有参数不合法") { outcome in
    if case .failure(let message) = outcome { return message.contains("至少") }
    return false
}
expectOutcome(["let f(x,x) = x"], "参数重复 → failure") { outcome in
    if case .failure(let message) = outcome { return message.contains("重复") }
    return false
}
expectOutcome(["let a = "], "let 等号右边为空 → failure") { outcome in
    if case .failure(let message) = outcome { return message.contains("缺少内容") }
    return false
}
expectOutcome(["let x = y = 3"], "let 右边含等号 → failure") { outcome in
    if case .failure(let message) = outcome { return message.contains("计算式") }
    return false
}

// AI 回填：let 右边复杂计算（导数 / 积分）
let aiDerivative: [String?] = ["2x", nil]
expectValue(["let f(x) = \\frac{\\mathrm{d}}{\\mathrm{d}x}\\left(x^{2}\\right)", "f(3)"], 6, aiAnswers: aiDerivative)
expectOutcome(["let f(x) = \\frac{\\mathrm{d}}{\\mathrm{d}x}\\left(x^{2}\\right)"], "导数 let 行先提示 AI") { outcome in
    if case .needsAI(let hint) = outcome { return hint.contains("求导") }
    return false
}
expectOutcome(["let f(x) = \\frac{\\mathrm{d}}{\\mathrm{d}x}\\left(x^{2}\\right)"], "AI 返回 f(x)=2x 可绑定", aiAnswers: ["f(x) = 2x"]) { outcome in
    if case .definition(let detail) = outcome { return detail == "f(x)" }
    return false
}
let aiFunctionAnswer: [String?] = ["f(x) = 2x", nil]
expectValue(["let f(x) = \\frac{\\mathrm{d}}{\\mathrm{d}x}\\left(x^{2}\\right)", "f(4)"], 8, aiAnswers: aiFunctionAnswer)
let aiIntegral: [String?] = ["x = \\frac{1}{3}", nil]
expectValue(["let x = \\int_0^1 x^2 dx", "x"], 1.0 / 3.0, exact: "\\frac{1}{3}", aiAnswers: aiIntegral)
let aiIntegralBare: [String?] = ["\\frac{1}{3}", nil]
expectValue(["let x = \\int_0^1 t^2 dt", "x"], 1.0 / 3.0, exact: "\\frac{1}{3}", aiAnswers: aiIntegralBare)
expectOutcome(["let x = \\int_0^1 t^2 dt"], "AI 答案无法用于定义 → unbound（答案照常显示）", aiAnswers: ["\\text{无解}"]) { outcome in
    if case .unbound(let message) = outcome {
        return message.contains("未绑定") || message.contains("不是单一数值")
    }
    return false
}
expectOutcome(["let x = \\int_0^1 t^2 dt"], "AI 多解不可绑定为变量", aiAnswers: ["x = \\pm 2"]) { outcome in
    if case .unbound(let message) = outcome { return message.contains("单一数值") || message.contains("未绑定") }
    return false
}

// 冒号 / meet 约束形式
expectOutcome(["let x: x^2 = 4"], "冒号形式先交给 AI") { outcome in
    if case .needsAI(let hint) = outcome { return hint.contains("求解 x") }
    return false
}
expectOutcome(["let f(x) meet f(2x)=1"], "meet 形式先交给 AI") { outcome in
    if case .needsAI(let hint) = outcome { return hint.contains("f(x)") }
    return false
}
expectOutcome(["let x meet x + 2 = 5"], "meet 等价于冒号") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
let aiConstraint: [String?] = ["x = 3", nil]
expectValue(["let x: x + 2 = 5", "x + 1"], 4, aiAnswers: aiConstraint)
let aiConstraintMeet: [String?] = ["x = 3", nil]
expectValue(["let x meet x + 2 = 5", "x * 2"], 6, aiAnswers: aiConstraintMeet)
let aiFunctional: [String?] = ["f(x) = 1", nil]
expectValue(["let f(x) meet f(2x)=1", "f(5)"], 1, aiAnswers: aiFunctional)
let aiFunctionalColon: [String?] = ["f(t) = t^2", nil]
expectValue(["let f(t): f(2t)=4t^2", "f(3)"], 9, aiAnswers: aiFunctionalColon)
expectOutcome(["let x: x^2 = 4", "x"], "多解不绑定（下面 x 按符号化简）", aiAnswers: ["x = \\pm 2", nil]) { $0 == .symbolic("x") }
expectOutcome(["let x: x^2 = 4"], "多解 → unbound 提示（不标红错误）", aiAnswers: ["x = \\pm 2"]) { outcome in
    if case .unbound(let message) = outcome { return message.contains("单一数值") || message.contains("未绑定") }
    return false
}
expectOutcome(["let f(x) meet f(2x)=1"], "AI 答案左端对不上时不绑定", aiAnswers: ["g(x) = 1"]) { outcome in
    if case .unbound(let message) = outcome { return message.contains("未绑定") || message.contains("不宜") }
    return false
}
expectOutcome(["let f(x) meet f(2x)=1"], "AI 函数答案给裸表达式也可绑定", aiAnswers: ["1"]) { outcome in
    if case .definition(let detail) = outcome { return detail == "f(x)" }
    return false
}
expectOutcome(["let 2x: 2x = 4"], "冒号形式同样要求合法左端") { outcome in
    if case .failure(let message) = outcome { return message.contains("let 左边") || message.contains("不合法") }
    return false
}
expectOutcome(["let x: 2 + 2"], "冒号后可含任意条件文本（交给 AI）") { outcome in
    if case .needsAI = outcome { return true }
    return false
}
expectOutcome(["let x: "], "冒号后为空 → failure") { outcome in
    if case .failure(let message) = outcome { return message.contains("缺少") }
    return false
}
expectOutcome(["let f(x) meet "], "meet 后为空 → failure") { outcome in
    if case .failure(let message) = outcome { return message.contains("缺少") }
    return false
}

// LA-6：MathFormat.latex
expect(MathFormat.latex(1e15) == "1\\times 10^{15}", "科学计数法 LaTeX（大数）")
expect(MathFormat.latex(1e-10) == "1\\times 10^{-10}", "科学计数法 LaTeX（小数）")
expect(MathFormat.latex(-42) == "-42", "整数 LaTeX")
expect(MathFormat.latex(.infinity) == "+\\infty", "+∞ LaTeX")

// MARK: - 汇总


// MARK: - 函数面板 / 大型运算面板目录
let allTools = ToolCatalog.allFunctionTools
let covered = Set(allTools.flatMap(\.covers))
let builtinNames = Set(Builtins.functions.keys)
expect(covered == builtinNames, "函数面板覆盖全部内置函数（缺 \(builtinNames.subtracting(covered).sorted())，多 \(covered.subtracting(builtinNames).sorted())）")
expect(Set(allTools.map(\.label)).count == allTools.count, "函数面板按钮名不重复")
for tool in allTools {
    expect(tool.placeholderCount == tool.arguments.count, "模板 \(tool.insertLatex) 占位符数 = 参数数")
    let filled = tool.filled()
    expect(!filled.contains("#?"), "模板 \(tool.label) 填满后无残留 #?")
    let outcome = WorkspaceEngine().evaluate(lines: [filled])[0]
    if case .value = outcome {
        // 通过
    } else {
        expect(false, "函数模板 \(tool.label) 填入 \(tool.arguments) → \(outcome)，期望可求值")
    }
}
for op in ToolCatalog.bigOperations + ToolCatalog.aiOperations {
    let outcome = WorkspaceEngine().evaluate(lines: [op.sample])[0]
    if case .needsAI = outcome {
        // 通过
    } else {
        expect(false, "大运算 / AI 运算 \(op.title) 样例应交给 AI，实际 \(outcome)")
    }
    expect(op.insertLatex.contains("#?"), "运算模板 \(op.title) 含占位符")
}
// operatorname / 导数记法
expectValue([#"\operatorname{fact}(5)"#], 120)
expectValue([#"\operatorname{nCr}\left(5, 2\right)"#], 10)
expectValue([#"\operatorname{pow}\left(2, 3\right)"#], 8)
expectOutcome([#"\frac{\mathrm{d}}{\mathrm{d}x}\left(x^{2}\right)"#], "导数记法交给 AI") { outcome in
    if case .needsAI(let hint) = outcome { return hint.contains("求导") }
    return false
}

print("MathCalc Core 测试：\(passed) 通过，\(failed) 失败")
exit(failed == 0 ? 0 : 1)

