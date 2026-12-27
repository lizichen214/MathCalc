import SwiftUI
import WebKit

/// 中间栏的 LaTeX 笔记本：一个 WKWebView，里面是多行 MathLive 输入 + 右下角 KaTeX 输出。
/// Swift 负责求值与 AI，JS 负责编辑与渲染，通过 `mathcalc` message handler 双向通信。
struct NotebookView: NSViewRepresentable {
    @ObservedObject var store: NotebookStore
    /// 供工具面板向当前行插入 LaTeX 模板
    let controller: NotebookController
    /// ⌘↩：把某一行交给 AI（id、该行当前 LaTeX）
    var onExecute: (UUID, String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "mathcalc")
        configuration.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsMagnification = false

        context.coordinator.webView = webView
        context.coordinator.loadAssets()
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var parent: NotebookView
        weak var webView: WKWebView?
        private var pageReady = false
        private var pendingOutcomes: String?

        init(_ parent: NotebookView) {
            self.parent = parent
        }

        func loadAssets() {
            guard let webView else { return }
            guard let base = Bundle.main.url(forResource: "Web", withExtension: nil),
                  FileManager.default.fileExists(atPath: base.appendingPathComponent("notebook.html").path) else {
                AILog.write("notebook: Web/notebook.html missing from bundle")
                return
            }
            parent.store.pushToWeb = { [weak self] lines in
                self?.apply(lines)
            }
            parent.store.reloadWeb = { [weak self] lines, focusID in
                self?.reload(lines: lines, focusID: focusID)
            }
            parent.controller.insertHandler = { [weak self] latex in
                self?.insertTemplate(latex)
            }
            webView.loadFileURL(base.appendingPathComponent("notebook.html"), allowingReadAccessTo: base)
        }

        // MARK: - Swift → JS

        private func apply(_ lines: [NotebookLine]) {
            let payload = Self.outcomesJSON(lines)
            guard pageReady, let webView else {
                pendingOutcomes = payload
                return
            }
            webView.evaluateJavaScript("window.notebook && window.notebook.applyOutcomes(\(payload))")
        }

        /// 切换笔记本：让 Web 清空重载所有行并刷新输出
        private func reload(lines: [NotebookLine], focusID: UUID?) {
            guard pageReady, let webView else { return }
            let fid = focusID?.uuidString ?? lines.first?.id.uuidString ?? ""
            let script = "window.notebook && window.notebook.setLines(\(Self.linesJSON(lines)), \"\(fid)\")"
            webView.evaluateJavaScript(script) { [weak self, weak webView] _, _ in
                guard let self else { return }
                self.apply(lines)
                guard let webView, let window = webView.window else { return }
                window.makeFirstResponder(webView)
                webView.evaluateJavaScript("window.notebook && window.notebook.focusLine(\"\(fid)\")")
            }
        }

        /// 函数 / 大型运算面板点击：把模板插到当前行的光标处
        func insertTemplate(_ latex: String) {
            guard pageReady, let webView else { return }
            // SwiftUI 按钮点击可能把第一响应者抢走；先交回给 WKWebView，再由 JS 聚焦当前 MathLive 输入框
            if let window = webView.window { window.makeFirstResponder(webView) }
            let literal = Self.jsonString(latex)
            webView.evaluateJavaScript("window.notebook && window.notebook.insertTemplate(\(literal))")
        }

        private static func jsonString(_ value: String) -> String {
            guard let data = try? JSONSerialization.data(withJSONObject: [value], options: []),
                  let array = String(data: data, encoding: .utf8),
                  array.count >= 2 else { return "\"\"" }
            return String(array.dropFirst().dropLast())
        }

