import Foundation

/// 函数面板 / 大型运算面板的目录数据（纯数据、无 UI 依赖，便于与 `Builtins.functions` 做覆盖断言）。
public struct FunctionTool: Identifiable, Equatable {
    public let id: String
    /// 面板按钮文字
    public let label: String
    /// 点击后插入 MathLive 的模板；`#?` 是光标占位符
    public let insertLatex: String
    /// 悬停说明
    public let tip: String
    /// 对应 `Builtins.functions` 里的名字（别名合并到同一按钮）
    public let covers: [String]
    /// 测试 / 示例用：按顺序填入 `#?` 的参数（调用参数个数 = 占位符个数）
    public let arguments: [String]

    public init(
        label: String,
        insertLatex: String,
        tip: String,
        covers: [String] = [],
        arguments: [String] = []
    ) {
        self.id = label
        self.label = label
        self.insertLatex = insertLatex
        self.tip = tip
        self.covers = covers
        self.arguments = arguments
    }

    /// 把模板里的 `#?` 依次替换为给定参数（供离线断言模板能算）。
    public func filled(_ args: [String]? = nil) -> String {
        var result = insertLatex
        for argument in args ?? arguments {
            guard let range = result.range(of: "#?") else { break }
            result.replaceSubrange(range, with: argument)
        }
        return result
    }

    public var placeholderCount: Int {
        insertLatex.components(separatedBy: "#?").count - 1
    }
}

public struct FunctionCategory: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let tools: [FunctionTool]

    public init(title: String, tools: [FunctionTool]) {
        self.id = title
        self.title = title
        self.tools = tools
    }
}

/// 大型运算（本地解析后引导给 AI）或常用 AI 运算的面板条目。
public struct OperationTool: Identifiable, Equatable {
    public let id: String
    public let title: String
    /// 卡片上的符号（如 ∫、∑、lim、=）
    public let symbol: String
    public let insertLatex: String
    public let tip: String
    /// 测试用：填好内容的完整写法，必须被本地判成「交给 AI」
    public let sample: String

    public init(title: String, symbol: String, insertLatex: String, tip: String, sample: String) {
        self.id = title
        self.title = title
        self.symbol = symbol
        self.insertLatex = insertLatex
        self.tip = tip
        self.sample = sample
    }
}

