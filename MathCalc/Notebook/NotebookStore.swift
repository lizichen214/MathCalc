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
    /// 转成可持久化 / 可导出的存储记录（只留文本与 AI 结果，不含运行时求值状态）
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

/// 单个窗口的笔记本会话：持有一本笔记本的行列表、本地逐行求值、AI 状态，
/// 并读写共享的 `NotebookLibrary`（切换笔记本 = 换一组行并让 Web 重载）。
@MainActor
final class NotebookStore: ObservableObject {
    @Published private(set) var lines: [NotebookLine] = []
    @Published var activeLineID: UUID?
    /// 当前窗口正在编辑的笔记本 id
    @Published private(set) var notebookID: UUID
    /// 切换笔记本时自增；`NotebookView` 可据此重载（另有 `reloadWeb` 回调）
    @Published private(set) var sessionToken = UUID()

    /// 把最新状态推给 Web 笔记本（由 NotebookView 注入）
    var pushToWeb: (([NotebookLine]) -> Void)?
    /// 切换笔记本 / 导入后让 Web 整页重载所有行（由 NotebookView 注入）
    var reloadWeb: (([NotebookLine], UUID?) -> Void)?

    let library: NotebookLibrary
    private let engine = WorkspaceEngine()

    init(library: NotebookLibrary, notebookID: UUID? = nil) {
        let lib = library
        let requested = notebookID.flatMap { lib.document(for: $0) != nil ? $0 : nil }
        let target = requested ?? lib.lastActiveID ?? lib.notebooks.first?.id ?? lib.createNotebook()
        self.library = lib
        self.notebookID = target
        loadNotebook(id: target, notifyWeb: false)
        lib.setLastActive(target)
    }

    var lineCount: Int { lines.count }

    var activeLine: NotebookLine? {
        guard let activeLineID else { return nil }
        return lines.first { $0.id == activeLineID }
    }

    // MARK: - 多笔记本

    /// 切到另一本笔记本（同一窗口内）；先落盘当前内容，再整页重载。
    func openNotebook(_ id: UUID) {
        guard id != notebookID, library.document(for: id) != nil else { return }
        persist()
        notebookID = id
        library.setLastActive(id)
        loadNotebook(id: id, notifyWeb: true)
    }

    /// ⌘N：新建一本空笔记本并立即打开。
    @discardableResult
    func createAndOpenNotebook() -> UUID {
        persist()
        let id = library.createNotebook()
        notebookID = id
        loadNotebook(id: id, notifyWeb: true)
        return id
    }

    /// 把当前内存里的行内容立即写入本地库（导出 / 切换前保险用）。
    func persistNow() {
        persist()
    }

    private func loadNotebook(id: UUID, notifyWeb: Bool) {
        let records = library.document(for: id)?.lines ?? []
        var loaded = records.map { NotebookLine(record: $0) }
        if loaded.isEmpty {
            loaded = [NotebookLine(id: UUID(), latex: "")]
        }
        lines = loaded
        recomputeOutcomes()
        activeLineID = loaded.first?.id
        if notifyWeb {
            sessionToken = UUID()
            reloadWeb?(lines, activeLineID)
        }
    }

    // MARK: - Web 编辑区 → 状态

    /// Web 每次改字、增删行后把完整列表发来：按 id 保留已有行（AI 结果在文本未变时保留），重新逐行求值并推回结果。
    func handleSync(_ raw: [(id: UUID, latex: String)]) {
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
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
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

    /// 一轮追问成功返回后落库：用户问题 + AI 回答（失败不调用，问题留在输入框里重试）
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

    // MARK: - 持久化

    private func persist() {
        library.updateLines(id: notebookID, lines: lines.map(\.record))
    }
}
