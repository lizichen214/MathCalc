# 更新日志

## v1.6.0（2026-12-27）— 改为外部 `.mcalc` 文件模型（去掉导出 / 导入）

### 改动：数据永远是磁盘上的 `.mcalc` 文件
- **去掉内部库与「导出 / 导入」**：删除 `NotebookLibrary.swift`（`library.json` 共享库）和菜单 / 侧栏里的导出、导入项（`⌘S` 导出移除）。每个笔记本就是一个外部 `.mcalc` 文件，每次编辑自动写回磁盘，不再需要「保存 / 导出」。
- **启动欢迎页 / 未打开不能编辑**：启动与新建窗口默认停在欢迎页（`fileURL == nil`），点「新建文件」「打开文件…」或从侧栏选择文件后才进入编辑区；没有未落盘的空白编辑器，`handleSync` / `updateLatex` 在未打开文件时不生效。
- **默认位置 `~/MathCalc/`**：`⌘N` / 「新建文件」在当前文件夹创建「笔记本 N.mcalc」并立即写盘；启动恢复上次使用的文件夹（不自动打开文件）。
- **同目录文件列表（侧栏）**：扫描当前文件所在目录的全部 `.mcalc`（跳过隐藏文件、按自然排序，有效文件显示行数、坏文件标「无法读取」）；点击切换；在 Finder 里增删文件后切回 App 自动刷新（`didBecomeActive`）。当前文件被外部删除时回退到同目录可读文件，没有则回到空白。
- **双击直接打开**：`.mcalc` 文档类型角色由 Viewer 改为 Editor，仍注册 `com.mathcalc.notebook`；Finder 双击 / 「打开方式」通过 `.onOpenURL` 直接打开并加载到当前窗口。
- **打开选项**：`⌘O` / 侧栏文件夹按钮 / 侧栏菜单「打开 .mcalc…」弹 `NSOpenPanel`，选任意 `.mcalc`；打开后侧栏切到该文件所在目录。侧栏菜单 / 右键另有「在 Finder 中显示」。
- **保存快捷键**：`⌘S` 立即写回当前文件；`⇧⌘S` 另存为新的 `.mcalc` 并切换过去（保留原文件）；`Enter` 新建行与 `⌘↩` 交给 AI 前也会立即同步落盘（`Web/notebook.js` 的 `requestAI` 先 `scheduleSync(0)`）。
- **右键管理**：重命名直接改磁盘文件名（文件内 title 同步、重名自动加编号）；删除移到废纸篓（测试临时目录则直接移除）；删除当前文件（或外部删除当前文件）后回到欢迎页，不自动打开其他文件。
- **旧数据迁移**：首次启动把 v1.5.1 之前沙箱容器里的 `Application Support/MathCalc/library.json` 逐本写成 `~/MathCalc/*.mcalc`（重名自动编号、保留 AI 答案 / 解答 / 追问，保留原文件不删）；旧沙箱 plist 里的 AI 配置（baseURL / model / maxTokens / hasKey 缓存）搬到标准 UserDefaults。旧版自定义 `ai.model` 等不丢。
- **取消沙箱**：移除 `app-sandbox` / `network.client` / 用户选择文件权限设置，应用可直接读写磁盘上的 `.mcalc`；`Info.plist` 补充 Documents / Desktop / Downloads 用途说明。
- **Web 编辑 / AI / 求值逻辑不变**；`NotebookStore` 直接管理当前文件、目录扫描、重命名 / 删除 / 外部刷新与自动写回。`NotebookFiles` 提供扫描、命名去重、读写校验、旧库迁移（纯 Foundation，可离线断言）。

### 测试与版本
- 新增 `Tests/notebook-files/main.swift`：**44** 条（命名 / 去重 / 扫描排序 / 坏文件 / 读写往返 / 重复行 id 清理 / 空文件补行 / 旧库迁移与重复迁移 / 格式错误）。
- 重写 `Tests/notebook-store/main.swift`：**81** 条（欢迎页不可编辑 / 新建落盘 / 自动写回 / AI 结果写回 / 新建切换 / 新会话欢迎页 + 恢复目录 / 重命名当前与非当前 / 外部增删刷新 / 坏文件报错保留当前 / 跨目录 / 删除回欢迎页 / ⌘S 保存 / ⇧⌘S 另存为）。
- 既存：核心 442、AI 客户端 95、渲染器 19、笔记本页面 101 全部通过。
- 版本 **1.6.0（build 18）**。

### 打包安全修复（2027-01-01，源码同版本，仅重新打包）
- 关闭 Release 构建的调试符号剥离遗漏：`COPY_PHASE_STRIP` 为 `NO` 时 Xcode 会在主程序符号表保留本机绝对路径（`/Users/…/MathCalc/…/Objects-normal/arm64/*.o`）。Release 配置补 `DEPLOYMENT_POSTPROCESSING = YES`、`STRIP_INSTALLED_PRODUCT = YES`、`STRIP_STYLE = all`，重新构建后 `nm -ap` / `strings -a` 查不到 `/Users/`、`/private/var/folders/`。
- 关闭 `CODE_SIGN_INJECT_BASE_ENTITLEMENTS`：此前已去掉沙箱的 ad-hoc 签名会被 Xcode 注入 `com.apple.security.get-task-allow=true`（调试权限），现在签名不再携带任何 entitlements。
- 重打 DMG 并以 `-privacy-fixed.dmg` 上传替换原附件（原 `MathCalc-v1.6.0-macOS.dmg` 已删，旧直链 404）；功能与 build 号不变。打包核对清单见 `Application Projects/GitHub 开源发布隐私避坑指南.md`。

## v1.5.1（2026-12-27）— 修复：导出 / 导入无文件权限、⌘W 关不了窗口

### 修复 1：导出（⌘S / 侧栏「导出…」）保存失败，导入同样受影响
- 根因：App 启用了沙箱（`ENABLE_APP_SANDBOX = YES`），但工程没有申请「用户选择文件」权限，签名里缺少 `com.apple.security.files.user-selected.read-write`。`NSSavePanel` / `NSOpenPanel` 弹窗能出，但拿到 URL 后读写都被沙箱拒绝。
- 修复：Debug / Release 两个 target 配置都加上 `ENABLE_USER_SELECTED_FILES = readwrite;`，构建后签名 entitlements 已含 `com.apple.security.files.user-selected.read-write`。
- 导出流程：对面板返回的 URL 加 `startAccessingSecurityScopedResource()` 包裹，并在日志记录 `export ok / export fail`、`import ok / import fail`，方便后续排查。

