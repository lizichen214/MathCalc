import Foundation

/// 一条追问记录（用户问 / AI 答）。
///
/// 首轮答案**不存这里**——它仍在 `NotebookLine.aiAnswerLatex / aiSolution / aiReasoning`，
/// 展示和拼上下文时再拼到一起，避免两份副本不一致。
public struct AIChatMessage: Codable, Identifiable, Equatable {
    public var id: UUID
    /// "user" | "assistant"
    public var role: String
    public var text: String
    /// 仅 assistant：推理模型返回的 reasoning_content
    public var reasoning: String?
    public var date: Date

    public var isUser: Bool { role == "user" }

    public init(id: UUID = UUID(), role: String, text: String, reasoning: String? = nil, date: Date = .now) {
        self.id = id
        self.role = role
        self.text = text
        self.reasoning = reasoning
        self.date = date
    }
}

public enum AIChatError: LocalizedError {
    case emptyQuestion

    public var errorDescription: String? {
        switch self {
        case .emptyQuestion:
            return "追问内容不能为空"
        }
    }
}
