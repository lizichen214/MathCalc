import SwiftUI

/// 左侧栏：列出当前 `.mcalc` 文件同目录的全部笔记本文件（点击切换；右键重命名 / 在 Finder 中显示 / 删除）。
struct NotebookSidebar: View {
    @ObservedObject var store: NotebookStore
    let onSelect: (URL) -> Void
    let onNew: () -> Void
    let onOpen: () -> Void
    let onRename: (URL, String) -> Void
    let onDelete: (URL) -> Void
    let onReveal: (URL?) -> Void

    @State private var renameTarget: NotebookFileEntry?
    @State private var renameText = ""
    @State private var deleteTarget: NotebookFileEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            ScrollView {
                VStack(spacing: 2) {
                    if store.files.isEmpty {
                        emptyHint
                    } else {
                        ForEach(store.files) { entry in
                            fileRow(entry)
                        }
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
        .alert("删除笔记本文件？", isPresented: deletePresented) {
            Button("取消", role: .cancel) { deleteTarget = nil }
            Button("删除", role: .destructive) {
                if let target = deleteTarget {
                    onDelete(target.url)
                }
                deleteTarget = nil
            }
        } message: {
            Text("「\(deleteTarget?.title ?? "").mcalc」会被移到废纸篓，可在废纸篓里恢复。")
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

    private var emptyHint: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("这个文件夹里还没有 .mcalc 文件")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Text("⌘N 新建一本，或 ⌘O 打开已有文件。")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 4) {
            Label("笔记本", systemImage: "folder")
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

            Button {
                onOpen()
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 13))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("打开 .mcalc 文件（⌘O）")

            Menu {
                Button("新建笔记本") { onNew() }
                Button("打开 .mcalc…") { onOpen() }
                Divider()
                Button("在 Finder 中显示") {
                    let current = store.files.first { entry in
                        entry.url.standardizedFileURL == store.fileURL?.standardizedFileURL
                    }
                    onReveal(current?.url)
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 14))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("更多：新建 / 打开 / 在 Finder 中显示")
        }
        .padding(.horizontal, 14)
        .padding(.top, 16)
        .padding(.bottom, 10)
        .alert("重命名笔记本", isPresented: renamePresented) {
            TextField("文件名（不含 .mcalc）", text: $renameText)
            Button("取消", role: .cancel) { renameTarget = nil }
            Button("重命名") {
                let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let target = renameTarget, !trimmed.isEmpty {
                    onRename(target.url, trimmed)
                }
                renameTarget = nil
            }
        } message: {
            Text("会直接修改磁盘上的文件名（重名自动加编号）。")
        }
    }

    // MARK: - 列表行

    private func fileRow(_ entry: NotebookFileEntry) -> some View {
        let selected = entry.url.standardizedFileURL == store.fileURL?.standardizedFileURL
        return Button {
            onSelect(entry.url)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "doc.text.fill" : "doc.text")
                    .font(.system(size: 12))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.title)
                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(entry.lineCount.map { "\($0) 行" } ?? "无法读取")
                        .font(.system(size: 10.5))
                        .foregroundStyle(entry.lineCount == nil ? Color.orange : Color.secondary)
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
        .help(entry.url.path)
        .contextMenu {
            Button("重命名…") {
                renameText = entry.title
                renameTarget = entry
            }
            Button("在 Finder 中显示") {
                onReveal(entry.url)
            }
            Divider()
            Button("删除（移到废纸篓）", role: .destructive) {
                deleteTarget = entry
            }
        }
    }

    // MARK: - 底部提示

    private var footer: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(store.directory.path)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(store.directory.path)
            Text("⌘N 新建 · ⌘O 打开 · 双击 .mcalc 直接打开")
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