### 修复 2：⌘W 关不了窗口
- 根因：`NotebookCommands` 用 `CommandGroup(replacing: .newItem)` 替换了系统默认的「新建 / 关闭」菜单组，连默认的「关闭窗口 ⌘W」一起删掉了（最小 App 探针验证：替换后 File 菜单只剩自定义项，无 Close）。
- 修复：在替换后的 `.newItem` 组里显式补回「关闭窗口 ⌘W」（`NSApp.keyWindow?.performClose(nil)`）；「怎么用」与 README 快捷键表补 `⌘W`。

### 版本 / 验证
- 版本 **1.5.1（build 17）**；全套测试通过：核心 442 · AI 客户端 95 · 渲染器 19 · 笔记本页面 101 · 笔记本格式 / 库 48 · 笔记本会话 36。
- 构建后检查 `codesign -d --entitlements`：含 `com.apple.security.files.user-selected.read-write`；已安装 `/Applications/MathCalc.app` 并启动。

## v1.5.0（2026-12-27）— 多笔记本 / 多窗口 / `.mcalc` 导入导出

### 多笔记本（侧边栏）
- 侧边栏不再只有「草稿」：列出本地库全部笔记本（标题 + 行数），点击切换；选中高亮。
- **⌘N 新建笔记本**（或侧栏标题右侧 `+` / 菜单）：默认名「笔记本 1、2…」，重名自动加编号；新建后立即出现在侧边栏并切换过去。
- 侧栏右键：**重命名…**（重名自动加编号、空白忽略）、**导出…**、**删除笔记本**（至少保留一本，删除前弹窗确认）。
- 切换笔记本时当前窗口的 `NotebookStore` 载入目标笔记本的行并重算；`NotebookView` 通过新 `reloadWeb` 回调让 Web `setLines` 整页重载并刷新输出；正在进行的 AI 请求自动取消。

### 多窗口
- `WindowGroup("MathCalc", id: "main")`：**⇧⌘N 新建窗口**（文件菜单「新建窗口」）。每个窗口有独立 `NotebookStore` / `AIService` / 选中笔记本，共享同一个 `NotebookLibrary`，编辑即落盘。
- 新窗口默认打开最近激活的笔记本（`lastActiveID` 持久化）。

### 本地库与旧草稿迁移
- 新增 `NotebookLibrary`（`@MainActor ObservableObject`）：库文件 `Application Support/MathCalc/library.json`（沙箱容器内）；`updateLines` 无变化时跳过写盘；支持 `createNotebook / renameNotebook / deleteNotebook / importNotebook / exportNotebook / setLastActive`。
- 首次启动若没有 `library.json`：把旧版 UserDefaults 草稿（`notebook.draft.lines.v1`，含行文本 / AI 答案 / 解答 / 追问）迁移成一本「草稿」；无旧草稿则建一本空「草稿」。
- `NotebookStore` 改造：`init(library:notebookID:)`、`notebookID`、`sessionToken`、`openNotebook(_:)`、`createAndOpenNotebook()`、`persistNow()`；持久化从 UserDefaults 改为写入共享库；`NotebookLine.record` ↔ `NotebookLineRecord` 转换保留 AI 字段。

### `.mcalc` 导入 / 导出
- 新增 `NotebookFormat.swift`：`.mcalc` = UTF-8 JSON 文档：
  `{"format":"mathcalc.notebook","version":1,"id":…,"title":…,"createdAt":…,"updatedAt":…,"lines":[{"id":…,"latex":…,"aiAnswerLatex"?:…,"aiSolution"?:…,"aiReasoning"?:…,"aiChat"?:[…]}]}`（ISO8601 日期、prettyPrinted + sortedKeys + 中文不转义）。
- 校验：空文件 `emptyFile`、缺/错 `format` → `notMathCalcFile`、版本不在 1…1 → `unsupportedVersion`、坏 JSON → `invalidJSON`（均为中文 `LocalizedError`）；缺省可选字段容错解码。
- 导入：分配新文档 id 与标题去重、重复行 id 重新分配、空 lines 补一条空行，不覆盖已有笔记本；导出保留标题 / 每行 LaTeX / AI 答案 / 解答 / 思考过程 / 追问。
- `Info.plist` 声明导出类型 `com.mathcalc.notebook`（`mcalc`，conforms `public.json`）+ `CFBundleDocumentTypes`。
- UI：**⌘O 导入**（`NSOpenPanel`）、**⌘S 导出当前笔记本**（`NSSavePanel`，文件名自动去 `/` `:`）；侧栏菜单 / 右键同样可导入导出；`.onOpenURL` 支持双击 / 打开方式导入；解析错误弹窗提示。
- 新 `NotebookCommands`（`NotebookActions` + `FocusedValues`）：文件菜单替换为「新建笔记本 ⌘N / 新建窗口 ⇧⌘N / 导入笔记本… ⌘O / 导出当前笔记本… ⌘S」，按当前窗口聚焦分派。

### 文档 / 帮助
- `HelpView` 第 7 节补 ⌘N / ⇧⌘N / ⌘O / ⌘S，新增第 8 节「多笔记本与 .mcalc 格式」；README 功能表、语义规则、快捷键、工程信息、目录结构、测试命令同步；CHANGELOG 本条目。

### 测试与版本
- 新增 `Tests/notebook-library/main.swift`：**48** 条（旧草稿迁移、本地库重开、新建默认名与重名编号、updateLines 持久化与幂等、重命名、导出 / 导入、重复导入编号、重复行 id 清理、空文件 / 错格式 / 未来版本 / 坏 JSON、空笔记本补行、删除规则、lastActive、`mcalc` 扩展名）。
- 新增 `Tests/notebook-store/main.swift`：**36** 条（store 初始打开、编辑落盘、新建并切换、reloadWeb 回调与聚焦、新本求值、AI 完成状态落盘与切回恢复、新窗口默认 lastActive、删除当前本 fallback、updateLatex 改定义重算）。
- 既存：核心 442、AI 客户端 95、渲染器 19、笔记本页面 101 全部通过。
- 版本 **1.5.0（build 16）**。

## v1.4.0（2026-12-26）— 联立大括号（Shift+Enter 展开，多式子联立交 AI）