        private static func outcomesJSON(_ lines: [NotebookLine]) -> String {
            let items: [[String: Any]] = lines.map { line in
                var dict: [String: Any] = [
                    "id": line.id.uuidString,
                    "latex": line.latex
                ]
                switch line.outcome {
                case .empty:
                    dict["kind"] = "empty"
                case .definition:
                    dict["kind"] = "definition"
                case .value(let approximate, let exactLatex):
                    dict["kind"] = "value"
                    dict["approxLatex"] = MathFormat.latex(approximate)
                    if let exactLatex { dict["exactLatex"] = exactLatex }
                case .symbolic(let latex):
                    dict["kind"] = "symbolic"
                    dict["latex"] = latex
                case .symbolicValue(let symbolicLatex, let approximate, let exactLatex):
                    dict["kind"] = "symbolicValue"
                    dict["latex"] = symbolicLatex
                    dict["approxLatex"] = MathFormat.latex(approximate)
                    if let exactLatex { dict["exactLatex"] = exactLatex }
                case .needsAI(let reason):
                    dict["kind"] = "needsAI"
                    dict["hint"] = reason
                case .undefined(let names):
                    dict["kind"] = "undefined"
                    dict["names"] = names
                case .unbound(let message):
                    dict["kind"] = "unbound"
                    dict["message"] = message
                case .failure(let message):
                    dict["kind"] = "failure"
                    dict["message"] = message
                }
                dict["aiStatus"] = line.aiStatus.rawValue
                if let answer = line.aiAnswerLatex { dict["aiAnswerLatex"] = answer }
                if let error = line.aiError { dict["aiError"] = error }
                return dict
            }
            guard let data = try? JSONSerialization.data(withJSONObject: items, options: []),
                  let string = String(data: data, encoding: .utf8) else { return "[]" }
            return string
        }

        private static func linesJSON(_ lines: [NotebookLine]) -> String {
            let items: [[String: String]] = lines.map { ["id": $0.id.uuidString, "latex": $0.latex] }
            guard let data = try? JSONSerialization.data(withJSONObject: items, options: []),
                  let string = String(data: data, encoding: .utf8) else { return "[]" }
            return string
        }

        // MARK: - JS → Swift

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "mathcalc",
                  let body = message.body as? [String: Any],
                  let type = body["type"] as? String else { return }

            switch type {
            case "ready":
                pageReady = true
                let lines = parent.store.lines
                let focusID = parent.store.activeLineID?.uuidString ?? lines.first?.id.uuidString ?? ""
                let script = "window.notebook && window.notebook.setLines(\(Self.linesJSON(lines)), \"\(focusID)\")"
                webView?.evaluateJavaScript(script)
                if let pending = pendingOutcomes {
                    pendingOutcomes = nil
                    webView?.evaluateJavaScript("window.notebook && window.notebook.applyOutcomes(\(pending))")
                }
                AILog.write("notebook ready lines=\(lines.count)")
                DispatchQueue.main.async { [weak self] in
                    guard let self, let webView = self.webView, let window = webView.window else { return }
                    window.makeFirstResponder(webView)
                    webView.evaluateJavaScript("window.notebook && window.notebook.focusLine(\"\(focusID)\")")
                }

            case "sync":
                let raw = (body["lines"] as? [[String: Any]]) ?? []
                let items: [(id: UUID, latex: String)] = raw.compactMap { item in
                    guard let idString = item["id"] as? String,
                          let id = UUID(uuidString: idString),
                          let latex = item["latex"] as? String else { return nil }
                    return (id, latex)
                }
                parent.store.handleSync(items)

            case "focus":
                if let idString = body["id"] as? String, let id = UUID(uuidString: idString) {
                    parent.store.handleFocus(id)
                }

            case "execute":
                if let idString = body["id"] as? String, let id = UUID(uuidString: idString) {
                    let latex = (body["latex"] as? String) ?? ""
                    parent.onExecute(id, latex)
                }

            default:
                break
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            AILog.write("notebook webview didFail: \(error.localizedDescription)")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            AILog.write("notebook webview provisional didFail: \(error.localizedDescription)")
        }
    }
}
