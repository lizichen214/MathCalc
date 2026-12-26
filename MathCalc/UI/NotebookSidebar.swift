import SwiftUI

/// 左侧栏：笔记本列表（当前只有一本「草稿」，占用三栏布局的左栏，为将来多本 / 多标签预留）。
struct NotebookSidebar: View {
    let lineCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label("笔记本", systemImage: "book.closed")
                    .font(.headline)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 10)

            HStack(spacing: 8) {
                Image(systemName: "doc.text")
                    .foregroundStyle(Color.accentColor)
                Text("草稿")
                    .fontWeight(.medium)
                Spacer(minLength: 4)
                Text("\(lineCount) 行")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.accentColor.opacity(0.14))
            )
            .padding(.horizontal, 8)

            Text("自动保存。更多笔记本与多标签页在后续版本加入。")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.top, 10)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}
