import SwiftUI
import WebKit

/// 用离线打包在 `Web/` 里的 KaTeX + marked 渲染 AI 回答（Markdown + LaTeX）。
///
/// 这是「Swift 内核 + WKWebView 渲染层」的最小落地：
/// - 本地 HTML 通过 `loadFileURL` 加载，不访问网络；
/// - 渲染结果由 `window.renderAnswer(markdown)` 返回 JSON 摘要，写进 AILog 方便核验；
/// - 链接点击交给系统浏览器打开，不在面板里跳走。
struct AIAnswerView: NSViewRepresentable {
    let markdown: String
    /// 可选：渲染完成后回报正文内容高度（pt），用于放进 ScrollView / 气泡时自适应高度
    var onHeightChange: ((CGFloat) -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsMagnification = false
        webView.setValue(false, forKey: "drawsBackground")

        context.coordinator.webView = webView
        context.coordinator.loadAssets()
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.requestRenderIfNeeded(markdown)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: AIAnswerView
        weak var webView: WKWebView?
        private var isLoaded = false
        private var lastRendered: String?

        init(_ parent: AIAnswerView) {
            self.parent = parent
        }

        func loadAssets() {
            guard let webView else { return }
            guard let base = Bundle.main.url(forResource: "Web", withExtension: nil) else {
                AILog.write("answer renderer: Web folder missing from bundle")
                return
            }
            let htmlURL = base.appendingPathComponent("answer.html")
            webView.loadFileURL(htmlURL, allowingReadAccessTo: base)
        }

        func requestRenderIfNeeded(_ text: String) {
            guard isLoaded, let webView else { return }
            renderIfNeeded(text, in: webView)
        }

        private func renderIfNeeded(_ text: String, in webView: WKWebView) {
            guard lastRendered != text else { return }
            lastRendered = text
            let script = "window.renderAnswer(\(Self.jsStringLiteral(text)))"
            webView.evaluateJavaScript(script) { [weak self] result, error in
                if let error {
                    AILog.write("answer render js error: \(error.localizedDescription)")
                } else if let summary = result as? String {
                    AILog.write("answer render: \(summary)")
                }
                self?.measureHeight(in: webView)
            }
        }

        /// 量出正文实际高度并回调给 SwiftUI（异步渲染完成后量，保证拿到的是新内容的高度）
        private func measureHeight(in webView: WKWebView) {
            guard parent.onHeightChange != nil else { return }
            let script = "(function(){var c=document.getElementById('content');return c?Math.ceil(c.getBoundingClientRect().height):0;})()"
            webView.evaluateJavaScript(script) { [weak self] result, _ in
                guard let self, let number = result as? NSNumber else { return }
                let height = CGFloat(number.doubleValue)
                guard height > 0 else { return }
                DispatchQueue.main.async {
                    self.parent.onHeightChange?(height)
                }
            }
        }

        /// 把 Swift 字符串转成可安全嵌入 JS 的双引号字面量
        static func jsStringLiteral(_ value: String) -> String {
            if let data = try? JSONSerialization.data(withJSONObject: [value], options: []),
               let array = String(data: data, encoding: .utf8) {
                return String(array.dropFirst().dropLast())
            }
            return "\"\""
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            renderIfNeeded(parent.markdown, in: webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            AILog.write("answer webview didFail: \(error.localizedDescription)")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            AILog.write("answer webview provisional didFail: \(error.localizedDescription)")
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
