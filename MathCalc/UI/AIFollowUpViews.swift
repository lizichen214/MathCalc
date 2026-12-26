import SwiftUI

/// 自适应高度的 AI 回答视图：先用 `AIAnswerView` 渲染 Markdown + KaTeX，
/// 量出正文高度后把 WKWebView 的 frame 设成同样高，外层 ScrollView 就能正常滚动。
struct SelfSizingAnswerView: View {
    let markdown: String
    var onMeasured: (() -> Void)? = nil
    @State private var height: CGFloat = 44

    var body: some View {
        AIAnswerView(markdown: markdown) { newHeight in
            guard newHeight > 0, abs(newHeight - height) > 0.5 else { return }
            height = newHeight
            onMeasured?()
        }
        .frame(maxWidth: .infinity)
        .frame(height: max(height, 24), alignment: .top)
        .onChange(of: markdown) { _, _ in
            height = 44
        }
    }
}

/// 单条追问气泡：用户问题靠右（中性底色），AI 回答靠左（主题色浅底，Markdown + KaTeX 渲染）。
struct AIFollowUpBubble: View {
    let message: AIChatMessage
    var onDelete: (() -> Void)?
    var onMeasured: (() -> Void)?
    @State private var showReasoning = false

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    var body: some View {
        VStack(alignment: message.isUser ? .trailing : .leading, spacing: 3) {
            HStack(spacing: 5) {
                if message.isUser { timeText }
                Text(message.isUser ? "我追问" : "AI 回答")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(message.isUser ? Color.secondary : Color.accentColor)
                if !message.isUser { timeText }
                if let onDelete {
                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("删除这一条")
                }
            }

            if message.isUser {
                Text(message.text)
                    .font(.system(size: 12.5))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    SelfSizingAnswerView(markdown: message.text, onMeasured: onMeasured)
                    if let reasoning = message.reasoning, !reasoning.isEmpty {
                        foldText(reasoning)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isUser ? .trailing : .leading)
    }

    private var timeText: some View {
        Text(Self.timeFormatter.string(from: message.date))
            .font(.system(size: 9.5))
            .foregroundStyle(.tertiary)
    }

    /// 可折叠的思考过程（推理模型才有）
    private func foldText(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Button {
                withAnimation(.easeInOut(duration: 0.12)) { showReasoning.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: showReasoning ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                    Text(showReasoning ? "思考过程（\(text.count) 字，点收起）" : "思考过程（\(text.count) 字）")
                        .font(.system(size: 10.5))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showReasoning {
                Text(text)
                    .font(.system(size: 11))
                    .italic()
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
    }
}
