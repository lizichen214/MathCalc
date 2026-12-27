import SwiftUI
import AppKit

/// 当前窗口暴露给菜单栏的命令动作（由 ContentView 注入 focusedSceneValue）。
struct NotebookActions {
    var newNotebook: () -> Void = {}
    var newWindow: () -> Void = {}
    var importNotebook: () -> Void = {}
    var exportNotebook: () -> Void = {}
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

/// 文件菜单：⌘N 新建笔记本、⇧⌘N 新建窗口、⌘O 导入、⌘S 导出当前笔记本。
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
            Button("导入笔记本…") { actions?.importNotebook() }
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
            Button("导出当前笔记本…") { actions?.exportNotebook() }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(actions == nil)
        }
    }
}
