import SwiftUI

/// 大型运算面板：大运算符（积分 / 导数 / 极限 / 求和 / 求积…）+ 常用 AI 运算模板。
/// 全部通过点击插入到当前行，填好后 ⌘↩ 交给 AI。
struct OperationsPanelView: View {
    let onInsert: (String) -> Void

    private let bigColumns = [GridItem(.adaptive(minimum: 84, maximum: 132), spacing: 8)]
    private let aiColumns = [GridItem(.adaptive(minimum: 90, maximum: 150), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "sum")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text("大型运算面板")
                    .font(.system(size: 13, weight: .semibold))
                Text("插入模板 · 填好后 ⌘↩ 交给 AI")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Divider().opacity(0.6)

            ScrollView {
                HStack(alignment: .top, spacing: 18) {
                    section(title: "大运算符", note: "积分 · 导数 · 极限 · 求和 · 求积", columns: bigColumns, tools: ToolCatalog.bigOperations)
                    Divider()
                    section(title: "常用 AI 运算", note: "解方程 · 化简 · 因式分解 · 展开…", columns: aiColumns, tools: ToolCatalog.aiOperations)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func section(title: String, note: String, columns: [GridItem], tools: [OperationTool]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(note)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(tools) { tool in
                    OperationToolButton(tool: tool) {
                        onInsert(tool.insertLatex)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct OperationToolButton: View {
    let tool: OperationTool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(tool.symbol)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text(tool.title)
                    .font(.system(size: 11))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(hovering ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(hovering ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onHover { hovering = $0 }
        .help(tool.tip)
    }
}
