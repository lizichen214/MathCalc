import Foundation

var passed = 0
var failed = 0
func check(_ ok: Bool, _ msg: String) { if ok { passed += 1 } else { failed += 1; print("X \(msg)") } }

// URL 规范化
let c1 = DeepSeekClient(baseURL: "https://api.deepseek.com", apiKey: "k")
check(c1.chatCompletionsURL?.absoluteString == "https://api.deepseek.com/chat/completions", "根域名补 /chat/completions")
let c2 = DeepSeekClient(baseURL: "https://api.deepseek.com/v1/", apiKey: "k")
check(c2.chatCompletionsURL?.absoluteString == "https://api.deepseek.com/v1/chat/completions", "尾部斜杠 + /v1 保留")
let c3 = DeepSeekClient(baseURL: "https://relay.example.com/v1/chat/completions", apiKey: "k")
check(c3.chatCompletionsURL?.absoluteString == "https://relay.example.com/v1/chat/completions", "已带 /chat/completions 不重复拼")
let c4 = DeepSeekClient(baseURL: "   ", apiKey: "k")
check(c4.chatCompletionsURL == nil, "空 Base URL 返回 nil")

// 推理型响应
let json1 = #"{"model":"deepseek-flash","choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"  【答案】1024  ","reasoning_content":"先算 2 的 10 次方……"}}]}"#
let r1 = try DeepSeekClient.parseResponse(Data(json1.utf8))
check(r1.content == "【答案】1024", "content 去除首尾空白")
check(r1.reasoning == "先算 2 的 10 次方……", "reasoning_content 独立解析")
check(r1.finishReason == "stop" && r1.model == "deepseek-flash", "finish_reason 与 model")

// 普通模型（无 reasoning）
let json2 = #"{"choices":[{"finish_reason":"stop","message":{"content":"42"}}]}"#
let r2 = try DeepSeekClient.parseResponse(Data(json2.utf8))
check(r2.content == "42" && r2.reasoning == nil, "无 reasoning 字段时为 nil")

// 正文为空 + length → 专门的错误
let json3 = #"{"choices":[{"finish_reason":"length","message":{"content":"","reasoning_content":"很长的思考"}}]}"#
do {
    _ = try DeepSeekClient.parseResponse(Data(json3.utf8))
    check(false, "空正文应当抛错")
} catch let e as AIClientError {
    if case .emptyContent(let finish) = e {
        check(finish == "length", "emptyContent 携带 finish_reason")
        check((e.errorDescription ?? "").contains("max_tokens"), "错误文案提示调大 max_tokens")
    } else { check(false, "错误类型应为 emptyContent") }
}

// 非法结构 → decoding
do {
    _ = try DeepSeekClient.parseResponse(Data("<html>oops</html>".utf8))
    check(false, "非 JSON 应当抛错")
} catch let e as AIClientError {
    if case .decoding = e { check(true, "decoding") } else { check(false, "错误类型应为 decoding") }
}