### 新增：按 Shift+Enter 把当前行变成大括号方程组
- **交互**：普通行按 `Shift+Enter`：当前内容成为大括号第一条式子，下面新增一条空式子并聚焦；大括号内再按 `Shift+Enter` 在当前式子下方追加一条；`Tab` / `Shift+Tab` 在式子间切换焦点；空式子按 `Backspace` 删掉这一条，只剩两条时删掉空的收拢回普通单行（保留另一条）；`×` 删除/清空唯一行时联立块收拢为普通空行。`let` / `meet` 行按 `Shift+Enter` 不生效（保持定义语义）。普通 `Enter` 仍在大括号下方新建笔记本行。
- **存储**：每条式子是一个独立 MathLive 输入框，序列化为标准 `\begin{cases} 式子1 \\ 式子2 \end{cases}`；重新打开草稿时由 `splitSystemLatex` 还原成多条输入框（至少两条，保留尾部空行）。`Web/notebook.js` 新增 `splitSystemLatex / splitCasesBody / convertToSystem / addSystemField / removeSystemField / collapseSystem / clearSystemRow / createSystemBrace / createSystemField / focusFieldIn`；`valueOf` 优先按联立块序列化；`has-system` 行内不做 let / meet 关键字提升。`Web/notebook.css` 新增 `.system-brace`（SVG 花括号，等高拉伸）、`.system-fields`（竖排输入框）、`.line.has-system .line-input` 布局；`version = 5`。
- **解析与提示**：`LaTeXParser.parseStatement` 开头识别 `\begin{cases}…\end{cases}` → `.prose("联立式（大括号内多个式子同时成立），按 ⌘↩ 交给 AI")`；Web 提示显示 `⌘↩ 解联立式`（`needsAI` 且 `has-system` / hint 含「联立」）。`AIPrompt.systemGloss(for:)` 把联立式翻成人话（列出 1. xxx；2. xxx 并说明必须同时成立、解出全部未知数及 answer 格式），`messages` / `followUpMessages` 当前行均附带；system 提示新增「联立大括号」一节；`followUpSystem` 补一句联立语义。
- **帮助 / 文档**：`HelpView` 新增第 4 节「联立大括号（方程组）」+ 快捷键条目并顺延编号；README 功能表 / 一行能是什么 / 快捷键 / 版本更新。

### 测试与版本
- 测试：核心 **442** 条（+3：方程组 / 带空白 / 单条 cases → needsAI 联立）；AI 客户端 **95** 条（+10：联立人话解释逐条列出、系统提示、追问附带、不误判）；渲染器 19；笔记本页面 **101** 条（+17：Shift+Enter 展开 / 追加、SVG 花括号位置、空式子 Backspace、收拢保留内容、\begin{cases} 还原、⌘↩ 携带完整 cases LaTeX、`⌘↩ 解联立式` 提示、AI 答案渲染、let 行不参与）。
- 版本 **1.4.0（build 15）**；无头 WKWebView 版面测量：大括号高 92px、两条式子各 45px 竖排无重叠。

## v1.3.1（2026-12-25）— 给 AI 讲清楚 `let` / `meet` / 冒号自定义语法

### 修复：AI 收到 `let f(x) meet f(2x)=1` 时看不懂关键字
- 根因：当前行只发原始 LaTeX，system 提示对 `meet` 只有一句「通过含 A 的条件式求 A」，模型不知道 `meet` 是应用自定义关键字。
- **`AIPrompt.letGloss(for:)`**（Foundation-only 字符串解析，不依赖 Core）：把当前 let 行翻译成一句人话附在原式后面一起发给 AI：
  - `let A = B` → 「算出右边 B 的结果，并把它赋值给 A / 定义为函数 f(x)」；answer 给结果本身或 `A = 结果`。
  - `let A meet A* = B` / `let A: A* = B` → 「定义 A，使它满足条件式 A* = B；`meet` / `:` 是 MathCalc 自定义关键字，意为『使得 / 满足』，不是数学运算。等价于把 A* = B 看成关于 A 的方程 / 函数方程，解出 A」，并规定 answer 写成 `A = 结果` / `f(x) = 表达式`、多解全部列出。
  - 支持 MathLive 输出的 `\left( \right)` 与 `\,` 等间距命令归一化；`letx` 这类变量名不误判；非 let 行返回 nil。
- **system 提示重写 let 一节**：三种写法逐条配示例（`let x = \int_0^1 t^2 dt`、`let f(x) = d/dx(x^3)`、`let x meet x^2 = 4`、`let f(x) meet f(2x) = 4x + 1` → `f(x) = 2x + 1`、`let f(x) meet f(2x) = 1` → `f(x) = 1`），并说明上下文里的 let/meet 同义。
- 追问：`followUpMessages` 的当前行也附加 `letGloss`；`followUpSystem` 补一条 let/meet 语义说明。

### 测试与版本
- AI 客户端 **85** 条（+19：let 赋值 / meet 变量与函数 / 冒号 / `\left \right` / 函数赋值 / 非 let 不翻译 / 追问附带解释 / system 示例）。
- 版本 **1.3.1（build 14）**；构建无警告；已安装 `/Applications/MathCalc.app` 并启动。

## v1.3.0（2026-12-25）— 本地代数式化简 + 变量已定义也两行显示（化简式主 / 代入值副）

### 新增：本地多项式化简器 `SymbolicSimplifier.swift`
- 把含变量的表达式当**精确有理系数多项式**化简：展开括号、合并同类项、多项式整数次幂、除以非零常数；规范化输出降幂排列的 LaTeX（如 `x^{2} + 2x + 1`、`\frac{5}{6}x`、`2x + 1`、`ax + x`）。系数用 `Fraction` 精确计算，溢出 / 项数过多 / 指数 > 32 返回 nil；单次从未定义变量表达式化简，不写入环境。
- **策略（会就自己解，不会交 AI）**：变量未定义的普通表达式先本地化简，成功直接显示化简式（新 `LineOutcome.symbolic`）；符号分母（如 `\frac{x^2-1}{x-1}`）、根式、三角 / 对数、负 / 分数指数等返回 nil → `needsAI("化简代数式（含未定义变量：…）")`，行尾显示 **`⌘↩ 化简`**（不再显示「x 未定义」）。`let` 右侧 / 函数体里的未定义变量仍按 `undefined` 提示（必须求成数值）。
- **有定义变量也两行显示（同精确值 / 小数近似逻辑）**：新 `LineOutcome.symbolicValue(symbolicLatex:approximate:exactLatex:)`。表达式含用户变量且本地能多项式化简时：**主题色主行 = 不代入的化简式**，**灰色小字副行 = 代入后的数值**（有精确分数优先显示分数，否则小数）。例如 `let x = 2` 后 `(x+1)^2 - x^2` → 主 `2x + 1`、副 `5`；非多项式（如 `\sin x + 1`）退回原来的数值显示。
- **AI 化简提示**：`AIPrompt.messages(..., simplify: Bool = false)` 附加化简说明（字母是符号变量，不要以变量未定义拒绝；`answer` 给最简表达式，`solution` 给步骤）；`AIService.ask` 透传；`ContentView` 对 `needsAI 化简` / `symbolic` / `symbolicValue` / 文本含「化简」启用。
- Web：`notebook.js` 新增 `symbolic`（单行主题色化简式）与 `symbolicValue`（化简式 + 灰色副行；分数优先）渲染；`needsAI` 的 hint 含「化简」时显示 `⌘↩ 化简`；`NotebookView.outcomesJSON` / `NotebookStore.notebookContext` 同步新结果。
- 帮助 / 面板：`HelpView` 直接计算新增 `x^2+2x+1`、`\frac{x^2-1}{x-1}` 两例并说明两行逻辑；函数面板 `化简` tip 更新；`README` 表格与决策说明同步。

