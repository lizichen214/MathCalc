import Foundation
import Combine

enum LineAIStatus: String, Codable {
    case idle
    case running
    case done
    case failed
}

struct NotebookLine: Identifiable, Equatable {
    let id: UUID
    var latex: String = ""
    var outcome: LineOutcome = .empty
    var aiStatus: LineAIStatus = .idle
    var aiAnswerLatex: String?
    var aiSolution: String?
    var aiReasoning: String?
    var aiError: String?
    /// 围绕这一行首轮 AI 解答的追问记录（用户问 / AI 答，交替）
    var aiChat: [AIChatMessage] = []

    mutating func resetAI() {
        aiStatus = .idle
        aiAnswerLatex = nil
        aiSolution = nil
        aiReasoning = nil
        aiError = nil
        aiChat = []
    }
}

extension NotebookLine {
    /// 转成写进 `.mcalc` 文件的存储记录（只留文本与 AI 结果，不含运行时求值状态）
    var record: NotebookLineRecord {
        NotebookLineRecord(
            id: id,
            latex: latex,
            aiAnswerLatex: aiAnswerLatex,
            aiSolution: aiSolution,
            aiReasoning: aiReasoning,
            aiChat: aiChat.isEmpty ? nil : aiChat
        )
    }

    init(record: NotebookLineRecord) {
        self.init(id: record.id, latex: record.latex)
        aiAnswerLatex = record.aiAnswerLatex
        aiSolution = record.aiSolution
        aiReasoning = record.aiReasoning
        aiChat = record.aiChat ?? []
        aiStatus = (record.aiSolution != nil || record.aiAnswerLatex != nil) ? .done : .idle
    }
}

/// 单个窗口的笔记本会话：当前打开的 `.mcalc` 文件 + 同目录文件列表 + 本地求值 + AI 状态。
/// 数据始终存在外部文件里：每次编辑自动写回当前 `.mcalc`；切换文件只换当前窗口的文档。
@MainActor
final class NotebookStore: ObservableObject {
    static let lastDirectoryKey = "workspace.lastDirectoryURL"

    @Published private(set) var lines: [NotebookLine] = []
    @Published var activeLineID: UUID?
    /// 当前 `.mcalc` 文件；nil 表示还没有落盘的空白笔记本（首次编辑会自动创建文件）
    @Published private(set) var fileURL: URL?
    /// 当前文件所在的目录（侧栏扫描该目录下的全部 `.mcalc`）
    @Published private(set) var directory: URL
    /// 同目录的 `.mcalc` 文件列表
    @Published private(set) var files: [NotebookFileEntry] = []
    /// 文件打开 / 保存错误的提示（ContentView 弹窗后清空）
    @Published var errorMessage: String?
    /// 切换文件时自增（另有 `reloadWeb` 回调让 Web 整页重载）
    @Published private(set) var sessionToken = UUID()

    /// 把最新状态推给 Web 笔记本（由 NotebookView 注入）
    var pushToWeb: (([NotebookLine]) -> Void)?
    /// 切换文件后让 Web 整页重载所有行（由 NotebookView 注入）
    var reloadWeb: (([NotebookLine], UUID?) -> Void)?

    private let engine = WorkspaceEngine()
    private let defaults: UserDefaults
    private var documentID = UUID()
    private var documentCreatedAt = Date()

    /// 启动时默认不打开任何文件（欢迎页：新建 / 打开 / 从侧栏选择）；只恢复上次使用的文件夹。
    init(directory: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var initialDirectory = directory ?? NotebookFiles.defaultDirectory
        if directory == nil,
           let saved = defaults.string(forKey: Self.lastDirectoryKey),
           FileManager.default.fileExists(atPath: saved) {
            initialDirectory = URL(fileURLWithPath: saved, isDirectory: true)
        }
        self.directory = initialDirectory
        try? NotebookFiles.ensureDirectory(initialDirectory)
        files = NotebookFiles.scan(directory: initialDirectory)
        fileURL = nil
        lines = []
        activeLineID = nil
    }

    var currentTitle: String {
        fileURL.map { NotebookFiles.title(for: $0) } ?? "未打开文件"
    }

    var lineCount: Int { lines.count }

    var activeLine: NotebookLine? {
        guard let activeLineID else { return nil }
        return lines.first { $0.id == activeLineID }
    }

    // MARK: - 打开 / 新建 / 切换 / 删除

