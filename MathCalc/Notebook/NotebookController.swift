import Foundation
import Combine

/// 从 SwiftUI 工具面板（函数 / 大型运算）向笔记本 Web 视图的当前行插入 LaTeX 模板。
/// `NotebookView.Coordinator` 在页面加载时把真正的插入实现挂到 `insertHandler` 上。
@MainActor
final class NotebookController: ObservableObject {
    var insertHandler: ((String) -> Void)?

    func insert(_ latex: String) {
        insertHandler?(latex)
    }
}