public enum ToolCatalog {
    public static let functionCategories: [FunctionCategory] = [
        FunctionCategory(title: "三角", tools: [
            FunctionTool(label: "sin", insertLatex: #"\sin\left(#?\right)"#, tip: "sin(x) 正弦", covers: ["sin"], arguments: ["0"]),
            FunctionTool(label: "cos", insertLatex: #"\cos\left(#?\right)"#, tip: "cos(x) 余弦", covers: ["cos"], arguments: ["0"]),
            FunctionTool(label: "tan", insertLatex: #"\tan\left(#?\right)"#, tip: "tan(x) 正切", covers: ["tan"], arguments: ["0"]),
            FunctionTool(label: "cot", insertLatex: #"\cot\left(#?\right)"#, tip: "cot(x) 余切", covers: ["cot"], arguments: [#"\frac{\pi}{4}"#]),
            FunctionTool(label: "sec", insertLatex: #"\sec\left(#?\right)"#, tip: "sec(x) 正割", covers: ["sec"], arguments: ["0"]),
            FunctionTool(label: "csc", insertLatex: #"\csc\left(#?\right)"#, tip: "csc(x) 余割", covers: ["csc"], arguments: [#"\frac{\pi}{2}"#])
        ]),
        FunctionCategory(title: "反三角", tools: [
            FunctionTool(label: "arcsin", insertLatex: #"\arcsin\left(#?\right)"#, tip: "arcsin(x) 反正弦（别名 asin）", covers: ["asin", "arcsin"], arguments: ["0"]),
            FunctionTool(label: "arccos", insertLatex: #"\arccos\left(#?\right)"#, tip: "arccos(x) 反余弦（别名 acos）", covers: ["acos", "arccos"], arguments: ["1"]),
            FunctionTool(label: "arctan", insertLatex: #"\arctan\left(#?\right)"#, tip: "arctan(x) 反正切（别名 atan）", covers: ["atan", "arctan"], arguments: ["0"]),
            FunctionTool(label: "atan2", insertLatex: #"\operatorname{atan2}\left(#?, #?\right)"#, tip: "atan2(y, x) 四象限反正切", covers: ["atan2"], arguments: ["1", "1"])
        ]),
        FunctionCategory(title: "双曲", tools: [
            FunctionTool(label: "sinh", insertLatex: #"\sinh\left(#?\right)"#, tip: "sinh(x) 双曲正弦", covers: ["sinh"], arguments: ["0"]),
            FunctionTool(label: "cosh", insertLatex: #"\cosh\left(#?\right)"#, tip: "cosh(x) 双曲余弦", covers: ["cosh"], arguments: ["0"]),
            FunctionTool(label: "tanh", insertLatex: #"\tanh\left(#?\right)"#, tip: "tanh(x) 双曲正切", covers: ["tanh"], arguments: ["0"]),
            FunctionTool(label: "asinh", insertLatex: #"\operatorname{asinh}\left(#?\right)"#, tip: "asinh(x) 反双曲正弦", covers: ["asinh"], arguments: ["0"]),
            FunctionTool(label: "acosh", insertLatex: #"\operatorname{acosh}\left(#?\right)"#, tip: "acosh(x) 反双曲余弦", covers: ["acosh"], arguments: ["1"]),
            FunctionTool(label: "atanh", insertLatex: #"\operatorname{atanh}\left(#?\right)"#, tip: "atanh(x) 反双曲正切", covers: ["atanh"], arguments: ["0"])
        ]),
        FunctionCategory(title: "对数与指数", tools: [
            FunctionTool(label: "ln", insertLatex: #"\ln\left(#?\right)"#, tip: "ln(x) 自然对数", covers: ["ln"], arguments: ["1"]),
            FunctionTool(label: "log", insertLatex: #"\log\left(#?\right)"#, tip: "log(x) 自然对数；log(底数, 真数) 指定底数，如 log(9, 3) = 1/2（同 \\log_{9}(3)）", covers: ["log"], arguments: ["1"]),
            FunctionTool(label: "log₂", insertLatex: #"\log_{2}\left(#?\right)"#, tip: "log2(x) 以 2 为底的对数", covers: ["log2"], arguments: ["8"]),
            FunctionTool(label: "lg", insertLatex: #"\lg\left(#?\right)"#, tip: "lg(x) / log10(x) 常用对数（以 10 为底）", covers: ["lg", "log10"], arguments: ["10"]),
            FunctionTool(label: "exp", insertLatex: #"\exp\left(#?\right)"#, tip: "exp(x) 指数函数 e^x", covers: ["exp"], arguments: ["0"]),
            FunctionTool(label: "pow", insertLatex: #"\operatorname{pow}\left(#?, #?\right)"#, tip: "pow(x, y) = xʸ（也可直接写 x^y）", covers: ["pow"], arguments: ["2", "3"])
        ]),
        FunctionCategory(title: "根式", tools: [
            FunctionTool(label: "√", insertLatex: #"\sqrt{#?}"#, tip: "sqrt(x) 平方根", covers: ["sqrt"], arguments: ["4"]),
            FunctionTool(label: "∛", insertLatex: #"\sqrt[3]{#?}"#, tip: "cbrt(x) 立方根（显示为 \\sqrt[3]{x}）", covers: ["cbrt"], arguments: ["8"]),
            FunctionTool(label: "ⁿ√", insertLatex: #"\sqrt[#?]{#?}"#, tip: "root(x, n) = x 的 n 次方根（显示为 \\sqrt[n]{x}）", covers: ["root"], arguments: ["3", "27"])
        ]),
        FunctionCategory(title: "取整与符号", tools: [
            FunctionTool(label: "|x|", insertLatex: #"\left|#?\right|"#, tip: "abs(x) 绝对值", covers: ["abs"], arguments: ["-3"]),
            FunctionTool(label: "floor", insertLatex: #"\operatorname{floor}\left(#?\right)"#, tip: "floor(x) 向下取整", covers: ["floor"], arguments: ["2.5"]),
            FunctionTool(label: "ceil", insertLatex: #"\operatorname{ceil}\left(#?\right)"#, tip: "ceil(x) 向上取整", covers: ["ceil"], arguments: ["2.5"]),
            FunctionTool(label: "round", insertLatex: #"\operatorname{round}\left(#?\right)"#, tip: "round(x) 四舍五入", covers: ["round"], arguments: ["2.5"]),
            FunctionTool(label: "trunc", insertLatex: #"\operatorname{trunc}\left(#?\right)"#, tip: "trunc(x) 截断小数", covers: ["trunc"], arguments: ["-2.7"]),
            FunctionTool(label: "sign", insertLatex: #"\operatorname{sign}\left(#?\right)"#, tip: "sign(x) 符号函数", covers: ["sign"], arguments: ["-2"]),
            FunctionTool(label: "deg", insertLatex: #"\operatorname{deg}\left(#?\right)"#, tip: "deg(x) 弧度 → 角度", covers: ["deg"], arguments: [#"\pi"#]),
            FunctionTool(label: "rad", insertLatex: #"\operatorname{rad}\left(#?\right)"#, tip: "rad(x) 角度 → 弧度", covers: ["rad"], arguments: ["180"])
        ]),
        FunctionCategory(title: "最值", tools: [
            FunctionTool(label: "min", insertLatex: #"\min\left(#?, #?\right)"#, tip: "min(a, b, …) 最小值（可接多个参数）", covers: ["min"], arguments: ["2", "3"]),
            FunctionTool(label: "max", insertLatex: #"\max\left(#?, #?\right)"#, tip: "max(a, b, …) 最大值（可接多个参数）", covers: ["max"], arguments: ["2", "3"])
        ]),
        FunctionCategory(title: "数论与组合", tools: [
            FunctionTool(label: "mod", insertLatex: #"\operatorname{mod}\left(#?, #?\right)"#, tip: "mod(a, b) 求余数", covers: ["mod"], arguments: ["7", "3"]),
            FunctionTool(label: "gcd", insertLatex: #"\gcd\left(#?, #?\right)"#, tip: "gcd(a, b) 最大公约数", covers: ["gcd"], arguments: ["12", "8"]),
            FunctionTool(label: "lcm", insertLatex: #"\operatorname{lcm}\left(#?, #?\right)"#, tip: "lcm(a, b) 最小公倍数", covers: ["lcm"], arguments: ["4", "6"]),
            FunctionTool(label: "fact", insertLatex: #"\operatorname{fact}\left(#?\right)"#, tip: "fact(n) 阶乘（也可写 n!）", covers: ["fact"], arguments: ["5"]),
            FunctionTool(label: "nCr", insertLatex: #"\operatorname{nCr}\left(#?, #?\right)"#, tip: "nCr(n, r) 组合数 C(n, r)", covers: ["nCr"], arguments: ["5", "2"]),
            FunctionTool(label: "nPr", insertLatex: #"\operatorname{nPr}\left(#?, #?\right)"#, tip: "nPr(n, r) 排列数", covers: ["nPr"], arguments: ["5", "2"])
        ]),
        FunctionCategory(title: "常量", tools: [
            FunctionTool(label: "π", insertLatex: #"\pi"#, tip: "π（pi）圆周率", covers: [], arguments: []),
            FunctionTool(label: "e", insertLatex: "e", tip: "自然常数 e", covers: [], arguments: []),
            FunctionTool(label: "τ", insertLatex: #"\tau"#, tip: "τ（tau）= 2π", covers: [], arguments: []),
            FunctionTool(label: "φ", insertLatex: #"\varphi"#, tip: "φ（phi）黄金比例", covers: [], arguments: [])
        ])
    ]

    public static var allFunctionTools: [FunctionTool] {
        functionCategories.flatMap(\.tools)
    }

    /// 大型运算：点击插入标准 LaTeX 模板，本地解析自动识别并提示 ⌘↩ 交给 AI。
    public static let bigOperations: [OperationTool] = [
        OperationTool(
            title: "定积分", symbol: "∫",
            insertLatex: #"\int_{#?}^{#?} #?\, d#?"#,
            tip: "定积分 \\int_{a}^{b} f(x)\\,dx",
            sample: #"\int_{0}^{1} x^{2}\, dx"#
        ),
        OperationTool(
            title: "不定积分", symbol: "∫",
            insertLatex: #"\int #?\, d#?"#,
            tip: "不定积分 \\int f(x)\\,dx",
            sample: #"\int x^{2}\, dx"#
        ),
        OperationTool(
            title: "导数", symbol: "d/dx",
            insertLatex: #"\frac{\mathrm{d}}{\mathrm{d}#?}\left(#?\right)"#,
            tip: "一阶导数 \\frac{d}{dx}(f(x))",
            sample: #"\frac{\mathrm{d}}{\mathrm{d}x}\left(x^{2}\right)"#
        ),
        OperationTool(
            title: "二阶导", symbol: "d²/dx²",
            insertLatex: #"\frac{\mathrm{d}^{2}}{\mathrm{d}#?^{2}}\left(#?\right)"#,
            tip: "二阶导数 \\frac{d^2}{dx^2}(f(x))",
            sample: #"\frac{\mathrm{d}^{2}}{\mathrm{d}x^{2}}\left(x^{2}\right)"#
        ),
        OperationTool(
            title: "偏导数", symbol: "∂",
            insertLatex: #"\frac{\partial #?}{\partial #?}"#,
            tip: "偏导数 \\frac{\\partial f}{\\partial x}",
            sample: #"\frac{\partial}{\partial x}\left(x y\right)"#
        ),
        OperationTool(
            title: "极限", symbol: "lim",
            insertLatex: #"\lim_{#? \to #?} #?"#,
            tip: "极限 \\lim_{x \\to a} f(x)",
            sample: #"\lim_{x \to 0} \frac{\sin x}{x}"#
        ),
        OperationTool(
            title: "求和", symbol: "∑",
            insertLatex: #"\sum_{#?=#?}^{#?} #?"#,
            tip: "求和 \\sum_{i=1}^{n} a_i",
            sample: #"\sum_{k=1}^{n} k"#
        ),
        OperationTool(
            title: "求积", symbol: "∏",
            insertLatex: #"\prod_{#?=#?}^{#?} #?"#,
            tip: "连乘 \\prod_{i=1}^{n} a_i",
            sample: #"\prod_{k=1}^{n} k"#
        )
    ]

    /// 常用 AI 运算：点击插入问题模板，填好后 ⌘↩ 交给 AI。
    public static let aiOperations: [OperationTool] = [
        OperationTool(
            title: "解方程", symbol: "=",
            insertLatex: "#?=#?",
            tip: "解方程（也可直接写 x^2-5x+6=0 后按 ⌘↩）",
            sample: #"x^{2}-5x+6=0"#
        ),
        OperationTool(
            title: "解不等式", symbol: "≤",
            insertLatex: #"#? \le #?"#,
            tip: "解不等式（<、>、\\le、\\ge 等）",
            sample: #"2x+1 \le 5"#
        ),
        OperationTool(
            title: "方程组", symbol: "{",
            insertLatex: ##"\begin{cases}#?\\#?\end{cases}"##,
            tip: "二元 / 多元方程组",
            sample: #"\begin{cases}x+y=1\\x-y=3\end{cases}"#
        ),
        OperationTool(
            title: "化简", symbol: "⇒",
            insertLatex: #"\text{化简：}#?"#,
            tip: "化简代数式 / 根式 / 三角式（直接输入含未知变量的代数式也会自动按化简处理，本地能化简的直接出结果）",
            sample: #"\text{化简：}\frac{x^{2}-1}{x-1}"#
        ),
        OperationTool(
            title: "因式分解", symbol: "⊞",
            insertLatex: #"\text{因式分解：}#?"#,
            tip: "多项式因式分解",
            sample: #"\text{因式分解：}x^{2}-1"#
        ),
        OperationTool(
            title: "展开", symbol: "⇔",
            insertLatex: #"\text{展开：}#?"#,
            tip: "展开括号 / 合并同类项",
            sample: #"\text{展开：}(x+1)^{2}"#
        ),
        OperationTool(
            title: "隐函数求导", symbol: "dy/dx",
            insertLatex: #"\text{隐函数求导：}#?"#,
            tip: "隐函数求导（如 x^2+y^2=1 求 dy/dx）",
            sample: #"\text{隐函数求导：}x^{2}+y^{2}=1"#
        ),
        OperationTool(
            title: "泰勒展开", symbol: "∑",
            insertLatex: #"\text{泰勒展开：}#?"#,
            tip: "函数泰勒 / 麦克劳林展开",
            sample: #"\text{泰勒展开：}\sin x"#
        )
    ]
}