    /// 打开一个 `.mcalc` 文件（同目录的其他文件随之出现在侧栏）；失败保留当前文档并报错。
    func openFile(_ url: URL) {
        let target = url.standardizedFileURL
        if target == fileURL?.standardizedFileURL {
            refreshFromDisk()
            return
        }
        guard FileManager.default.fileExists(atPath: target.path) else {
            report(message: "找不到文件：\(target.lastPathComponent)")
            return
        }
        if fileURL != nil { persist() }
        if !tryLoad(url: target, notifyWeb: true) {
            // 保留当前文档
        }
    }

    /// ⌘N：在当前目录新建一本 `.mcalc` 文件并立即打开。
    @discardableResult
    func createAndOpenNotebook() -> URL? {
        do {
            try NotebookFiles.ensureDirectory(directory)
            let title = NotebookFiles.nextDefaultTitle(in: directory)
            let url = NotebookFiles.uniqueURL(forTitle: title, in: directory)
            let doc = NotebookDocument(title: NotebookFiles.title(for: url), lines: [NotebookLineRecord(latex: "")])
            try NotebookFiles.write(doc, to: url)
            apply(doc: doc, url: url, notifyWeb: true)
            return url
        } catch {
            report(error)
            return nil
        }
    }

    /// 重命名任意一个 `.mcalc`（实际改文件名，同时更新文件里的 title）；当前文档会跟着换 URL。
    @discardableResult
    func renameFile(at url: URL, to rawTitle: String) -> URL? {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return url }
        let oldTitle = NotebookFiles.title(for: url)
        let sanitized = NotebookFiles.sanitizedTitle(trimmed)
        if sanitized == oldTitle { return url }

        let dir = url.deletingLastPathComponent()
        let destination = NotebookFiles.uniqueURL(forTitle: sanitized, in: dir, excluding: url)
        guard destination.standardizedFileURL != url.standardizedFileURL else { return url }

