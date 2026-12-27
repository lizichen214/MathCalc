import SwiftUI

/// 左侧栏：多本笔记本列表（点击切换；右键重命名 / 导出 / 删除；顶部 + 新建；菜单导入导出）。
struct NotebookSidebar: View {
    @ObservedObject var library: NotebookLibrary
    @ObservedObject var store: NotebookStore
    let onSelect: (UUID) -> Void
    let onNew: () -> Void
    let onImport: () -> Void
    let onExport: (UUID) -> Void
    let onRename: (UUID, String) -> Void
    let onDelete: (UUID) -> Void

    @State private var renameTarget: NotebookDocument?
    @State private var renameText = ""
    @State private var deleteTarget: NotebookDocument?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            ScrollView {
                VStack(spacing: 2) {
                    ForEach(library.notebooks) { doc in
                        notebookRow(doc)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 2)
                .padding(.bottom, 8)
            }

            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
        .alert("删除笔记本？", isPresented: deletePresented) {
            Button("取消", role: .cancel) { deleteTarget = nil }
            Button("删除", role: .destructive) {
                if let target = deleteTarget {
                    onDelete(target.id)
                }
                deleteTarget = nil
            }
        } message: {
            Text("「\(deleteTarget?.title ?? "")」里的所有行与 AI 记录都会被删除，且无法恢复。")
        }
    }

    private var renamePresented: Binding<Bool> {
        Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )
    }

    private var deletePresented: Binding<Bool> {
        Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 4) {
            Label("笔记本", systemImage: "book.closed")
                .font(.headline)
            Spacer(minLength: 4)
            Button {
                onNew()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("新建笔记本（⌘N）")

            Menu {
                Button("新建笔记本") { onNew() }
                Button("导入笔记本…") { onImport() }
                Divider()
                Button("导出当前笔记本…") { onExport(store.notebookID) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 14))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("更多：新建 / 导入 / 导出 .mcalc")
        }
        .padding(.horizontal, 14)
        .padding(.top, 16)
        .padding(.bottom, 10)
        .alert("重命名笔记本", isPresented: renamePresented) {
            TextField("笔记本名称", text: $renameText)
            Button("取消", role: .cancel) { renameTarget = nil }
            Button("重命名") {
                if let target = renameTarget {
                    onRename(target.id, renameText)
                }
                renameTarget = nil
            }
        }
    }

    // MARK: - 列表行

    private func notebookRow(_ doc: NotebookDocument) -> some View {
        let selected = doc.id == store.notebookID
        return Button {
            onSelect(doc.id)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "book.closed.fill" : "doc.text")
                    .font(.system(size: 12))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(doc.title)
                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(doc.lines.count) 行")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 2)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.14) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("重命名…") {
                renameText = doc.title
                renameTarget = doc
            }
            Button("导出…") { onExport(doc.id) }
            Divider()
            Button("删除笔记本", role: .destructive) {
                deleteTarget = doc
            }
            .disabled(library.notebooks.count <= 1)
        }
    }

    // MARK: - 底部提示

    private var footer: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("⌘N 新建笔记本 · ⇧⌘N 新建窗口")
            Text("⌘O 导入 · ⌘S 导出 .mcalc")
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.tertiary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
