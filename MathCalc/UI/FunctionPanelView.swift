import SwiftUI

/// 函数面板：分类网格列出所有本地可直接计算的函数与常量；点击插入 MathLive 模板到当前行光标处。
struct FunctionPanelView: View {
    let onInsert: (String) -> Void

    private let columns = [GridItem(.adaptive(minimum: 56, maximum: 92), spacing: 6)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "function")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text("函数面板")
                    .font(.system(size: 13, weight: .semibold))
                Text("点击插入当前行")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider().opacity(0.6)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(ToolCatalog.functionCategories) { category in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(category.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                                ForEach(category.tools) { tool in
                                    FunctionToolButton(tool: tool) {
                                        onInsert(tool.insertLatex)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct FunctionToolButton: View {
    let tool: FunctionTool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(tool.label)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, minHeight: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(hovering ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(hovering ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onHover { hovering = $0 }
        .help(tool.tip)
    }
}
