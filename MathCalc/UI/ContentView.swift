import SwiftUI

/// 主窗口三栏：左「笔记本列表」· 中「LaTeX 多行笔记本」· 右「AI 解答」（可隐藏）。
struct ContentView: View {
    @StateObject private var store = NotebookStore()
    @StateObject private var ai = AIService()
    @StateObject private var notebook = NotebookController()
    @State private var showAI = true
    @State private var showTools = true
    @State private var showHelp = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                NotebookSidebar(lineCount: store.lineCount)
                    .frame(width: 200)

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

            if showTools {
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
    }

    // MARK: - 中间主列

    private var mainColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 10)

            NotebookView(store: store, controller: notebook) { id, latex in
                askAI(for: id, latex: latex)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "function")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text("MathCalc")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                Text("Enter 换行 · ⌘↩ 交给 AI · let x = … 定义")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
