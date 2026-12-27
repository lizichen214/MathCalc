import SwiftUI
import AppKit

/// 当前窗口暴露给菜单栏的命令动作（由 ContentView 注入 focusedSceneValue）。
struct NotebookActions {
    var newNotebook: () -> Void = {}
    var newWindow: () -> Void = {}
    var openDocument: () -> Void = {}
    var save: () -> Void = {}
    var saveAs: () -> Void = {}
    var canSave: Bool = false
}

private struct NotebookActionsKey: FocusedValueKey {
    typealias Value = NotebookActions
}

extension FocusedValues {
    var notebookActions: NotebookActions? {
        get { self[NotebookActionsKey.self] }
        set { self[NotebookActionsKey.self] = newValue }
    }
}

/// 文件菜单：⌘N 新建笔记本、⇧⌘N 新建窗口、⌘O 打开 `.mcalc`、⌘W 关闭窗口。
struct NotebookCommands: Commands {
    @FocusedValue(\.notebookActions) private var actions

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("新建笔记本") { actions?.newNotebook() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(actions == nil)
            Button("新建窗口") { actions?.newWindow() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(actions == nil)
            Divider()
            Button("打开笔记本…") { actions?.openDocument() }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(actions == nil)
            Divider()
            // 替换 .newItem 会一并移除系统自带的「关闭窗口 ⌘W」，这里显式补回
            Button("关闭窗口") {
                NSApp.keyWindow?.performClose(nil)
            }
            .keyboardShortcut("w", modifiers: .command)
        }
        CommandGroup(replacing: .saveItem) {
            Button("保存") { actions?.save() }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(actions?.canSave != true)
            Button("另存为…") { actions?.saveAs() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(actions?.canSave != true)
        }
    }
}