### 测试与版本
- 核心 **439** 条（+18：未定义变量本地化简 / 非多项式 fallback / 有定义变量两行显示 / 分数与精确分母 / 多变量 / 非多项式退回数值）；AI 客户端 **66** 条（+4：simplify 提示）；渲染器 19；笔记本页面 **84** 条（+11：symbolic + symbolicValue 主副行、颜色、精确分数优先、`⌘↩ 化简` 提示）。
- 版本 **1.3.0（build 13）**；构建无警告；已安装 `/Applications/MathCalc.app` 并启动。

## v1.2.0（2026-12-20）— 追问 AI（多轮对话实现）

### 新增：右侧面板围绕当前行「追问 AI」
- **多轮上下文**：每次追问发送 `system（老师接着讲：先结论后理由、不重讲整题、Markdown + \(...\) / \[...\] LaTeX、直接输出正文不走 JSON、不写客套）→ user（当前行 + 笔记本上下文）→ assistant（首轮答案 + 解答，现场拼装不重复存）→ 历史追问（user / assistant 交替）→ user（新问题）`。追问**不经过 JSON 模式**，直接返回 Markdown + LaTeX 正文。
- `AIService.followUp(problem:notebookContext:firstAnswer:firstSolution:history:question:) async throws -> ChatReply`：独立于首轮 `state`，不打断首轮解析；失败抛错，问题留在输入框可重试（不落库，避免重发同一句）；日志记 `followUp ok/fail` 摘要（不含正文）。
- **数据模型**：新增 `AIChat.swift` 的 `AIChatMessage`（`id / role / text / reasoning / date`，Codable）；`NotebookLine.aiChat` 存追问记录，首轮答案仍只在 `aiAnswerLatex / aiSolution / aiReasoning`；`SavedLine` 草稿持久化新增可选 `aiChat`（旧草稿兼容）；改字 / 重新生成首轮答案清空追问记录。
- **界面**（`AIPanelView` 重构 + 新 `AIFollowUpViews.swift`）：首轮解答、思考过程、复制按钮与追问气泡放进同一个滚动区，底部固定「追问 AI」标题行（轮数、清空聊天）与输入框（多行 1–4 行、回车 / 发送、发送中显示「回复中」）；用户气泡靠右中性浅底，AI 气泡靠左主题色浅底并用 `SelfSizingAnswerView`（`AIAnswerView` 新增 `onHeightChange` 回报内容高度）渲染 Markdown + KaTeX，推理模型回答带可折叠「思考过程（n 字）」；每条消息可单独删除；新消息 / 回复完成后自动滚到底部。空聊天时不会有占位气泡，生成首轮前面板说明里提示可以追问。
- **帮助**：「怎么用」中「交给 AI」一节补充追问说明。

### 测试与版本
- AI 客户端离线测试 **62** 条（+18：追问消息结构、system 规则、上下文 / 首轮答案拼装、历史顺序、新问题位置、无上下文 / 缺字段 / 空历史过滤、`AIChatMessage` JSON 往返与 `isUser`）；核心 421、renderer 19、笔记本页面 73 不变。
- 版本 **1.2.0（build 12）**；构建无警告；已安装 `/Applications/MathCalc.app` 并启动。

## v1.1.3（2026-12-20）— 修复：`log(底数, 真数)` 第一个数是底数

- **现象**：`log(9, 3)` 被算成 2（按 `log(真数, 底数)` 的顺序），与常见写法相反。
- **修复**：`Builtins.swift` 里双参数 `log` 改为 **args[0] = 底数、args[1] = 真数**：`log(9, 3) = log₉ 3 = 1/2`，`log(2, 8) = 3`；定义域报错分别检查真数（`log(2, 0)`）和底数（`log(1, 8)`、`log(-2, 8)`）。`LaTeXParser.parseFunctionCall` 的 `\log_{底数}(真数)` 下标展开同步改为 `[底数, 真数]`，`\log_{2}(8) = 3`、`\log_{9}(3) = 1/2` 仍正确。
- **提示**：函数面板 `log` 的 tip 与「怎么用」直接计算一节补充 `log(底数, 真数)` 说明。
- **测试**：核心 **421** 条（+6：`log(2, 8)=3`、`log(9, 3)=0.5`、`log(8, 2)=1/3`、底 / 真数定义域错误、LaTeX `\log_9(3)` 与 `\log(2,8)`/`\log(9,3)`）；AI 44 / renderer 19 / 笔记本 73 不变。版本 **1.1.3（build 11）**；已安装 `/Applications` 并启动。

## v1.1.2（2026-12-20）— `meet` 关键字样式：红色等宽粗体

- **`meet` 显示为红色关键字**：和 `let` 同一套样式（SF Mono/Menlo、800 粗体、浅色 `#d92d20` / 深色 `#ff453a`）。因为 `meet` 在式子中间，`Web/notebook.js` 把 `let` 行按顶层 `meet` 拆成「左输入框 | 红色 meet | 右输入框」，`valueOf` 发回 Swift / 保存草稿时拼回 `let 左边 meet 右边`。
- **交互**：在 `let` 行里敲出 `meet`（MathLive 可带或不带空格、括号 `\left(\right)` 归一）自动拆出关键字并把光标移到右框；右框行首按 `Backspace` 或点击红色 `meet` 取消条件拆分、把两边拼回一个输入框；非 `let` 行里的 `meet`、等号右边的 `meet` 不当作关键字；`⌘↩` / 面板插入模板 / 键盘事件对左右两框都生效（按当前聚焦的那个框）。
- **样式**：等宽字体与红色复用 `--keyword` 主题变量；左右两段 MathLive 输入框按内容自适应宽度，紧凑排成 `let f(x) meet f(2x)=1`。
- **帮助**：「怎么用」快捷键一节新增「点击红色 meet」条目。
- **测试**：笔记本页面 **73** 条（+20：meet 拆分 / 顺序 / 红粗等宽断言、键入自动拆分、右框 Backspace 合并、点击取消、非 let / 等号右边不拆、⌘↩ execute 带完整 `let … meet …`）；核心 415 / AI 44 / renderer 19 不变。版本 **1.1.2（build 10）**；已安装 `/Applications` 并启动。

