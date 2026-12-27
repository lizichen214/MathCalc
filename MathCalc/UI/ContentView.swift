import SwiftUI
import AppKit

/// 主窗口三栏：左「同目录笔记本文件」· 中「LaTeX 多行笔记本」· 右「AI 解答」（可隐藏）。
struct ContentView: View {
    @StateObject private var store: NotebookStore
    @StateObject private var ai = AIService()
    @StateObject private var notebook = NotebookController()
    @Environment(\.openWindow) private var openWindow
    @State private var showAI = true
    @State private var showTools = true
    @State private var showHelp = false

    init() {
        _store = StateObject(wrappedValue: NotebookStore())
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                NotebookSidebar(
                    store: store,
                    onSelect: { openFile($0) },
                    onNew: { newNotebook() },
                    onOpen: { openPanel() },
                    onRename: { url, title in _ = store.renameFile(at: url, to: title) },
                    onDelete: { deleteFile($0) },
                    onReveal: { revealInFinder($0) }
                )
                .frame(width: 222)

                Divider()

                mainColumn

                if showAI {
                    Divider()
                    AIPanelView(
                        store: store,
                        ai: ai,
                        onAsk: { askAIForActiveLine() },
                        onCancel: { ai.cancel() }
                    )
                    .frame(width: 360)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showTools && store.fileURL != nil {
                Divider()
                ToolDockView { latex in
                    notebook.insert(latex)
                }
                .frame(height: 236)
            }
        }
        .frame(minWidth: 1040, minHeight: 620)
        .onChange(of: ai.state) { _, newState in
            handleAIState(newState)
        }
        .sheet(isPresented: $showHelp) {
            HelpView()
        }
        .alert("笔记本文件错误", isPresented: fileErrorPresented) {
            Button("好", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
        .onOpenURL { url in
            openFile(url)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.refreshFromDisk()
        }
        .focusedSceneValue(\.notebookActions, NotebookActions(
            newNotebook: { newNotebook() },
            newWindow: { openWindow(id: "main") },
            openDocument: { openPanel() },
            save: { store.persistNow() },
            saveAs: { saveAsPanel() },
            canSave: store.fileURL != nil
        ))
    }

    private var fileErrorPresented: Binding<Bool> {
        Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )
    }

    // MARK: - 中间主列

    private var mainColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 10)

            if store.fileURL == nil {
                welcomeView
            } else {
                NotebookView(store: store, controller: notebook) { id, latex in
                    askAI(for: id, latex: latex)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// 未打开文件时的欢迎页：必须先新建 / 打开 / 从侧栏选文件，才能进入编辑区。
    private var welcomeView: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(Color.accentColor)
            Text("新建或打开一个笔记本")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
            Text("每个笔记本就是一个 .mcalc 文件，保存在当前文件夹；\n新建或打开文件后才能开始编辑。")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            HStack(spacing: 10) {
                Button {
                    newNotebook()
                } label: {
                    Label("新建文件", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    openPanel()
                } label: {
                    Label("打开文件…", systemImage: "folder")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .padding(.top, 4)
            Text("⌘N 新建 · ⌘O 打开 · 也可以从左侧选择同目录的已有文件")
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
            Text(store.directory.path)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(store.directory.path)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "function")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("MathCalc")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(subtitle)
            }
            Spacer(minLength: 8)

            Button {
                showHelp = true
            } label: {
                Label("怎么用", systemImage: "questionmark.circle")
            }
            .keyboardShortcut("/", modifiers: .command)
            .help("语法速查：let 定义、函数、交 AI 等（⌘/）")

            Button {
                showTools.toggle()
            } label: {
                Label(showTools ? "隐藏工具面板" : "显示工具面板", systemImage: "square.grid.2x2")
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])
            .help("显示 / 隐藏底部函数与大型运算面板（⇧⌘T）")

            Button {
                showAI.toggle()
            } label: {
                Label(showAI ? "隐藏 AI 面板" : "显示 AI 面板", systemImage: "sparkles")
            }
            .keyboardShortcut("a", modifiers: [.command, .shift])
            .help("显示 / 隐藏右侧 AI 面板（⇧⌘A）")

            SettingsLink {
                Label("设置", systemImage: "gearshape")
            }
            .help("接口与 API Key 设置（⌘,）")
        }
    }

    private var subtitle: String {
        if let url = store.fileURL {
            return "\(url.path) · 自动保存"
        }
        return "未打开文件 · 新建或打开 .mcalc 后开始编辑"
    }

    // MARK: - 文件操作

    private func newNotebook() {
        if ai.isRunning { ai.cancel() }
        store.createAndOpenNotebook()
    }

    private func openFile(_ url: URL) {
        if ai.isRunning { ai.cancel() }
        store.openFile(url)
    }

    private func saveAsPanel() {
        guard store.fileURL != nil else { return }
        let panel = NSSavePanel()
        panel.title = "另存为"
        panel.message = "把当前笔记本另存为新的 .mcalc 文件"
        panel.allowedContentTypes = [NotebookDocument.contentType]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(store.currentTitle).mcalc"
        panel.directoryURL = store.directory
        if panel.runModal() == .OK, let url = panel.url {
            store.saveAs(to: url)
        }
    }

    private func openPanel() {
        if ai.isRunning { ai.cancel() }
        let panel = NSOpenPanel()
        panel.title = "打开 MathCalc 笔记本"
        panel.message = "选择一个 .mcalc 文件"
        panel.allowedContentTypes = [NotebookDocument.contentType]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.directoryURL = store.fileURL?.deletingLastPathComponent() ?? store.directory
        if panel.runModal() == .OK, let url = panel.url {
            openFile(url)
        }
    }

    private func deleteFile(_ url: URL) {
        if let current = store.fileURL,
           current.standardizedFileURL == url.standardizedFileURL,
           ai.isRunning {
            ai.cancel()
        }
        store.deleteFile(at: url)
    }

    private func revealInFinder(_ url: URL?) {
        if let url {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(store.directory)
        }
    }

    // MARK: - AI 调用

    private func askAI(for id: UUID, latex: String? = nil) {
        if let latex {
            store.updateLatex(id: id, latex: latex)
        }
        guard let line = store.lines.first(where: { $0.id == id }) else { return }
        let problem = line.latex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !problem.isEmpty else { return }

        if ai.isRunning { ai.cancel() }
        // 化简意图：本地化简不了的代数式（needsAI 化简提示）、已经本地化简过的行、或文字里直接写了「化简」
        var simplify = problem.contains("化简")
        if case .needsAI(let hint) = line.outcome, hint.hasPrefix("化简代数式") { simplify = true }
        if case .symbolic = line.outcome { simplify = true }
        if case .symbolicValue = line.outcome { simplify = true }
        store.beginAI(id: id)
        ai.ask(problem: problem, notebookContext: store.notebookContext(), targetLineID: id, simplify: simplify)
    }

    private func askAIForActiveLine() {
        guard let id = store.activeLineID ?? store.lines.first?.id else { return }
        askAI(for: id)
    }

    private func handleAIState(_ state: AIService.State) {
        guard let target = ai.targetLineID else { return }
        switch state {
        case .done(let answer):
            store.finishAI(id: target, answer: answer)
        case .failed(let message):
            store.failAI(id: target, message: message)
        case .running, .idle:
            break
        }
    }
}
