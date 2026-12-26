import Foundation

/// 一次 AI 解析的状态机。
@MainActor
public final class AIService: ObservableObject {
    public struct Answer: Equatable {
        public let answerLatex: String?
        public let solution: String
        public let raw: String
        public let reasoning: String?
        public let model: String
        public let finishReason: String?
        public let elapsed: TimeInterval
    }

    /// 一次追问的产出：Markdown + LaTeX 正文、推理模型的思考过程与耗时。
    public struct ChatReply: Equatable {
        public let text: String
        public let reasoning: String?
        public let model: String
        public let elapsed: TimeInterval

        public init(text: String, reasoning: String?, model: String, elapsed: TimeInterval) {
            self.text = text
            self.reasoning = reasoning
            self.model = model
            self.elapsed = elapsed
        }
    }

    public enum State: Equatable {
        case idle
        case running
        case done(Answer)
        case failed(String)
    }

    @Published public private(set) var state: State = .idle
    /// 最近一次发起的问题，供日志与重试引用
    @Published public private(set) var lastProblem: String = ""
    /// 本次请求对应的笔记本行（用于把结果写回那一行）
    public private(set) var targetLineID: UUID?

    private var task: Task<Void, Never>?

    public init() {}

    public var isRunning: Bool { state == .running }

    /// 发起一次 AI 解析。Key 只在真正发请求时才从钥匙串读取。
    public func ask(problem: String, notebookContext: String? = nil, targetLineID: UUID? = nil, simplify: Bool = false) {
        self.targetLineID = targetLineID

        let trimmed = problem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            state = .failed("这一行还没有内容")
            return
        }

        let key: String
        switch KeychainStore.load() {
        case .success(let value):
            key = value
        case .failure(let error):
            state = .failed(error.errorDescriptionForUI)
            return
        }

        task?.cancel()
        let baseURL = AIConfig.baseURL
        let model = AIConfig.model
        let maxTokens = AIConfig.maxTokens
        lastProblem = trimmed
        state = .running

        task = Task { [weak self] in
            let started = Date()
            do {
                let client = DeepSeekClient(baseURL: baseURL, apiKey: key, maxTokens: maxTokens)
                let result = try await client.chat(
                    messages: AIPrompt.messages(problem: trimmed, notebookContext: notebookContext, simplify: simplify),
                    model: model
                )
                if Task.isCancelled { return }
                let elapsed = Date().timeIntervalSince(started)
                let payload = AIResultParser.parse(result.content)
                AILog.write("ok model=\(result.model ?? model) finish=\(result.finishReason ?? "-") contentLen=\(result.content.count) answerLen=\(payload.answerLatex?.count ?? 0) solutionLen=\(payload.solution.count) reasoningLen=\(result.reasoning?.count ?? 0) elapsed=\(String(format: "%.1f", elapsed))s")
                self?.state = .done(Answer(
                    answerLatex: payload.answerLatex,
                    solution: payload.solution,
                    raw: payload.raw,
                    reasoning: result.reasoning,
                    model: result.model ?? model,
                    finishReason: result.finishReason,
                    elapsed: elapsed
                ))
            } catch let error as AIClientError {
                if case .cancelled = error {
                    if !Task.isCancelled { self?.state = .idle }
                    return
                }
                let message = error.errorDescription ?? "请求失败"
                AILog.write("fail \(message)")
                self?.state = .failed(message)
            } catch {
                AILog.write("fail \(error.localizedDescription)")
                self?.state = .failed("请求失败：\(error.localizedDescription)")
            }
        }
    }

    /// 追问：带上当前行、笔记本上下文、首轮答案和全部历史追问，走标准多轮对话（不走 JSON 模式，直接返回 Markdown + LaTeX 正文）。
    /// 不改 `state` / `targetLineID`，避免打断首轮解析；失败时抛错，由调用方把问题留在输入框里重试。
    public func followUp(
        problem: String,
        notebookContext: String? = nil,
        firstAnswer: String? = nil,
        firstSolution: String? = nil,
        history: [AIChatMessage] = [],
        question: String
    ) async throws -> ChatReply {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AIChatError.emptyQuestion }

        let key: String
        switch KeychainStore.load() {
        case .success(let value):
            key = value
        case .failure(let error):
            throw error
        }

        let baseURL = AIConfig.baseURL
        let model = AIConfig.model
        let maxTokens = AIConfig.maxTokens
        let messages = AIPrompt.followUpMessages(
            problem: problem,
            notebookContext: notebookContext,
            firstAnswer: firstAnswer,
            firstSolution: firstSolution,
            history: history,
            question: trimmed
        )

        let started = Date()
        do {
            let client = DeepSeekClient(baseURL: baseURL, apiKey: key, maxTokens: maxTokens)
            let result = try await client.chat(messages: messages, model: model, temperature: 0.3)
            let elapsed = Date().timeIntervalSince(started)
            AILog.write("followUp ok model=\(result.model ?? model) finish=\(result.finishReason ?? "-") contentLen=\(result.content.count) reasoningLen=\(result.reasoning?.count ?? 0) history=\(history.count) elapsed=\(String(format: "%.1f", elapsed))s")
            return ChatReply(
                text: result.content,
                reasoning: result.reasoning,
                model: result.model ?? model,
                elapsed: elapsed
            )
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            AILog.write("followUp fail \(message)")
            throw error
        }
    }

    public func cancel() {
        task?.cancel()
        task = nil
        if state == .running { state = .idle }
    }
}