// 错误响应提取
let errBody = Data(#"{"error":{"message":"Model Not Exist","type":"invalid_request_error"}}"#.utf8)
check(DeepSeekClient.extractErrorMessage(from: errBody) == "Model Not Exist", "提取 error.message")
let httpErr = AIClientError.http(status: 404, message: "Model Not Exist")
check((httpErr.errorDescription ?? "").contains("404") && (httpErr.errorDescription ?? "").contains("Model Not Exist"), "HTTP 错误文案带状态码和服务端消息")

// 提示词拼接（新：JSON 格式 + 笔记本上下文）
let msgs = AIPrompt.messages(problem: "解方程 x^2-1=0", notebookContext: nil)
check(msgs.count == 2 && msgs[0].role == "system" && msgs[1].role == "user", "消息结构")
check(msgs[0].content.contains("JSON") && msgs[0].content.contains("answer") && msgs[0].content.contains("solution"), "系统提示要求 JSON 的 answer + solution")
check(msgs[1].content.contains("【当前行】") && msgs[1].content.contains("x^2-1=0"), "用户消息带当前行")
check(!msgs[1].content.contains("笔记本上下文"), "无上下文时不拼上下文段")
let msgs2 = AIPrompt.messages(problem: "f(3)", notebookContext: "1. f(x)=x^2 → 已定义 f(x)")
check(msgs2[1].content.contains("【笔记本上下文") && msgs2[1].content.contains("f(x)=x^2"), "有上下文时拼进用户消息")
check(msgs2[1].content.contains("【当前行】\nf(3)"), "上下文在前、当前行在后")

// AI JSON 解析
let p1 = AIResultParser.parse(#"{"answer":"x \\approx \\pm 1.75882","solution":"**步骤**：令 f(x)=…"}"#)
check(p1.answerLatex == #"x \approx \pm 1.75882"#, "纯 JSON：answer 解析")
check(p1.solution == "**步骤**：令 f(x)=…", "纯 JSON：solution 解析")

let fenced = "```json\n{\"answer\":\"3x^2\",\"solution\":\"求导得 3x^2\"}\n```"
let p2 = AIResultParser.parse(fenced)
check(p2.answerLatex == "3x^2" && p2.solution == "求导得 3x^2", "```json 围栏内可解析")

let chatty = "好的，结果如下：\n{\"answer\":\"\\\\frac{1}{2}\",\"solution\":\"答案是二分之一\"}\n希望有帮助"
let p3 = AIResultParser.parse(chatty)
check(p3.answerLatex == "\\frac{1}{2}" && p3.solution == "答案是二分之一", "前后夹说明文字时可解析")

let p4 = AIResultParser.parse(#"{"answer":"\\(x=1\\)","solution":"所以 x=1"}"#)
check(p4.answerLatex == "x=1", "answer 去掉 \\( \\) 定界符")
let p5 = AIResultParser.parse(#"{"answer":"$1/2$","solution":"值"}"#)
check(p5.answerLatex == "1/2", "answer 去掉 $ 定界符")
let p6 = AIResultParser.parse(#"{"answer":"\\[x^2\\]","solution":"值"}"#)
check(p6.answerLatex == "x^2", "answer 去掉 \\[ \\] 定界符")

let plain = "这不是 JSON，只是普通解答文本。"
let p7 = AIResultParser.parse(plain)
check(p7.answerLatex == nil && p7.solution == plain, "非 JSON 回退：原文作为解答")
let p8 = AIResultParser.parse(#"{"solution":"只有解答"}"#)
check(p8.answerLatex == nil && p8.solution == "只有解答", "缺 answer 也可用")
let p9 = AIResultParser.parse(#"{"answer":"42"}"#)
check(p9.answerLatex == "42" && !p9.solution.isEmpty, "缺 solution 时用原文兜底")

// 模型把 LaTeX 单反斜杠直接塞进 JSON（非法 JSON），解析器要能修复
let p10 = AIResultParser.parse(#"{"answer":"x \approx \pm 1.75882","solution":"令 f(x)=\cos x+2x^2-6，解为 x=\frac{1}{2}"}"#)
check(p10.answerLatex == #"x \approx \pm 1.75882"#, "单反斜杠 JSON：answer 修复为 LaTeX（实际 \(String(describing: p10.answerLatex))）")
check(p10.solution.contains(#"\cos x"#) && p10.solution.contains(#"\frac{1}{2}"#), "单反斜杠 JSON：solution 不丢反斜杠（实际 \(p10.solution)）")
check(!p10.solution.contains("\u{0C}"), "\\frac 不被误读成换页符")

let p11 = AIResultParser.parse(#"{"answer":"\frac{1}{2}","solution":"\theta \neq 0, x \to \infty, \beta \right)"}"#)
check(p11.answerLatex == #"\frac{1}{2}"#, "\\frac 在 answer 中修复")
check(p11.solution == #"\theta \neq 0, x \to \infty, \beta \right)"#, "bfnrt 开头的 LaTeX 命令全部修复（实际 \(p11.solution)）")

let p12 = AIResultParser.parse(#"{"answer":"1","solution":"Step 1\nLet x=1"}"#)
check(p12.solution == "Step 1\nLet x=1", "合法 JSON 的 \\n + 英文不被误判为 LaTeX（实际 \(String(describing: p12.solution))）")

let rawNewline = "{\"answer\":\"x=1\",\"solution\":\"第一行\n第二行\"}"
let p13 = AIResultParser.parse(rawNewline)
check(p13.answerLatex == "x=1" && p13.solution.contains("第一行") && p13.solution.contains("第二行"), "字符串里的裸换行可修复（实际 \(p13.solution)）")

check(msgs[0].content.contains("双反斜杠") || msgs[0].content.contains("两个反斜杠"), "提示词强调 JSON 反斜杠转义")
check(msgs[0].content.contains(#"\\frac"#), "提示词给出合法 JSON 的 \\frac 示例")


// 追问（follow-up）：多轮消息结构
let chatHistory = [
    AIChatMessage(role: "user", text: "这一步为什么提公因式？"),
    AIChatMessage(role: "assistant", text: "因为两项都含有 \\(x\\)。", reasoning: "先看公因式")
]
let followMsgs = AIPrompt.followUpMessages(
    problem: "x^2 - x = 0",
    notebookContext: "1. let a = 3  → 已定义 a = 3",
    firstAnswer: "x = 0 \\text{ 或 } x = 1",
    firstSolution: "因式分解得 x(x-1)=0。",
    history: chatHistory,
    question: "那为什么不能直接除以 x？"
)
check(followMsgs.count == 6, "追问消息数 = system + 当前行 + 首轮答案 + 2 历史 + 新问题（实际 \(followMsgs.count)）")
check(followMsgs[0].role == "system" && followMsgs[0].content.contains("接着追问"), "追问系统提示：老师接着讲")
check(followMsgs[0].content.contains("不要 JSON") && followMsgs[0].content.contains("代码围栏"), "追问提示要求直接输出正文，不输出 JSON")
check(followMsgs[0].content.contains("KaTeX") && followMsgs[0].content.contains("Markdown"), "追问提示允许 Markdown + LaTeX")
check(followMsgs[0].content.contains(#"\( ... \)"#) && followMsgs[0].content.contains(#"\[ ... \]"#), "追问提示规定行内 / 独立公式定界符")
check(followMsgs[1].role == "user" && followMsgs[1].content.contains("【当前行】\nx^2 - x = 0"), "追问第一条 user 带当前行")
check(followMsgs[1].content.contains("【笔记本上下文") && followMsgs[1].content.contains("let a = 3"), "追问带笔记本上下文")
check(followMsgs[2].role == "assistant", "首轮答案作为 assistant 上下文")
check(followMsgs[2].content.contains("答案：\\(x = 0") && followMsgs[2].content.contains("因式分解"), "首轮答案与解答拼进 assistant 消息")
check(followMsgs[3].role == "user" && followMsgs[3].content == "这一步为什么提公因式？", "历史用户追问顺序")
check(followMsgs[4].role == "assistant" && followMsgs[4].content == "因为两项都含有 \\(x\\)。", "历史 AI 回答顺序")
check(followMsgs[5].role == "user" && followMsgs[5].content == "那为什么不能直接除以 x？", "新问题排在最后")

let bareFollow = AIPrompt.followUpMessages(problem: "1+1", question: "为什么等于 2？")
check(bareFollow.count == 4, "无上下文 / 无历史时只有 4 条消息（实际 \(bareFollow.count)）")
check(!bareFollow[1].content.contains("笔记本上下文"), "没有上下文时不拼上下文段")
check(bareFollow[2].role == "assistant" && !bareFollow[2].content.contains("答案："), "缺首轮字段时不乱拼答案")
let emptyHistory = [AIChatMessage(role: "user", text: "   "), AIChatMessage(role: "assistant", text: "有效回答")]
let filteredFollow = AIPrompt.followUpMessages(problem: "1+1", history: emptyHistory, question: "追问")
check(filteredFollow.count == 5 && filteredFollow[3].content == "有效回答", "空文本历史消息被跳过")

// 追问记录 Codable 往返
let chatMsg = AIChatMessage(role: "assistant", text: "回答", reasoning: "思考")
if let data = try? JSONEncoder().encode([chatMsg]),
   let decoded = try? JSONDecoder().decode([AIChatMessage].self, from: data),
   let first = decoded.first {
    check(decoded.count == 1 && first.id == chatMsg.id && first.text == "回答" && first.reasoning == "思考" && !first.isUser, "AIChatMessage JSON 往返")
} else {
    check(false, "AIChatMessage JSON 往返")
}
check(AIChatMessage(role: "user", text: "问").isUser, "user 消息 isUser")


// let / meet 行的提示词：系统提示 + 当前行人话翻译
check(msgs[0].content.contains("let A = B"), "系统提示说明 let A = B")
check(msgs[0].content.contains("let A meet A* = B"), "系统提示说明 meet 约束形式")
check(msgs[0].content.contains("多解"), "系统提示要求多解全部写出")
check(msgs[0].content.contains("自定义定义语法"), "系统提示说明 let 是 MathCalc 自定义语法")
check(msgs[0].content.contains("使得 / 满足"), "系统提示说明 meet 与冒号意为使得 / 满足")
check(msgs[0].content.contains("不是数学运算"), "系统提示说明 meet 不是数学运算")
check(msgs[0].content.contains("f(2x) = 4x + 1") && msgs[0].content.contains("f(x) = 2x + 1"), "系统提示给出 meet 函数方程示例与答案")

let letMsgs = AIPrompt.messages(problem: #"let x = \int_0^1 t^2 dt"#, notebookContext: nil)
check(letMsgs[1].content.contains("MathCalc 的 let 定义语句"), "let 赋值行附加人话解释")
check(letMsgs[1].content.contains("算出右边") && letMsgs[1].content.contains("赋值给 x"), "let 赋值行说明是算出右边赋给左边")
check(letMsgs[1].content.contains(#"\int_0^1 t^2 dt"#), "人话解释保留原式片段")
check(!msgs[1].content.contains("MathCalc 的 let 定义语句"), "普通方程行不附加 let 解释")

let meetMsgs = AIPrompt.messages(problem: "let f(x) meet f(2x)=1", notebookContext: nil)
check(meetMsgs[1].content.contains("MathCalc 的约束定义语句"), "meet 行被识别为约束定义")
check(meetMsgs[1].content.contains("`meet`") && meetMsgs[1].content.contains("使得 / 满足"), "meet 行解释 meet 关键字是「使得 / 满足」")
check(meetMsgs[1].content.contains("定义函数 f(x)，使它满足条件 f(2x)=1"), "meet 函数行翻译成定义函数使满足条件")
check(meetMsgs[1].content.contains("f(x) = 表达式"), "meet 函数行说明 answer 写法")

let colonMsgs = AIPrompt.messages(problem: "let x: x^2=4", notebookContext: nil)
check(colonMsgs[1].content.contains("MathCalc 的约束定义语句"), "冒号行也被识别为约束定义")
check(colonMsgs[1].content.contains("解出 x") && colonMsgs[1].content.contains("x = 结果"), "冒号变量行翻译成解方程并规定 answer 格式")
check(colonMsgs[1].content.contains("多解全部列出"), "冒号变量行提示多解全部列出")

// MathLive 序列化的 \left( \right) 形式也能翻译
let leftRightMsgs = AIPrompt.messages(problem: #"let f\left(x\right) meet f\left(2x\right)=1"#, notebookContext: nil)
check(leftRightMsgs[1].content.contains("定义函数 f(x)，使它满足条件 f(2x)=1"), "\\left \\right 形式仍能翻译 meet 行")

let funcBindMsgs = AIPrompt.messages(problem: "let f(x) = x^2", notebookContext: nil)
check(funcBindMsgs[1].content.contains("定义为函数 f(x)"), "let 函数赋值行翻译成定义函数")

check(AIPrompt.letGloss(for: "x^2 - 1") == nil, "普通行没有 let 人话翻译")
check(AIPrompt.letGloss(for: "letx = 3") == nil, "letx 变量名不误判为 let 行")
check(AIPrompt.letGloss(for: "let ") == nil, "只有 let 没有内容时不翻译")

let followMeet = AIPrompt.followUpMessages(problem: "let f(x) meet f(2x)=1", firstAnswer: "f(x)=1", firstSolution: "令 t=2x", question: "为什么？")
check(followMeet[1].content.contains("MathCalc 的约束定义语句"), "追问时当前行也附带 let 人话解释")
check(followMeet[0].content.contains("使得 / 满足"), "追问系统提示说明 meet 语义")

// 联立大括号：提示词把多条式子「同时成立」讲清楚
let systemProblem = "\\begin{cases} x+y=3 \\\\ x-y=1 \\end{cases}"
let systemMsgs = AIPrompt.messages(problem: systemProblem, notebookContext: nil)
check(systemMsgs[1].content.contains("MathCalc 的联立式"), "联立行附加人话解释")
check(systemMsgs[1].content.contains("必须同时成立"), "联立解释说明多条式子同时成立")
check(systemMsgs[1].content.contains("2 个式子"), "联立解释给出式子数量")
check(systemMsgs[1].content.contains("1. x+y=3") && systemMsgs[1].content.contains("2. x-y=1"), "联立解释逐条列出式子")
check(systemMsgs[1].content.contains("方程组") && systemMsgs[1].content.contains("未知数"), "联立解释说明这是方程组并求未知数")
check(msgs[0].content.contains("联立大括号"), "系统提示说明联立大括号语法")
check(msgs[0].content.contains("必须同时成立"), "系统提示说明联立式子同时成立")
check(AIPrompt.systemGloss(for: "x + y = 3") == nil, "普通行没有联立人话翻译")
check(AIPrompt.letGloss(for: systemProblem) == nil, "联立行不误判为 let 行")
let followSystem = AIPrompt.followUpMessages(problem: systemProblem, firstAnswer: "x=2,\\ y=1", firstSolution: "两式相加消去 y。", question: "为什么相加？")
check(followSystem[1].content.contains("MathCalc 的联立式"), "追问时当前联立行也附带人话解释")

let simplifyMsgs = AIPrompt.messages(problem: "\\frac{x^2-1}{x-1}", notebookContext: nil, simplify: true)
check(simplifyMsgs[1].content.contains("代数式化简"), "simplify 标志附加化简提示")
check(simplifyMsgs[1].content.contains("不要因为变量未定义"), "化简提示要求不要把变量当未定义")
check(simplifyMsgs[1].content.contains("answer 给化简后的最简表达式"), "化简提示规定 answer 给最简表达式")
check(!msgs[1].content.contains("代数式化简"), "普通行不附加化简提示")

print("AI 客户端离线测试：\(passed) 通过，\(failed) 失败")
exit(failed == 0 ? 0 : 1)