## v1.1.1（2026-12-20）— 修复：`let` 前缀删不掉

- **现象**：行首红色 `let` 是 MathLive 之外的独立前缀；光标在行首按 `Backspace` 不会删它，空内容的 let 行在只有一行时也删不掉（多行时会直接删整行）。
- **修复**：`Web/notebook.js` 的 `handleKeyDown` 在 `Backspace` 时先判断：若该行是 `is-let` 且（内容为空 或 选区收起且光标在位置 0），则取消 let 定义模式（`deactivateLet`），**不删公式、不删行**；光标不在行首时交给 MathLive 正常删字符；点击红色 `let` 取消的方式保留。
- **测试**：笔记本页面 **53** 条（+5：行首 Backspace 删 let 保留公式、空内容 let 行不删行、光标不在行首时不删 let）；核心 415 / AI 44 / renderer 19 不变。版本 **1.1.1（build 9）**；已安装 `/Applications` 并启动。

## v1.1.0（2026-12-20）— let 定义语法 + 怎么用语法速查

### 新增：`let` 语句，彻底分开「赋值」与「解方程」
- 三种写法：`let A = B`（不带冒号必须直接接 `=`）、`let A: A* = B`、`let A meet A* = B`（后两种等价，A* 是含 A 的条件式，允许 A 参与部分运算，如 `f(2x)`、`f'(x)`）。
- **普通 `=` 一律按方程处理**（交给 AI），不再隐式赋值 / 定义函数：
  - `x = 2·9+4` → 「方程，按 ⌘↩ 交给 AI；要定义变量或函数，请用 let 开头」
  - `f(x) = x^2 + 2x` → 方程，不再是函数定义；`let f(x) = x^2 + 2x` 才是。
- 左端 A 只允许变量名（`x`、`y`、`z`、`x_1`）或函数定义（`f(x)`、`f(t)`、`g(x)`、`f(x, y)`）；`2x`、`f(2x)`、`f'(x)`、`3f(x)`、`f(f(x))` 明确报「let 左边不合法」并给出合法示例。内置名不可重定义、参数不能重复、`f()` 无参数不合法。
- `let` 只能出现在行首，且是保留字：出现在式子中间（`x + let`、`let x = let`）报「let 只能写在行首」；`let` 单独一行视为空。
- **AI 回填定义**：`let` 右边本地算不了（求导 / 积分 / 中文等）时先提示 `⌘↩ 交给 AI 完成定义`；`WorkspaceEngine.evaluate(lines:aiAnswers:)` 接收每行已完成的 AI 答案，`LaTeXParser.definitionRHS` 从 `2x`、`x = \frac{1}{3}`、`f(x) = 2x` 等答案里取出右边表达式并绑定变量 / 函数；`NotebookStore.finishAI` 完成后立即重算，下面各行随之可用。AI 答案无法绑定（如多解 `x = \pm 2`、左端对不上）时给中性的 `.unbound` 说明（答案照常显示，不标红错误、不写进环境）。
- 解析器增强：词法新增 `:` / `\colon` token；`\frac{d}{dx}` 这种不带 `\mathrm` 的导数分式也识别为求导 → needsAI。

### 新增：行首 `let` 关键字样式
- MathLive 里不保存 `let`：JS 把行首 `let` 拆成独立的红色、等宽/编程字体、800 粗体前缀（浅色 `#d92d20` / 深色 `#ff453a`，SF Mono/Menlo），MathLive 只编辑后面的数学内容；`valueOf` 发回 Swift / 保存草稿时拼回 `let …`，`setLines` 加载时再拆开。
- 在 MathLive 行首键入 `let`（`l`→`le`→`let`）会自动提升为前缀并清空输入框里的 let；点击红色 `let` 可取消该行定义模式；出现在行中不提升，按普通内容交给引擎报违规。
- AI 完成 / 失败状态：`let` 定义行 AI 完成时行尾显示主题色答案；若附带 failure / undefined / unbound 结果，在答案下方显示原因（红 / 橙 / 灰中性）。

### 新增：「怎么用」语法速查（标题栏问号 / `⌘/`）
- `HelpView` sheet：六类语法（`let` 定义、`let` 约束定义、普通 `=` 是方程、本地直接计算、交给 AI、操作与快捷键），代码示例用等宽字体、`let` 前缀红色粗体；后续新增语法继续往里加条目。
- 标题栏新增「怎么用」按钮（⌘/）；副标题改为「Enter 换行 · ⌘↩ 交给 AI · let x = … 定义」。

### 测试与版本
- 核心 **415** 条（+44：let 合法/非法左端、冒号 / meet 等价、无空格 meet、AI 回填、多解 unbound、全等号关系提示等）；AI 客户端 **44** 条（+6：let 提示词约定）；渲染器 **19** 条；笔记本页面 **48** 条（+13：let 前缀拆分、颜色/粗体/等宽断言、键入提升、点击取消、行中不提升、AI 完成 / unbound 渲染；颜色断言兼容浅色/深色外观）。
- 版本 **1.1.0（build 8）**；构建无警告；codesign / sandbox / network.client 通过；已安装 `/Applications/MathCalc.app` 并启动（启动日志 `notebook ready`）。

## v1.0.0（2026-12-20）— 正式版：函数面板 + 大型运算面板 + App 图标

### 新增：函数面板（底部左侧）
- 分类网格列出**全部本地可计算的 45 个内置函数**与 4 个常量：三角 / 反三角 / 双曲 / 对数与指数 / 根式 / 取整与符号 / 最值 / 数论与组合 / 常量。
- 点击按钮通过 `NotebookController` → `NotebookView.insertTemplate` → JS `notebook.insertTemplate`，在当前聚焦行**光标处**插入 MathLive 模板（`#?` 变为可填占位框），插入后自动同步。
- 目录数据 `ToolCatalog`（纯 Foundation）：每个函数条目含 `label / insertLatex / tip / covers / arguments`；离线断言「`covers` 并集 == `Builtins.functions.keys`」「模板占位符数 == 参数数」「填满后可求值」。

