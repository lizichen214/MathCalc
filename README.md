# MathCalc

全能数学计算器的 macOS 原生应用。交互范式是 **LaTeX 数学笔记本**：每行一次运算或提问，本地引擎即时求值（右下角主题色精确值 + 灰色小数近似），搞不定的行按 `⌘↩` 交给 DeepSeek AI，以 JSON 返回「答案 + 解答」。

当前版本：**v1.6.0**（多行 LaTeX 笔记本 + `let` 定义语法 / 冒号与 `meet` 约束定义 + 联立大括号（Shift+Enter 展开，多式子联立交 AI）+ 右侧 AI 解答与追问 AI + 本地代数式化简（两项显示）+ **每本一个外部 `.mcalc` 文件（欢迎页 / 双击打开 / 同目录扫描 / 自动保存 + ⌘S / ⇧⌘S）** + 函数面板 + 大型运算面板 + 怎么用语法速查）

## 下载

在 [Releases](https://github.com/lizichen214/MathCalc/releases) 下载最新 `.dmg`，打开后把 `MathCalc.app` 拖进 `Applications`。

> 需要 macOS 15.0 或更新版本。当前构建为 ad-hoc 签名、未经过 Apple 公证：首次打开若被 Gatekeeper 拦截，请在 Applications 里右键 `MathCalc.app` →「打开」，或执行 `xattr -dr com.apple.quarantine /Applications/MathCalc.app`。AI 功能需在设置（`⌘,`）里填自己的 DeepSeek API Key。

## 怎么用

| 操作 | 说明 |
|---|---|
| 输入数学式子 | 每行左上角是所见即所得的 LaTeX 输入框（MathLive）：键入 `1/2` 自动成分式、`^` 上标、`sqrt` 根号、`\sin` 等；**LaTeX 是底层格式**，无需背命令 |
| 新建下一行 | `Enter`（不带修饰键） |
| 联立大括号（方程组） | 普通行按 `Shift+Enter`：当前内容成为大括号里第一条式子，下面增加一条空式子；在大括号内再按 `Shift+Enter` 继续追加，`Tab` / `Shift+Tab` 在式子间切换，空式子按 `Backspace` 删掉（剩一条时收拢回普通行），`⌘↩` 把整组交给 AI 联立求解。存储为标准 `\begin{cases}…\end{cases}`；`let` / `meet` 行按 `Shift+Enter` 不生效 |
| 删除行 | 空行按 `Backspace` 回到上一行；或点行右侧的 `×` |
| `let` 定义（赋值 / 函数） | 行首输入 `let`（显示为**红色等宽粗体**前缀）：`let x = 2·9+4`、`let f(x) = x^2 + 2x`；定义行不显示输出。约束定义：`let x: x^2 = 4` 或 `let f(x) meet f(2x) = 1`（由 AI 求解并绑定）。`let` 只能作为行首关键字，且不带冒号时必须直接接 `=`；光标在行首按 `Backspace` 或点击红色 `let` 可取消前缀 |
| 交给 AI 计算 | `⌘↩`：把当前行发给 AI（自动附带笔记本上文）；答案显示在该行右下角（主题色），解答显示在右侧面板。写在 `let` 行里的复杂计算（求导 / 积分等）结果会自动绑定成变量 / 函数 |
| 追问 AI | 首轮解答完成后，在右侧面板底部输入框继续追问（回车或「发送」）：每次都会带上**当前行 + 笔记本上下文 + 首轮答案 + 全部历史追问**；回答以 Markdown + KaTeX 气泡显示，可单独删除某条、一键清空聊天，思考过程可折叠；失败时问题留在输入框里可重试。修改该行或重新生成首轮答案会清空追问记录 |
| 怎么用（语法速查） | 标题栏问号「怎么用」或 `⌘/`：打开的帮助面板收录全部语法（`let` 三种写法、普通 `=` 是方程、交 AI、快捷键），以后新增语法继续加进去 |
| 函数面板（底部左侧） | 分 9 类网格列出**全部本地可计算的 45 个内置函数**（含别名）与 4 个常量；点击在**当前行光标处**插入 LaTeX 模板（`#?` 是可填占位框），如 `sin`、`√`、`log₂`、`nCr`、`π` |
| 大型运算面板（底部右侧） | 「大运算符」：定积分 / 不定积分 / 导数 / 二阶导 / 偏导数 / 极限 / 求和 / 求积；「常用 AI 运算」：解方程 / 解不等式 / 方程组 / 化简 / 因式分解 / 展开 / 隐函数求导 / 泰勒展开。点击插入模板，填好后 `⌘↩` 交给 AI |
| 启动 / 未打开文件 | 打开 App 先显示欢迎页（新建文件 / 打开文件…，侧栏列同目录已有文件）；**新建或打开文件后才能进入编辑区**，没有未落盘的空白编辑器 |
| 笔记本即文件 | 每个笔记本就是一个外部 `.mcalc` 文件（UTF-8 JSON）；编辑、`Enter` 换行、`⌘↩`、`⌘S` 都会写回，没有导出 / 导入；新文件默认建在 `~/MathCalc/` |
| 同目录列表 | 左侧栏列出当前文件所在目录的全部 `.mcalc` 文件，点击切换；在 Finder 里增删文件后切回 App 会自动刷新。右键可重命名（直接改文件名）、在 Finder 中显示、删除（移到废纸篓，可恢复） |
| 打开 / 双击 | `⌘O` 或侧栏文件夹按钮选择任意 `.mcalc` 文件（侧栏随之切到该目录）；`.mcalc` 已注册到 App，Finder 里双击直接打开到当前窗口 |
| 保存 / 另存为 | `⌘S` 立即保存当前文件；`⇧⌘S` 另存为新的 `.mcalc` 文件并切换过去（原文件保留） |
| 多窗口 | `⇧⌘N` 或「文件 → 新建窗口」：每个窗口可各自打开不同 `.mcalc` 文件 |
| 撤销 | `⌘Z` |

### 一行能是什么

| 行内容 | 例子 | 本地表现 |
|---|---|---|
| 变量定义（`let`） | `let a = 3`、`let x_1 = 2`、`let b = 3a + 1` | 定义行，不显示输出；下面的行可以用 |
| 函数定义（`let`） | `let f(x) = x^2 + 2x`、`let g(x, y) = x + y` | 定义行；下面可以写 `f(3)`、`f(a)` |
| `let` 右边交给 AI | `let f(x) = \frac{\mathrm{d}}{\mathrm{d}x}(x^2)`、`let x = \int_0^1 t^2 dt` | 行尾提示 `⌘↩ 交给 AI 完成定义`；AI 答案（如 `2x`、`\frac{1}{3}`）解析后自动绑定为 f / x，下面的行立即可用 |
| 冒号 / `meet` 约束定义 | `let x: x^2 = 4`、`let x: x + 2 = 5`、`let f(x) meet f(2x) = 1` | 交给 AI 求解含 A 的条件式；唯一解时绑定进环境；多解（`x = \pm 2`）只显示答案并中性提示未绑定 |
| 普通 `=`（方程，不是赋值） | `x = 2·9+4`、`x^2-5x+6=0`、`x<3` | 一律按方程 / 不等式处理，右下角灰字提示 `⌘↩ 交给 AI`；要赋值请写 `let x = …` |
| 联立大括号 | 普通行按 `Shift+Enter`，填 `x+y=3`、`x-y=1`（更多式子继续 `Shift+Enter`） | 左侧大括号 + 多条输入框；右下角提示 `⌘↩ 解联立式`；AI 答案（全部未知数的解）在行尾，步骤在右栏 |
| 求值式 | `\frac{1}{2}+\sqrt{4}`、`f(3)` | 右下角主题色显示**精确值**（分数等，如 `\frac{5}{6}`），下方灰色小字为小数近似；无精确形式时主题色直接显示小数 |
| 代数式化简（本地） | `(x+1)^2 - x^2`、`2x + 3x`、`\frac{1}{2}x + \frac{1}{3}x` | 变量**未定义**时不再报「x 未定义」：本地多项式化简器直接给出化简式（`2x+1`、`5x`、`\frac{5}{6}x`）。变量**已定义**时也按同样逻辑显示两行：主题色主显示**不代入的化简式**，灰色小字显示**代入后的数值**（如 `let x = 2` 后 `(x+1)^2-x^2` → 主 `2x+1`、副 `5`；精确分数优先）。只支持多项式（有理系数、加减乘、常数分母、非负整数次幂） |
| 化简交给 AI | `\frac{x^2-1}{x-1}`、`\sin x`、`\sqrt{x}` | 本地不是多项式的代数式（符号分母、根式、三角、负/分数指数等）显示 `⌘↩ 化简`，按 ⌘↩ 或点提示交给 AI；大型运算面板「常用 AI 运算 → 化简」也可插入模板 |
| 自然语言或高级记法 | `求这题的导数`、`\lim_{x\to 0}\frac{\sin x}{x}`、`\int_0^1 x^2 dx`、`f'(x)` | 同上，交给 AI |
| `let` 里的未定义变量 | `let y = x + 1`（x 没定义） | `let` 必须求成数值，仍提示未定义；普通表达式行按符号化简 |

语义规则（Python / Desmos 式）：

- **`=` 的身份由行首 `let` 决定**：只有 `let` 开头才是赋值 / 函数定义；普通 `x = 3`、`f(x) = x^2` 一律是方程，按 `⌘↩` 交给 AI。不再有“到底是解方程还是赋值”的歧义。
- **`let` 三种写法**：`let A = B`（不带冒号必须直接接 `=`）、`let A: A* = B`、`let A meet A* = B`（后两种等价，A* 表示含 A 的条件式，允许 A 参与部分运算，例如 `f(2x)`、`f'(x)`）。
- **A 的合法形式**：变量名（`x`、`y`、`z`、`x_1`）或函数定义（`f(x)`、`f(t)`、`g(x)`、`f(x, y)`）；`2x`、`f(2x)`、`f'(x)`、`3f(x)`、`f(f(x))` 都不合法（这些含 A 的式子应写在冒号 / `meet` 右边作为约束）。
- **`let` 只能写在行首**，也是保留字（不能用作变量名）；出现在式子中间会报「let 只能写在行首」。在 MathLive 行首敲出 `let` 会自动变成行首红色等宽粗体前缀；取消方式：点击红色 `let`，或光标在行首时按 `Backspace`（先删 `let` 前缀，不删后面的公式；空内容的 let 行也不会被误删）。
- **环境自顶向下**：第 m 行只看见第 1…m−1 行的定义；同名重定义以后者为准。
- **改一行、删一行，下面全部重算**：删掉 `let f(x) = …` 后，下面 `f(3)` 立即变成 `f 未定义`。
- **AI 回填定义**：`let` 行本地算不了时，`⌘↩` 让 AI 算，答案解析后自动成为定义（修改该行会清空 AI 结果并重算）；冒号 / `meet` 形式若 AI 给多解（如 `\pm 2`），答案照常显示但不会绑定成单一变量。
- 内置函数 / 常量名（`\sin`、`\pi`、`e`…）不能重定义。
- 每行的文本、AI 答案、解答与追问记录会实时写回当前 `.mcalc` 文件（`Enter` / `⌘↩` / `⌘S` 都会立即落盘）。打开 App 停在欢迎页，点「新建文件」（`⌘N`，在 `~/MathCalc/` 创建「笔记本 N.mcalc」）、「打开文件…」（`⌘O`）或从侧栏选择已有文件后才进入编辑；`⇧⌘S` 可另存为。首次启动新版本会把旧版内部库（`library.json`）里的笔记本自动迁成 `~/MathCalc/*.mcalc`，并恢复上次使用的文件夹。

### AI 返回格式

提示词要求模型**只输出一个 JSON 对象**：

```json
{"answer": "x \\approx \\pm 1.75882", "solution": "中文解答（Markdown + LaTeX）"}
```

- `answer`：最终答案的 LaTeX（会自动去掉外层 `$`、`\( \)`、`\[ \]`），渲染在该行右下角；
- `solution`：解答，渲染在右侧面板（Markdown + KaTeX，支持独立公式块）；
- 模型偶尔包 ```` ```json ```` 围栏或在前后加说明文字，解析器会依次尝试「围栏内 → 整段 → 第一个 `{` 到最后一个 `}`」；实在不是 JSON 就把原文当解答显示（该行提示「解答见右侧 AI 面板」）。
- `let` 行的答案约定：`let A = B` 的 answer 给结果本身（或 `A = 结果`）；`let A: A* = B` / `let A meet A* = B` 给 `A = 结果`，函数写成 `f(x) = 结果`，多解全部写出。
- 请求自动附带笔记本上下文（前面各行的 LaTeX 与结论摘要，如 `1. let a=3 → 已定义 a = 3`），不设开关。
- 推理型模型的「思考过程」（`reasoning_content`）在右侧可展开查看。

## 快捷键

| 操作 | 方式 |
|---|---|
| 在输入框内换行到下一行 | `Enter` |
| 展开 / 追加联立大括号 | `Shift+Enter`（普通行变联立块；大括号内加一条式子；`Tab` 切换式子，空式子 `Backspace` 删除） |
| 用 AI 计算当前行 | `⌘↩` |
| 删除空行并回到上一行 | `Backspace`（光标在空行时） |
| 新建笔记本 | `⌘N`（在当前目录新建 `.mcalc` 并切换） |
| 新建窗口 | `⇧⌘N` |
| 关闭窗口 | `⌘W` |
| 打开 `.mcalc`（双击也可） | `⌘O` |
| 保存 / 另存为 | `⌘S` / `⇧⌘S` |
| 撤销 / 重做 | `⌘Z` / `⇧⌘Z` |
| 显示 / 隐藏 AI 面板 | `⇧⌘A` 或标题栏按钮 |
| 显示 / 隐藏底部工具面板（函数 + 大型运算） | `⇧⌘T` 或标题栏按钮 |
| 打开「怎么用」语法速查 | `⌘/` 或标题栏问号「怎么用」按钮 |
| 打开设置 | `⌘,` 或标题栏「设置」 |

## 架构

```
中间栏（WKWebView）
  Web/notebook.html + notebook.css + notebook.js
    MathLive 0.111.4（每行一个 <math-field>，所见即所得编辑，输出 LaTeX）
    KaTeX 0.19.1（右下角渲染答案 / 精确值）
        │  messageHandlers.mathcalc
        ▼  {type:"ready" | "sync" | "focus" | "execute"}
Swift 工具面板（底部，可 ⇧⌘T 隐藏）
  FunctionPanelView（函数面板）| OperationsPanelView（大型运算面板）
        │  NotebookController.insert(latex) → evaluateJavaScript("notebook.insertTemplate(...)")
        ▼  插入到当前聚焦行光标处（MathLive 占位框 #?）
Swift
  NotebookView（桥接）→ NotebookStore（行模型、逐行求值、AI 状态、UserDefaults 持久化）
        │
        ├─ WorkspaceEngine + LaTeXParser（Core，纯 Foundation，可离线断言）
        │     LaTeX 子集 → AST → Evaluator / ExactEvaluator（有理数精确值）
        │     语句分类：let 绑定（本算式 / 需 AI）/ let 约束（冒号、meet）/ 求值式 / 方程·自然语言·高级记法（needsAI）/ 失败
        │     AI 答案回填：NotebookStore 把每行已完成的 aiAnswer 传给 WorkspaceEngine（aiAnswers），let 定义生效
        │
        ├─ AIService → DeepSeekClient（OpenAI 兼容）→ AIResultParser（JSON → answer + solution）
        │     AIPrompt：JSON 输出要求 + 笔记本上下文
        │
        └─ 右栏 AIPanelView：AIAnswerView（Web/answer.html：marked 18.4.2 + KaTeX）渲染解答 / 思考过程
```

设计要点：

- **Core 只依赖 Foundation**：LaTeX 解析、逐行语义、精确值、AI JSON 解析、URL 归一化都能脱离 UI / 网络用断言测试。
- **Web 只负责编辑与渲染**，算数与 AI 全在 Swift；两边只通过 JSON 消息通信。
- **本地不处理 ≠ 报错**：方程、不等式、自然语言、`\lim`/`\sum`/`\int`/`'` 等记法统一走 `needsAI`，界面提示 `⌘↩ 交给 AI`。
- **AI 不覆盖本地计算**：求值式的结果由本地引擎给出；只有用户在某行按 `⌘↩` 才发 AI 请求，AI 结果只属于那一行，并在该行文本被修改后清空。唯一进入环境的是 `let` 定义行：AI 返回的答案被解析成表达式后绑定为变量 / 函数，下面各行随之重算。
- **`let` 是 UI 层关键字**：MathLive 里不保存 `let`，它作为行首红色等宽粗体前缀独立渲染；JS 发给 Swift 时拼回 `let …`，保存与加载都保持 `let x = …` 的形式。

## 构建、安装、测试

```bash
# 在仓库根目录（git clone 后的 MathCalc/）执行

# 构建 Release（产物：build/Build/Products/Release/MathCalc.app）
# Release 配置已开启 DEPLOYMENT_POSTPROCESSING / STRIP_INSTALLED_PRODUCT=YES / STRIP_STYLE=all，
# 并关闭 CODE_SIGN_INJECT_BASE_ENTITLEMENTS：符号表不残留开发机绝对路径，ad-hoc 签名不注入 get-task-allow。
xcodebuild -project MathCalc.xcodeproj -scheme MathCalc \
  -configuration Release -derivedDataPath build \
  OTHER_SWIFT_FLAGS="-disable-sandbox" build

# 打 DMG 前先核对最终包（只读挂载，不要为检查而启动 App）
app='build/Build/Products/Release/MathCalc.app'
nm -ap "$app/Contents/MacOS/MathCalc" | grep -E '/Users/|/private/var/folders/'   # 应为空
codesign -d --entitlements - "$app" 2>&1 | grep get-task-allow                     # 应为空
codesign --verify --strict --all-architectures --verbose=2 "$app"                 # 应通过

# 每次构建完安装到 /Applications 并启动（本项目约定）
pkill -x MathCalc
rm -rf "/Applications/MathCalc.app"
ditto --noqtn "build/Build/Products/Release/MathCalc.app" "/Applications/MathCalc.app"
codesign --verify --deep --strict "/Applications/MathCalc.app"
open -a "/Applications/MathCalc.app"

# 1) 核心引擎测试（LaTeX / 工作区 / 精确值 / 纯文本解析，纯 Foundation）
mkdir -p .build
swiftc -O MathCalc/Core/*.swift Tests/main.swift -o .build/core-tests && .build/core-tests

# 2) AI 客户端离线测试（URL 归一化、JSON 解析、提示词、追问消息结构）
swiftc -O MathCalc/Services/AIConfig.swift MathCalc/Services/DeepSeekClient.swift \
  MathCalc/Services/AIPrompt.swift MathCalc/Services/AIResultParser.swift \
  MathCalc/Services/AIChat.swift \
  Tests/ai-client/main.swift -o .build/ai-client-tests && .build/ai-client-tests

# 3) AI 回答渲染器测试（Node：Markdown + LaTeX 抽取、代码块保护、占位符替换）
node Tests/web/renderer.test.js

# 4) 笔记本页面冒烟测试（无头 WKWebView：DOM、颜色、Enter/⌘↩/Backspace、桥接消息）
swiftc -O Tests/web/notebook_check.swift -o .build/notebook-check -framework AppKit -framework WebKit
.build/notebook-check "/Applications/MathCalc.app/Contents/Resources/Web/notebook.html" Tests/web/notebook_check.js

# 5) 无头 WKWebView 渲染实测（answer.html）
swiftc -O Tests/web/wkcheck.swift -o .build/wkcheck -framework AppKit -framework WebKit
.build/wkcheck "/Applications/MathCalc.app/Contents/Resources/Web/answer.html"

# 6) 笔记本格式 / 外部文件测试（.mcalc 编解码、命名 / 扫描、坏文件、旧库迁移）
swiftc -O MathCalc/Services/AIChat.swift MathCalc/Notebook/NotebookFormat.swift \
  MathCalc/Notebook/NotebookFiles.swift Tests/notebook-files/main.swift \
  -o .build/notebook-files-tests && .build/notebook-files-tests

# 7) 笔记本会话 / 文件模式测试（自动建文件、切换 / 重命名 / 删除、外部刷新、AI 写回、换目录）
swiftc -O MathCalc/Core/*.swift MathCalc/Services/AIConfig.swift MathCalc/Services/DeepSeekClient.swift \
  MathCalc/Services/AIPrompt.swift MathCalc/Services/AIResultParser.swift MathCalc/Services/AIChat.swift \
  MathCalc/Services/AIService.swift MathCalc/Services/AILog.swift MathCalc/Services/KeychainStore.swift \
  MathCalc/Notebook/NotebookFormat.swift MathCalc/Notebook/NotebookFiles.swift \
  MathCalc/Notebook/NotebookStore.swift Tests/notebook-store/main.swift \
  -o .build/notebook-store-tests && .build/notebook-store-tests
```

当前测试数：核心 **442** 条、AI 客户端 **95** 条、渲染器 **19** 条、笔记本页面 **101** 条、笔记本格式 / 文件 **44** 条、笔记本会话 / 外部文件 **81** 条。

## 工程信息

| 项 | 值 |
|---|---|
| 工程 / Scheme | `MathCalc.xcodeproj` / `MathCalc`（Scheme 已共享） |
| Bundle ID | `devplaceholder.TBPN5196.mathcalc` |
| 最低系统 | macOS 15.0（开发机 26.6.2，Xcode 27.3） |
| 沙箱 / 权限 | 非沙箱（直接读写磁盘上的 `.mcalc` 文件；Info.plist 提供 Documents / Desktop / Downloads 用途说明） |
| 源码纳入方式 | `PBXFileSystemSynchronizedRootGroup`：`MathCalc/` 下新增 `.swift` 文件自动进 target |
| Web 资源 | 顶层 `Web/` 目录以 folder reference 整体拷入 `Contents/Resources/Web/`（约 1.8 MB） |
| App 图标 | `Resources/AppIcon.icns`（`Resources/AppIcon-1024.png` 为 1024 源图；`CFBundleIconFile = AppIcon`） |
| Info.plist | `Resources/Info.plist`（显式设置，含 `CFBundleIconFile`；`GENERATE_INFOPLIST_FILE = NO`；`.mcalc` 文档类型 `com.mathcalc.notebook`，角色 Editor） |
| 诊断日志 | 临时目录 `mathcalc-ai.log`（`notebook ready`、`answer render`、AI 请求摘要、文件错误；不记 Key） |
| 笔记本文件 | 外部 `.mcalc`（`mathcalc.notebook` v1 JSON）；新建默认写 `~/MathCalc/`；旧内部库首次启动自动迁移 |

## 目录结构

```
MathCalc/
├── MathCalc.xcodeproj/              # 手写 pbxproj（objectVersion 90）+ 共享 scheme
├── MathCalc/
│   ├── App/MathCalcApp.swift / NotebookCommands.swift   # 多窗口 + 文件菜单（⌘N / ⇧⌘N / ⌘O / ⌘W）+ 旧库 / 配置迁移
│   ├── Core/                        # 只依赖 Foundation
│   │   ├── Tokenizer.swift / Parser.swift / Expression.swift / Builtins.swift / Evaluator.swift / MathEngine.swift   # 纯文本表达式引擎（保留）
│   │   ├── LaTeXParser.swift        # LaTeX 子集 → MathStatement / Expression
│   │   ├── WorkspaceEngine.swift    # 逐行环境、赋值、函数定义、needsAI/undefined/failure
│   │   ├── Fraction.swift           # 精确有理数
│   │   ├── ExactEvaluator.swift     # 精确值求值
│   │   ├── SymbolicSimplifier.swift # 本地多项式代数式化简（展开 / 合并同类项 / 有理系数 / 常数分母）
│   │   ├── ToolCatalog.swift        # 函数面板 / 大型运算面板目录（覆盖断言用）
│   │   ├── MathFormat.swift / MathError.swift
│   ├── Services/
│   │   ├── AIConfig.swift / DeepSeekClient.swift / AIPrompt.swift / AIResultParser.swift / AIService.swift
│   │   ├── AIChat.swift             # 追问记录 AIChatMessage（Codable：user/assistant + reasoning + date）
│   │   └── KeychainStore.swift / AILog.swift
│   ├── Notebook/
│   │   ├── NotebookStore.swift      # 单个窗口的会话：当前 .mcalc 自动读写 + 同目录列表 + 求值 + AI 状态 + 追问
│   │   ├── NotebookFiles.swift      # 外部文件：扫描目录 / 命名去重 / 读写校验 / 旧内部库迁移
│   │   ├── NotebookFormat.swift     # .mcalc 文档格式（JSON：title + lines + AI 结果/追问）
│   │   ├── NotebookView.swift       # WKWebView 桥接（含 insertTemplate / 切换文件重载）
│   │   └── NotebookController.swift # 工具面板 → 当前行插入
│   └── UI/
│       ├── ContentView.swift        # 三栏布局
│       ├── NotebookSidebar.swift    # 左栏：同目录 .mcalc 列表（切换 / 新建 / 打开 / 重命名 / 删除 / 在 Finder 中显示）
│       ├── AIPanelView.swift        # 右栏：答案 + 解答 + 思考过程 + 追问输入
│       ├── AIAnswerView.swift       # WKWebView 渲染 Markdown+KaTeX（可回报内容高度）
│       ├── AIFollowUpViews.swift    # 追问气泡 + 自适应高度回答视图 + 思考过程折叠
│       ├── FunctionPanelView.swift  # 底部左：函数面板（分类网格）
│       ├── OperationsPanelView.swift# 底部右：大型运算 + 常用 AI 运算
│       ├── ToolDockView.swift       # 底部工具坞（两面板并排）
│       ├── HelpView.swift           # 「怎么用」语法速查面板（怎么用 / ⌘/）
│       └── SettingsView.swift
├── Web/                             # 离线 Web 资源（folder reference）
│   ├── notebook.html / notebook.css / notebook.js
│   ├── answer.html / answer.css / renderer.js
│   └── vendor/
│       ├── mathlive/                # MathLive 0.111.4（mathlive.min.js、static.css、20 个 woff2 字体）
│       ├── katex/                   # KaTeX 0.19.1（min.js、min.css、字体）
│       ├── marked.umd.js            # marked 18.4.2
│       └── LICENSE-*.txt            # 三份 MIT 许可文本
├── Resources/
│   ├── AppIcon.icns                 # App 图标（含全尺寸）
│   ├── AppIcon-1024.png             # 1024 源图
│   └── Info.plist                   # CFBundleIconFile = AppIcon
├── Tests/
│   ├── main.swift                   # 核心 442 条
│   ├── ai-client/main.swift         # AI 客户端 95 条
│   ├── notebook-files/main.swift    # 笔记本格式 / 外部文件 44 条
│   ├── notebook-store/main.swift    # 笔记本会话 / 外部文件 81 条
│   └── web/                         # renderer.test.js / notebook_check.js / notebook_check.swift / wkcheck.swift
├── docs/PLAN.md                     # 方案与路线图（v1.1 补充 let 语法）
├── CHANGELOG.md
└── README.md
```

## 配置 AI

1. 打开设置（`⌘,`）：Base URL 默认 `https://api.deepseek.com`（或任意 OpenAI 兼容中转站，只填到域名或 `/v1`），模型默认 `deepseek-flash`。
2. 填 DeepSeek API Key →「保存到钥匙串」（服务名 `MathCalc.DeepSeek`）。
3. 在笔记本某行按 `⌘↩`。

ad-hoc 签名每次重编译都会变，重新构建后的 App 首次读钥匙串时系统可能再问一次授权，点「始终允许」即可。

## 已知边界（v1.1.1）

- **本地范围**：只做逐行求值、`let` 变量 / 函数定义、有理数精确值。普通 `=`、方程 / 不等式 / 求导 / 积分 / 化简 / 自然语言 / `\lim` `\sum` `\int` `\infty` `'` 等记法都引导给 AI；没有本地求解器（按讨论决定，能力面交给 LLM）。
- **精确值**：目前只覆盖有理数运算（含带精确值的变量，如 `let a = \frac{1}{3}`）；根号、π 的精确化简尚未实现。精确值（有理数分数）以主题色作为主答案，小数近似（12 位有效数字）以灰色小字附在下方；无精确形式时主题色显示小数近似。
- **旧草稿迁移**：v1.0.0 及以前的草稿里不带 `let` 的 `a = 3`、`f(x) = …` 在 v1.1.0 会按普通方程处理（提示交给 AI）；需要继续当定义用，请在行首补上 `let `。
- **多解不绑定**：`let x: x^2 = 4` 这类 AI 给出 `x = \pm 2` 的多解答案只显示在行尾（附中性提示「未绑定」），不会写入标量环境；唯一数值 / 表达式才可被下面的行引用。
- **函数库**：45 个内置函数（含别名，约 40 个实质函数）全部可在函数面板找到；大学阶段特殊函数（Γ、erf、Lambert W、Bessel、统计、数论等）待后续扩充。
- **AI 交互**：当前是「每行一次请求 + 笔记本上下文」，多轮追问（聊天线程）与流式输出尚未接入；模型回复若完全不是 JSON，则回退为原文解答显示。
- **左栏**：只有一本「草稿」（自动保存），多笔记本 / 多标签页、SwiftData 迁移未做。
- **普通 `y = x^2` / `f(x) = x^2`**：不会自动当成定义，会按方程交给 AI；要定义请写 `let f(x) = x^2`。表达式里没定义的变量按代数式符号化简显示，不再报「未定义」；`let` 右侧 / 函数体里的未定义变量仍提示未定义。
- 屏幕键盘已搁置（函数面板 / 大型运算面板承担了点击插入的角色）；旧符号栏已随旧输入框一起移除。

更完整的方案与路线见 [docs/PLAN.md](docs/PLAN.md)。
