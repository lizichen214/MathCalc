import AppKit
import WebKit

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

let htmlPath = CommandLine.arguments[1]
let baseURL = URL(fileURLWithPath: htmlPath).deletingLastPathComponent()

final class Delegate: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    var finished = false
    init(_ webView: WKWebView) { self.webView = webView }

    func send(_ js: String, label: String, next: (() -> Void)? = nil) {
        webView.evaluateJavaScript(js) { result, error in
            if let error { print("JSERR \(label): \(error.localizedDescription)") }
            else { print("JS \(label): \(result ?? "nil")") }
            next?()
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let sample = "【答案】实数解为 \\(x \\approx \\pm 1.75882\\)\n\n\\[\nf(x)=\\cos x+2x^2-6\n\\]\n\n**步骤**：令 $g(x)=x^2+1$。\n\n\\[\nf'(x)=4x-\\sin x>0\n\\]"
        let json = String(data: try! JSONSerialization.data(withJSONObject: [sample], options: []), encoding: .utf8)!
        let quoted = String(json.dropFirst().dropLast())
        send("window.renderAnswer(\(quoted))", label: "render")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            self.send("document.querySelectorAll('#content .katex').length", label: "katexCount")
            self.send("document.querySelectorAll('#content .katex-display').length", label: "displayCount")
            self.send("document.querySelectorAll('#content strong').length", label: "strongCount")
            self.send("(document.querySelector('#content').innerText || '').includes('\\\\approx')", label: "rawTexVisible")
            self.send("document.getElementById('content').getBoundingClientRect().height > 40", label: "contentHasHeight", next: {
                exit(0)
            })
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("NAVFAIL \(error.localizedDescription)"); exit(2)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        print("NAVFAIL-P \(error.localizedDescription)"); exit(2)
    }
}

let config = WKWebViewConfiguration()
let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 360, height: 640), configuration: config)
let delegate = Delegate(webView)
webView.navigationDelegate = delegate
webView.loadFileURL(URL(fileURLWithPath: htmlPath), allowingReadAccessTo: baseURL)
DispatchQueue.main.asyncAfter(deadline: .now() + 15) { print("TIMEOUT"); exit(3) }
app.run()