        let fm = FileManager.default
        do {
            do {
                try fm.moveItem(at: url, to: destination)
            } catch {
                // 大小写仅变化的改名在大小写不敏感卷上可能失败：先挪到临时名再改
                let temp = dir.appendingPathComponent(".rename-\(UUID().uuidString).mcalc")
                try fm.moveItem(at: url, to: temp)
                try fm.moveItem(at: temp, to: destination)
            }
            let wasCurrent = url.standardizedFileURL == fileURL?.standardizedFileURL
            let newTitle = NotebookFiles.title(for: destination)
            if wasCurrent {
                fileURL = destination
                rememberDirectory()
                try? NotebookFiles.write(currentDocument(), to: destination)
            } else if var doc = try? NotebookFiles.read(from: destination) {
                doc.title = newTitle
                try? NotebookFiles.write(doc, to: destination)
            }
            files = NotebookFiles.scan(directory: dir)
            return destination
        } catch {
            report(error)
            return nil
        }
    }

    /// 删除一个 `.mcalc`（移到废纸篓）；如果删的是当前文件，切到同目录剩余文件，没有就回到空白。
    func deleteFile(at url: URL) {
        let target = url.standardizedFileURL
        let wasCurrent = target == fileURL?.standardizedFileURL
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: target.path) {
                if target.path.hasPrefix(fm.temporaryDirectory.path) {
                    try fm.removeItem(at: target)
                } else {
                    do {
                        try fm.trashItem(at: target, resultingItemURL: nil)
                    } catch {
                        try fm.removeItem(at: target)
                    }
                }
            }
        } catch {
            report(error)
            return
        }
        if wasCurrent {
            fileURL = nil
            lines = []
            activeLineID = nil
        }
        files = NotebookFiles.scan(directory: directory)
    }

    /// 外部改动（Finder 里增删文件、切回 App）时重扫同目录；当前文件被删则跟着切换。
    func refreshFromDisk() {
        try? NotebookFiles.ensureDirectory(directory)
        let latest = NotebookFiles.scan(directory: directory)
        if let current = fileURL, !FileManager.default.fileExists(atPath: current.path) {
            // 当前文件被外部删除 / 改名：回到欢迎页（不自动打开别的文件）
            fileURL = nil
            lines = []
            activeLineID = nil
            files = latest
            return
        }
        files = latest
        if let current = fileURL, let index = files.firstIndex(where: { $0.url.standardizedFileURL == current.standardizedFileURL }) {
            // 当前文档的行数 / 时间以内存为准（可能刚编辑过）
            files[index] = NotebookFileEntry(
                url: current,
                title: NotebookFiles.title(for: current),
                lineCount: lines.count,
                modifiedAt: files[index].modifiedAt
            )
        }
    }

    @discardableResult
    private func tryLoad(url: URL, notifyWeb: Bool) -> Bool {
        do {
            let doc = try NotebookFiles.read(from: url)
            apply(doc: doc, url: url, notifyWeb: notifyWeb)
            return true
        } catch {
            report(error)
            return false
        }
    }

    private func apply(doc: NotebookDocument, url: URL, notifyWeb: Bool) {
        let dir = url.deletingLastPathComponent()
        directory = dir
        files = NotebookFiles.scan(directory: dir)
        fileURL = url
        documentID = doc.id
        documentCreatedAt = doc.createdAt
        var loaded = doc.lines.map { NotebookLine(record: $0) }
        if loaded.isEmpty { loaded = [NotebookLine(id: UUID(), latex: "")] }
        lines = loaded
        recomputeOutcomes()
        activeLineID = loaded.first?.id
        rememberDirectory()
        if notifyWeb {
            sessionToken = UUID()
            reloadWeb?(lines, activeLineID)
        }
    }

    private func rememberDirectory() {
        defaults.set(directory.path, forKey: Self.lastDirectoryKey)
    }

    // MARK: - Web 编辑区 → 状态

    /// Web 每次改字、增删行后把完整列表发来：按 id 保留已有行（AI 结果在文本未变时保留），重新逐行求值并推回结果。
    func handleSync(_ raw: [(id: UUID, latex: String)]) {
        // 没有打开文件时不能编辑（欢迎页没有输入区）
        guard fileURL != nil else { return }
        var existing = Dictionary(uniqueKeysWithValues: lines.map { ($0.id, $0) })
        var next: [NotebookLine] = []
        for item in raw {
            if var old = existing.removeValue(forKey: item.id) {
                if old.latex != item.latex {
                    old.latex = item.latex
                    old.resetAI()
                }
                next.append(old)
            } else {
                next.append(NotebookLine(id: item.id, latex: item.latex))
            }
        }
        if next.isEmpty {
            next = [NotebookLine(id: UUID(), latex: "")]
        }
        lines = next
        recomputeOutcomes()
        if let active = activeLineID, !next.contains(where: { $0.id == active }) {
            activeLineID = next.last?.id
        }
        persist()
        pushToWeb?(lines)
    }

    func handleFocus(_ id: UUID) {
        if activeLineID != id { activeLineID = id }
    }

    /// 执行前用最新文本对齐（防止编辑防抖尚未同步）
    func updateLatex(id: UUID, latex: String) {
        guard fileURL != nil, let index = lines.firstIndex(where: { $0.id == id }) else { return }
        guard lines[index].latex != latex else { return }
        lines[index].latex = latex
        lines[index].resetAI()
        recomputeOutcomes()
        persist()
        pushToWeb?(lines)
    }

    private func recomputeOutcomes() {
        // 已完成的 AI 答案参与重算：let 定义行可把 AI 算出的结果（如 d/dx(x^2) → 2x）绑定进环境
        let answers: [String?] = lines.map { line in
            line.aiStatus == .done ? line.aiAnswerLatex : nil
        }
        let outcomes = engine.evaluate(lines: lines.map(\.latex), aiAnswers: answers)
        for index in lines.indices where index < outcomes.count {
            lines[index].outcome = outcomes[index]
        }
    }

    // MARK: - AI 状态

    func beginAI(id: UUID) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        lines[index].aiStatus = .running
        lines[index].aiError = nil
        lines[index].aiAnswerLatex = nil
        lines[index].aiSolution = nil
        lines[index].aiReasoning = nil
        // 重新生成首轮答案 = 上下文变了，旧的追问记录一起清掉
        lines[index].aiChat = []
        activeLineID = id
        pushToWeb?(lines)
    }

    func finishAI(id: UUID, answer: AIService.Answer) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        lines[index].aiStatus = .done
        lines[index].aiAnswerLatex = answer.answerLatex
        lines[index].aiSolution = answer.solution
        lines[index].aiReasoning = answer.reasoning
        lines[index].aiError = nil
        recomputeOutcomes()
        persist()
        pushToWeb?(lines)
    }

    func failAI(id: UUID, message: String) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        lines[index].aiStatus = .failed
        lines[index].aiError = message
        pushToWeb?(lines)
    }

    /// 发给 AI 的笔记本快照：每行的内容与当前结论（定义 / 近似值 / 未定义…），供模型理解 f、a 等定义。
    func notebookContext() -> String {
        var output: [String] = []
        for (index, line) in lines.enumerated() {
            let latex = line.latex.trimmingCharacters(in: .whitespacesAndNewlines)
            if latex.isEmpty { continue }
            var summary = ""
            switch line.outcome {
            case .definition(let detail):
                summary = "已定义 \(detail)"
                if let answer = line.aiAnswerLatex, !answer.isEmpty {
                    summary += "（AI 计算得 \(answer)）"
                }
            case .value(let approximate, let exact):
                if let exact {
                    summary = "≈ \(MathFormat.string(approximate))（精确值 \(exact)）"
                } else {
                    summary = "= \(MathFormat.string(approximate))"
                }
            case .needsAI:
                summary = line.aiAnswerLatex.map { "AI 答案：\($0)" } ?? ""
            case .symbolic(let latex):
                summary = "本地化简：\\(\(latex))"
            case .symbolicValue(let symbolicLatex, let approximate, let exactLatex):
                let numeric = exactLatex.map { "\\(\($0))" } ?? MathFormat.string(approximate)
                summary = "化简式 \\(\(symbolicLatex))，代入后 = \(numeric)"
            case .undefined(let names):
                summary = "未定义：\(names.joined(separator: ", "))"
            case .unbound(let message):
                summary = "未绑定：\(message)"
            case .failure(let message):
                summary = "本地解析失败：\(message)"
            case .empty:
                summary = ""
            }
            output.append("\(index + 1). \(latex)\(summary.isEmpty ? "" : "  → " + summary)")
        }
        return output.joined(separator: "\n")
    }

    // MARK: - 追问记录

    /// 一轮追问成功返回后落盘：用户问题 + AI 回答（失败不调用，问题留在输入框里重试）
    func appendChatTurn(id: UUID, question: String, reply: AIService.ChatReply) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        let reasoning = reply.reasoning?.trimmingCharacters(in: .whitespacesAndNewlines)
        lines[index].aiChat.append(AIChatMessage(role: "user", text: question))
        lines[index].aiChat.append(AIChatMessage(
            role: "assistant",
            text: reply.text,
            reasoning: (reasoning?.isEmpty ?? true) ? nil : reasoning
        ))
        persist()
    }

    func deleteChatMessage(id: UUID, messageID: UUID) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        lines[index].aiChat.removeAll { $0.id == messageID }
        persist()
    }

    func clearChat(id: UUID) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        guard !lines[index].aiChat.isEmpty else { return }
        lines[index].aiChat = []
        persist()
    }

    // MARK: - 自动写回 .mcalc

    /// 把内存里的最新内容立即写回当前文件（只在已打开文件时有效）。
    func persistNow() {
        persist()
    }

    /// ⇧⌘S 另存为：把当前内容写到新位置并切换到这个新文件（原文件保留）。
    @discardableResult
    func saveAs(to url: URL) -> Bool {
        guard fileURL != nil else { return false }
        var target = url
        if target.pathExtension.lowercased() != NotebookFiles.extensionName {
            target = target.appendingPathExtension(NotebookFiles.extensionName)
        }
        let title = NotebookFiles.title(for: target)
        let doc = currentDocument(title: title)
        do {
            try NotebookFiles.write(doc, to: target)
            let oldActive = activeLineID
            apply(doc: doc, url: target, notifyWeb: false)
            if let oldActive, lines.contains(where: { $0.id == oldActive }) {
                activeLineID = oldActive
            }
            return true
        } catch {
            report(error)
            return false
        }
    }

    private func persist() {
        guard let url = fileURL else { return }
        do {
            try NotebookFiles.write(currentDocument(), to: url)
            refreshCurrentEntry()
        } catch {
            report(error)
        }
    }

    private func currentDocument(title: String? = nil) -> NotebookDocument {
        NotebookDocument(
            id: documentID,
            title: title ?? currentTitle,
            lines: lines.map(\.record),
            createdAt: documentCreatedAt,
            updatedAt: Date()
        )
    }

    private func refreshCurrentEntry() {
        guard let url = fileURL else { return }
        let entry = NotebookFileEntry(
            url: url,
            title: NotebookFiles.title(for: url),
            lineCount: lines.count,
            modifiedAt: Date()
        )
        if let index = files.firstIndex(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) {
            files[index] = entry
        } else {
            files = NotebookFiles.scan(directory: directory)
        }
    }

    private func report(_ error: Error) {
        report(message: error.localizedDescription)
    }

    private func report(message: String) {
        AILog.write("file error: \(message)")
        if errorMessage == nil {
            errorMessage = message
        }
    }
}