### 新增：大型运算面板（底部右侧，可 ⇧⌘T 隐藏）
- **大运算符**（8）：定积分、不定积分、导数、二阶导、偏导数、极限、求和、求积；插入标准 LaTeX 模板。
- **常用 AI 运算**（8）：解方程、解不等式、方程组、化简、因式分解、展开、隐函数求导、泰勒展开；插入后填好按 `⌘↩` 交给 AI。
- 解析器增强：`\operatorname{name}` 支持（如 `\operatorname{atan2}`、`fact`、`nCr`）；导数记法 `\frac{\mathrm{d}}{...}` / `\frac{\partial}{...}` 直接判 `needsAI`（提示「求导」）；含 `\placeholder{}` 的未填完模板行视为空，不再闪红错。

### 新增：App 图标与 Info.plist
- 设计并生成 **App 图标**：蓝色渐变圆角方 + 细网格 + 白色纸页卡片，深蓝 `∑` 主符号、橙色 `x²`、左上蓝色 `π` 徽标、右上金色 AI 星芒。
- 源图 `Resources/AppIcon-1024.png`，`iconutil` 生成全尺寸 `Resources/AppIcon.icns`；pbxproj 加入 Resources、`CFBundleIconFile = AppIcon`。
- 改用显式 `Resources/Info.plist`（`GENERATE_INFOPLIST_FILE = NO`），因为生成的 plist 不含 `CFBundleIconFile`。

### 界面
- `ContentView` 改为「上方三栏 + 底部工具坞」：`ToolDockView` = `FunctionPanelView`（宽 360）| `OperationsPanelView`；窗口最小 1040×620，默认 1240×800。
- 标题栏新增「隐藏/显示工具面板」按钮（`⇧⌘T`）。

### 验证
- 核心 **371**（新增 112：目录覆盖、模板可算/可交 AI、`\operatorname`、占位符空结果）、AI 客户端 **38**、渲染器 **19**、笔记本页面 **35**（+4：`insertTemplate` 插入函数/分式/中文模板与占位框）。
- 版本 **1.0.0（build 7）**；构建无警告，codesign 与 entitlements 通过；已安装 `/Applications` 并启动；`CFBundleShortVersionString = 1.0.0`、`CFBundleIconFile = AppIcon`。

## v0.2.3（2026-12-20）

### 调整：精确值与小数近似的主次对调
- 更正：最初把「主题色答案 + 灰色精确值」写反了，改为**精确值作主答案**。
- **有精确值**（如有理数分数 `\frac{3}{4}`）：右下角**主题色**大字显示精确值，下方**灰色小字**显示小数近似 `0.75`。
- **无精确形式**（如 `\sqrt{2}`）：右下角**主题色**直接显示小数近似，不显示第二行。
- 数据字段：`WorkspaceEngine.LineOutcome.value` 不变；`NotebookView.outcomesJSON` 改为输出 `approxLatex` + `exactLatex`；`notebook.js` 渲染主/次行；CSS `.output-exact` → `.output-approx`。
- **测试**：笔记本页面 **31** 条（新增主答案为精确值、灰色为近似小数、颜色断言、无精确值场景）。核心 259 / AI 38 / 渲染器 19 全过。
- 版本升至 **0.2.3（build 6）**；已安装 `/Applications` 并启动。

## v0.2.2（2026-12-20）

### 修复：MathLive 紧凑分式 `\frac12` 报「缺少左花括号 {」
- **根因**：在 MathLive 里按 `/` 会插入分式模板；填好后 MathLive 序列化时省略单 token 参数的花括号，输出 `\frac12+\frac14`（TeX 标准简写）。原解析器在 `\frac` 后强制要求 `{`，因此报错。
- **修复**：`LaTeXParser.normalizeCompactCommands` 在词法分析前按 TeX 规则补齐 `\frac` / `\dfrac` / `\tfrac` / `\cfrac` 的两个参数：`{...}` 组、单个字符、或控制序列（`\pi`）；支持 `\frac12`、`\frac1{2}`、`\frac 1 2`、`\frac\pi2`、嵌套 `\frac\frac123`。避免 `12` 被词法器并成数字 12。
- 顺带 `stripPlaceholders`：丢掉 MathLive 编辑中留下的 `\placeholder{}`，输入未完成的分式时不再闪「未知命令：\placeholder」。
- **测试**：核心引擎 **259** 条（新增 12 条紧凑分式 / 占位符断言）。其余 38 / 19 / 26 全过。
- 版本升至 **0.2.2（build 5）**；已安装 `/Applications` 并启动。

## v0.2.1（2026-12-20）

### 修复：行答案「时有时无」+ AI 答案不显示在行尾
- **根因**：JS `crypto.randomUUID()` 生成**小写**行 id，Swift `UUID.uuidString` 回传**大写**；按 Enter 新建的行在 `applyOutcomes` 里匹配不到 DOM 行（CSS 属性选择器区分大小写），导致该行的本地答案、AI 运行中状态、AI 答案都不渲染；重启后这些行由 Swift 以大写 id 写入 `setLines`，答案又出现。
- **修复**：`notebook.js` 增加 `normId()`，`setLines` / `applyOutcomes` / `rowFor` / `focusLine` / `setFocused` / `outcomes` 键统一小写；DOM `data-id` 一律小写，Swift 大小写混传都能匹配。
- **AI 答案放到每行结尾**：行 id 匹配修复后，AI `done` 的主题色答案稳定显示在该行右下角；右栏仍保留解答与思考过程。
- **AI JSON 容错**：`AIResultParser` 增加 `repairJSONEscapes`：修复模型常犯的单反斜杠 LaTeX（`\frac`、`\approx`、`\left`、`\neq` …）与字符串内裸换行；合法 JSON 的 `\n` + 英文不误伤。`AIPrompt` 明确要求答案必填（中文用 `\text{...}`）、JSON 反斜杠写成两个，示例改为合法写法。
- **测试**：AI 客户端 **38** 条（新增单反斜杠 JSON / 换行 / 提示词断言）；笔记本页面 **26** 条（新增行 id 大小写归一断言）。核心 247、渲染器 19 仍全过。
- 版本升至 **0.2.1（build 4）**；已安装 `/Applications` 并启动。

## v0.2.0（2026-12-20）

