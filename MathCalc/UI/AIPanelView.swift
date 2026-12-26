import SwiftUI
import AppKit

/// 右侧 AI 面板：显示当前选中行的 AI 解答（Markdown + KaTeX 渲染）、思考过程、状态与重试；
/// 首轮解答完成后，底部可以围绕这一行「追问 AI」（多轮上下文：当前行 + 首轮答案 + 全部历史追问）。
struct AIPanelView: View {
    @ObservedObject var store: NotebookStore
    let ai: AIService
    let onAsk: () -> Void
    let onCancel: () -> Void

    @AppStorage(KeychainStore.hasKeyCacheKey) private var hasKey = false
    @State private var showReasoning = false
    // 追问
    @State private var chatInput = ""
    @State private var chatSendingLineIDs: Set<UUID> = []
    @State private var chatError: ChatErrorInfo?

    private struct ChatErrorInfo: Equatable {
        let lineID: UUID
        let message: String
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.accentColor)
                Text("AI 解答")
                    .font(.headline)
                Spacer(minLength: 4)
                Text(AIConfig.model)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if !hasKey {
                keyWarning
            }

            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
        .onChange(of: store.activeLineID) { _, _ in
            showReasoning = false
            chatInput = ""
            chatError = nil
        }
    }

    // MARK: - 状态分发

    @ViewBuilder
    private var content: some View {
        if let line = store.activeLine {
            switch line.aiStatus {
            case .running:
                runningView(line)
            case .done:
                doneView(line)
            case .failed:
                failedView(line)
            case .idle:
                idleView(line)
            }
        } else {
            idleView(nil)
        }
    }

    private func idleView(_ line: NotebookLine?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("在笔记本里按 ⌘↩，AI 会计算当前行：答案以主题色显示在那一行右下角，解答显示在这里。生成后还能在下方「追问 AI」继续问。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let line, !line.latex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(line.latex)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(nsColor: .textBackgroundColor)))
            }

            Button(action: onAsk) {
                Label("让 AI 解答当前行", systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canAsk(line))

            Text("AI 可以处理：解方程与不等式、求导与积分、化简与因式分解、极限与级数、函数性质，以及用自然语言提问。请求会自动附带笔记本中已定义的内容。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    private func runningView(_ line: NotebookLine) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("AI 正在解答…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text(line.latex)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(nsColor: .textBackgroundColor)))
            Text("推理型模型可能要几十秒。")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Button("取消") { onCancel() }
                .controlSize(.small)
            Spacer(minLength: 0)
        }
    }

    // MARK: - 完成态：首轮解答 + 追问

    private func doneView(_ line: NotebookLine) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        SelfSizingAnswerView(markdown: solutionDocument(for: line))
                            .id(line.id)

                        if let reasoning = line.aiReasoning {
                            DisclosureGroup(isExpanded: $showReasoning) {
                                ScrollView {
                                    Text(reasoning)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(8)
                                }
                                .frame(maxHeight: 150)
                            } label: {
                                Text("思考过程（\(reasoning.count) 字）")
                                    .font(.caption)
                            }
                        }

                        HStack(spacing: 8) {
                            Text("AI 生成，仅供参考；数值请以本地计算为准。")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(2)
                            Spacer(minLength: 0)
                            Button("复制") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(solutionDocument(for: line), forType: .string)
                            }
                            .controlSize(.small)
                        }

                        if !line.aiChat.isEmpty {
                            Divider()
                            ForEach(line.aiChat) { message in
                                AIFollowUpBubble(
                                    message: message,
                                    onDelete: { deleteChatMessage(lineID: line.id, messageID: message.id) },
                                    onMeasured: {
                                        if message.id == line.aiChat.last?.id {
                                            scrollToBottom(proxy, lineID: line.id)
                                        }
                                    }
                                )
                                .id(message.id)
                            }
                        }

                        if isSending(line) {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.mini)
                                Text("AI 正在回复…（推理模型可能要 10–40 秒）")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .id(pendingAnchorID(line))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: line.aiChat.count) { _, _ in
                    scrollToBottom(proxy, lineID: line.id)
                }
                .onChange(of: isSending(line)) { _, sending in
                    if sending { scrollToBottom(proxy, lineID: line.id) }
                }
            }

            chatHeader(line)
            chatComposer(line)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func chatHeader(_ line: NotebookLine) -> some View {
        let rounds = line.aiChat.filter(\.isUser).count
        return HStack(spacing: 6) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 11))
                .foregroundStyle(Color.accentColor)
            Text("追问 AI")
                .font(.system(size: 12, weight: .semibold))
            if rounds > 0 {
                Text("\(rounds) 轮 · 会带上首轮答案和全部聊天记录")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if rounds > 0 {
                Button("清空聊天") { clearChat(line) }
                    .buttonStyle(.link)
                    .font(.caption2)
                    .help("只删追问记录，首轮 AI 答案保留")
            }
        }
    }

    private func chatComposer(_ line: NotebookLine) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField("接着问，比如：这一步为什么想到提公因式？", text: $chatInput, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                    .font(.system(size: 12.5))
                    .disabled(isSending(line))
                    .onSubmit { sendFollowUp(for: line) }
                Button {
                    sendFollowUp(for: line)
                } label: {
                    if isSending(line) {
                        HStack(spacing: 4) {
                            ProgressView().controlSize(.mini)
                            Text("回复中")
                        }
                    } else {
                        Text("发送")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(isSending(line) || chatInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let error = chatError, error.lineID == line.id {
                Label(error.message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 追问逻辑

    private func isSending(_ line: NotebookLine) -> Bool {
        chatSendingLineIDs.contains(line.id)
    }

    private func pendingAnchorID(_ line: NotebookLine) -> String {
        "pending-\(line.id.uuidString)"
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, lineID: UUID) {
        DispatchQueue.main.async {
            guard let current = store.lines.first(where: { $0.id == lineID }) else { return }
            withAnimation(.easeOut(duration: 0.12)) {
                if isSending(current) {
                    proxy.scrollTo(pendingAnchorID(current), anchor: .bottom)
                } else if let last = current.aiChat.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    private func deleteChatMessage(lineID: UUID, messageID: UUID) {
        store.deleteChatMessage(id: lineID, messageID: messageID)
        if chatError?.lineID == lineID { chatError = nil }
    }

    private func clearChat(_ line: NotebookLine) {
        store.clearChat(id: line.id)
        if chatError?.lineID == line.id { chatError = nil }
    }

    private func sendFollowUp(for line: NotebookLine) {
        let question = chatInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let lineID = line.id
        guard !question.isEmpty, !chatSendingLineIDs.contains(lineID) else { return }
        guard line.aiStatus == .done else {
            chatError = ChatErrorInfo(lineID: lineID, message: "先生成这一行的 AI 答案，再在这里追问。")
            return
        }

        chatSendingLineIDs.insert(lineID)
        chatError = nil
        let history = line.aiChat
        let problem = line.latex.trimmingCharacters(in: .whitespacesAndNewlines)
        let context = store.notebookContext()
        let firstAnswer = line.aiAnswerLatex
        let firstSolution = line.aiSolution
        let ai = self.ai
        let store = self.store

        // 失败不落库：问题留在输入框里，重试不会把同一句话发两遍
        Task {
            do {
                let reply = try await ai.followUp(
                    problem: problem,
                    notebookContext: context,
                    firstAnswer: firstAnswer,
                    firstSolution: firstSolution,
                    history: history,
                    question: question
                )
                store.appendChatTurn(id: lineID, question: question, reply: reply)
                if store.activeLineID == lineID { chatInput = "" }
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                chatError = ChatErrorInfo(lineID: lineID, message: message)
            }
            chatSendingLineIDs.remove(lineID)
        }
    }

    // MARK: - 失败态

    private func failedView(_ line: NotebookLine) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(line.aiError ?? "AI 请求失败")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            Button("重试") { onAsk() }
                .controlSize(.small)
            Spacer(minLength: 0)
        }
    }

    // MARK: - 辅助

    private func canAsk(_ line: NotebookLine?) -> Bool {
        guard let line else { return false }
        return line.aiStatus != .running
            && !line.latex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 右侧首轮正文：答案（主题色回答的等价 LaTeX）+ 解答
    private func solutionDocument(for line: NotebookLine) -> String {
        var parts: [String] = []
        if let answer = line.aiAnswerLatex, !answer.isEmpty {
            parts.append("**答案**：\\(\(answer)\\)")
        }
        if let solution = line.aiSolution, !solution.isEmpty {
            parts.append(solution)
        }
        return parts.joined(separator: "\n\n---\n\n")
    }

    private var keyWarning: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label("还没有配置 API Key", systemImage: "key.slash")
                .font(.callout)
                .fontWeight(.medium)
                .foregroundStyle(.orange)
            Text("到设置里填入 DeepSeek 的 Key，它会保存到 macOS 钥匙串，不会写进偏好设置。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            SettingsLink {
                Text("打开设置")
            }
            .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.10)))
    }
}
