import SwiftUI

/// 底部工具坞：函数面板 | 大型运算面板（并排）。
struct ToolDockView: View {
    let onInsert: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            FunctionPanelView(onInsert: onInsert)
                .frame(width: 360)

            Divider()

            OperationsPanelView(onInsert: onInsert)
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