### 重做输入层：多行 LaTeX 笔记本
- **彻底移除旧单行输入界面**：删除 `MathInputView`、`MathInputController`、`KeypadView`、`VariableEditor`、`ResultPanel`、`HistorySidebar`、`HistoryStore`、`CalculatorViewModel`、`FlowLayout`。
- 中间栏改为 WKWebView 内的多行 LaTeX 笔记本：`Web/notebook.html` + `notebook.css` + `notebook.js`。
  - 每行 = `<math-field>`（MathLive 0.111.4，MIT，离线打包：min.js + static.css + 20 个 woff2 字体）：左上角所见即所得输入，输出 LaTeX。
  - 输出区在右下角、右对齐：**主题色 KaTeX 答案**；有精确值时在下方附**灰色精确分数**（如 `\frac{5}{6}`）；定义行（赋值 / 函数定义）不显示输出。
  - `Enter` 新建下一行并聚焦；空行 `Backspace` 删除并回到上一行；行右侧 `×` 删除；`⌘↩` 把当前行交给 AI；点击 `⌘↩ 交给 AI` 提示也可触发；输入防抖 70ms 后同步。
- Swift 桥接：`NotebookView`（`WKScriptMessageHandler`：`ready` / `sync` / `focus` / `execute`，Swift → JS：`setLines` / `applyOutcomes`）；`NotebookStore` 维护行模型、调用引擎、保存到 UserDefaults（`notebook.draft.lines.v1`，含每行文本与 AI 结果），重启恢复。
- 左栏改为 `NotebookSidebar`（笔记本列表：「草稿」+ 行数；多本 / 多标签留给以后）。

### 新增本地核心（Core，纯 Foundation）
- `LaTeXParser.swift`：LaTeX 子集 → `MathStatement` / `Expression`：`\frac`、`\sqrt[n]{}`、`\left…\right`（含 `\left|x\right|` → `abs`）、`^` 上下标、`\cdot` `\times` `\div`、`\le` `\ge` `\ne`、`\pi` `\tau` `\phi`、希腊字母变量、`\log_{2}(8)`（底数下标）、`\sin` / `\ln` 等函数（可带或不带括号）、`x_1` / `x_{12}` 下标变量、隐式乘法。
  - 语句分类：`name = expr` 赋值；`name(p1, p2) = expr` 函数定义（普通括号与 `\left(\right)` 均可）；其它关系式 → `relation`（交给 AI）；中文 / `\lim` `\sum` `\int` `\infty` `'` 等 → `prose`（交给 AI）；未知命令 → `failure`；内置名不可重定义。
- `WorkspaceEngine.swift`：逐行环境（变量 + 用户函数 + 精确变量），`LineOutcome`：`empty / definition / value(approximate, exactLatex) / needsAI / undefined / failure`；删行 / 改行后整体重算；参数可遮蔽外层变量，函数体可见外层变量；递归深度上限 64。
- `Evaluator` 支持用户自定义函数调用与 `Expression.constant(name:value:)`（常量与有理数区分，避免把 π 当分数）。
- `Fraction.swift` + `ExactEvaluator.swift`：有理数精确运算（十进制文本 / 分数 / 加减乘除 / 整数幂 / 百分号 / 阶乘，溢出返回 nil），变量精确值带入环境（`a = \frac{1}{3}` → `a + \frac{1}{3}` 精确 `\frac{2}{3}`）。
- `MathFormat.latex(_:)`：科学计数法转 `m\times 10^{e}`。

### AI：JSON 答案 + 解答、笔记本上下文
- `AIPrompt`：系统提示要求只输出 JSON `{"answer":"…LaTeX…","solution":"…Markdown+LaTeX…"}`；用户消息带「笔记本上下文」（各行 LaTeX 与结论摘要）+「当前行」。
- 新增 `AIResultParser`：解析 JSON，兼容 ```` ```json ```` 围栏、前后夹说明文字、缺字段、answer 带 `$` / `\( \)` / `\[ \]` 定界符；完全非 JSON 时回退原文作解答。
- `AIService.Answer` 改为 `answerLatex + solution + raw + reasoning`；`ask(problem:notebookContext:targetLineID:)`，记录 `targetLineID` 供写回对应行（Key 缺失 / HTTP 错误同样走 `failed` 写回）。
- 右栏 `AIPanelView` 重写：按当前选中行的 AI 状态显示（idle 引导 + 一键按钮 / running 取消 / done 解答 WebView + 思考过程折叠 + 复制 / failed 重试）；解答文档顶部附「**答案**：\(...\)」。

### 工程
- 离线打包 MathLive 0.111.4（MIT，`Web/vendor/mathlive/`，另附 `LICENSE-mathlive.txt`）；Web 目录现约 1.8 MB。
- 版本升至 **0.2.0（build 3）**；测试脚本新增 `Tests/web/notebook_check.swift` + `notebook_check.js`（无头 WKWebView 冒烟）。

### 验证
- 核心引擎测试 **247** 通过 / 0 失败（新增 LaTeX 语法、赋值与函数定义、删行重算、未定义、needsAI/failure 分类、有理数精确值约 83 条）。
- AI 客户端离线测试 **29** 通过 / 0 失败（新增 JSON 解析 9 条 + 新提示词结构 6 条）。
- Web 渲染器 Node 测试 **19** 通过 / 0 失败。
- 笔记本页面冒烟（无头 WKWebView，加载 App 包内 `notebook.html`）**24** 通过 / 0 失败：MathLive 输入回读、主题色答案与灰色精确值、定义行无输出、Enter 新增行、⌘↩ 发出 execute、空行 Backspace 删除、AI 各状态渲染、删除按钮、桥接消息。
- 构建通过（无警告）；已安装 `/Applications/MathCalc.app`（版本 0.2.0，codesign 通过，entitlements 正常，无隔离属性）；启动后进程存活，容器日志出现 `notebook ready lines=1`。

### 已知边界
- 精确值仅有理数；根号 / π 精确化简未做。
- AI 仍是每行一次请求（带上下文），多轮聊天线程 / 流式输出未做；持久化暂用 UserDefaults（SwiftData 迁移待做）。
- 函数库仍为基本初等函数；大学阶段特殊函数待扩充。

## v0.1.1（2026-12-20）

### 修复
- **AI 回答渲染**：右侧面板不再直接显示 `\[ ... \]`、`\( ... \)`、`\cos`、`\approx` 等 LaTeX 原文。
  - 新增离线 `Web/` 资源（KaTeX 0.19.1 + marked 18.4.2，均 MIT，含许可文本与 20 个 woff2 字体，共约 664 KB），以 folder reference 整体拷入 `Contents/Resources/Web/`。
  - `Web/renderer.js`：先抽取 `\[...\]`、`\(...\)`、`$$...$$`、`$...$` 数学片段为占位符 → marked 解析 Markdown（GFM 表格、列表、加粗、代码块、`breaks`）→ KaTeX 渲染回填；围栏代码块内的 `$` 不参与公式抽取；公式语法错误或渲染异常时回退显示原文，不崩溃。
  - `Web/answer.html` + `answer.css`：浅色/深色自适应（`prefers-color-scheme`）、透明背景、独立公式块可横向滚动。
  - `AIAnswerView.swift`：`WKWebView` 封装，`loadFileURL` 加载包内页面，`window.renderAnswer(markdown)` 渲染并把 `{ok, mathCount, htmlLength}` 摘要写入 `mathcalc-ai.log`；链接点击交给系统浏览器打开。
  - `AIPanelView`：正文区域换成渲染视图，思考过程改为 WebView 下方可折叠区域（限高滚动），复制仍复制原始 Markdown/LaTeX 文本。
  - `AIPrompt`：提示词统一要求 Markdown 排版，公式行内写 `\( ... \)`、独立成行写 `\[ ... \]`。
- 移除结果卡片里的示例式子按钮。

### 工程
- `project.pbxproj` 增加 `Web` 目录的 folder reference 与 Resources 构建文件；版本号升至 **0.1.1（build 2）**（Debug/Release 各一处，已核验）。
- 测试脚本入库：`Tests/ai-client/main.swift`（15 条）、`Tests/web/renderer.test.js`（19 条，Node）、`Tests/web/wkcheck.swift`（无头 WKWebView 实测）。

### 验证
- 核心引擎测试 164 通过 / 0 失败；AI 客户端离线测试 15 通过 / 0 失败；Web 渲染器 Node 测试 19 通过 / 0 失败。
- 无头 WKWebView 加载 App 包内 `Web/answer.html` 实测：`{"ok":true,"mathCount":4,"htmlLength":6896}`，`#content .katex` 4 个、`.katex-display` 2 个、`<strong>` 1 个、可见文本不含原始 LaTeX、内容区有非零高度。
- `xcodebuild` Release 构建通过；`codesign --verify --deep --strict` 通过；entitlements 含 `app-sandbox` + `network.client`；App 启动后进程存活。

## v0.1.0（2026-12-20）— M0 工程框架

### 新增
- 新建 macOS 原生工程 `MathCalc.xcodeproj`（objectVersion 90，同步源码文件夹，共享 Scheme），Bundle ID `devplaceholder.TBPN5196.mathcalc`，最低系统 macOS 15.0，沙箱 + 网络客户端权限。
- **本地计算引擎（Core，纯 Foundation）**：Tokenizer / Parser（递归下降）/ Expression AST / Builtins / Evaluator / MathEngine 门面。
  - 四则、`^`/`**`、`!`、`%`、括号、隐式乘法、科学计数法。
  - **标识符规则**：连续字母默认按单字母拆成变量相乘（`xy` → x·y、`2xy` → 2·x·y、`xy^2` → x·y²）；只有整体是已知函数/常量名（`sin`、`sinh`、`log2`、`pi`、`e`、`tau`、`phi`…）才整体识别；已知名字可作前缀整体取出（`pix` = π·x、`xsin(x)` = x·sin(x)）；字母后跟数字/下划线视为下标变量（`x1`、`x_1`）；移除单字母函数别名 `C` / `P`（改用 `nCr` / `nPr`），保证所有单字母都能作变量；裸函数名（`sin`、`sinx`）给出「后面要跟括号」的中文提示。
  - Unicode 符号：`× ÷ − π ≤ ≥ ≠`、全角括号与逗号、上标 `x²` / `2¹⁰` / `x⁻¹`。
  - 常量 `pi` `e` `tau` `phi`；约 40 个函数（三角/反三角/双曲、对数族、根式、取整、最值、数论、组合）。
  - `functionNeedsParentheses`：裸函数名提示补括号。
  - 定义域检查与中文错误消息（带 1-based 字符位置）。
  - `Evaluation` 五种状态：`empty` / `value` / `needsVariables` / `deferred` / `failure`；含等号或不等号自动进入 `deferred` 并引导 AI。
- **界面**：三栏布局（历史侧栏 230pt · 主列 · AI 面板 360pt）。
  - `MathInputView`：AppKit `NSTextView` 封装，`Enter` 提交、`Shift+Enter` 换行、禁用智能引号/破折号/拼写纠正、启动自动聚焦。
  - `KeypadView`：函数行 + 运算符行流式符号栏，点击在**光标处**插入（`MathInputController`）。
  - `VariableEditor`：自动识别自由变量，逐个赋值实时求值，非法值红框。
  - `ResultPanel`：按 5 种状态渲染（已移除示例式子按钮）。
  - `HistorySidebar`：本地 / AI 历史（最多 100 条，UserDefaults 持久化），点击载回输入，清空前确认。
- **AI 层**：
  - `DeepSeekClient`：OpenAI 兼容 `/chat/completions`，URL 归一化（去尾斜杠、不重复拼 `/chat/completions`）。
  - 解析 `content` 与 `reasoning_content`；空正文 + `length` 单独报错并提示调大 `max_tokens`。
  - `AIService`：idle / running / done / failed 状态机，支持取消、重试。
  - `AIPrompt`：精简系统提示词，本地数值结果作为参考附入用户消息。
  - `KeychainStore`：API Key 存钥匙串（`MathCalc.DeepSeek`），`hasKey` 走 UserDefaults 缓存，不在视图 body 里读钥匙串。
  - `AILog`：写沙箱容器 `tmp/mathcalc-ai.log`。
- **设置窗口（⌘,）**：Base URL、模型 ID、API Key 保存/清除、钥匙串状态。
- 快捷键：`Enter` 计算、`⌘↩` AI 解析、`⇧⌘A` 开关 AI 面板、`⌘,` 设置。
- 文档：`README.md`、`docs/PLAN.md`（方案、路线图、待讨论问题）。

### 测试
- `Tests/main.swift` 核心引擎离线断言 164 条全部通过（含标识符拆分 20 余条：`xy`、`2xy`、`x1/x_1`、`pix`、`xsin(x)`、`xsinh(x)`、`sinx` 报错、单字母 `C`/`P` 可作变量等）。
- AI 客户端离线测试 15 条全部通过（URL 归一化、reasoning 解析、空正文错误、错误消息提取、提示词拼装）。
- `xcodebuild -configuration Release` 构建通过（无编译警告）；`codesign --verify --deep --strict` 通过；entitlements 含 `app-sandbox` 与 `network.client`；App 启动后进程存活、无崩溃报告。

### 已知事项
- 仅小数近似（12 位有效数字），无精确分数/根号。
- `%` 为字面除以 100；隐式乘法与 `*` 同级左结合。
- 方程、不等式、函数分析、微积分尚无本地实现（由 AI 面板兜底）。
- 未设置 App 图标；AI 暂无流式输出与多轮上下文。
