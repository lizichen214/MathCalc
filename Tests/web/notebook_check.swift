import AppKit
import WebKit

// 无头 WKWebView 冒烟测试：加载 App 包内的 Web/notebook.html，注入 notebook_check.js 并检查 DOM 与桥接消息。
// 用法：swiftc -O Tests/web/notebook_check.swift -o .build/notebook-check -framework AppKit -framework WebKit
//       .build/notebook-check "<App>/Contents/Resources/Web/notebook.html" Tests/web/notebook_check.js

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

let htmlPath = CommandLine.arguments[1]
let jsPath = CommandLine.arguments[2]
let webDir = URL(fileURLWithPath: htmlPath).deletingLastPathComponent()

var messages: [[String: Any]] = []

final class Handler: NSObject, WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if let body = message.body as? [String: Any] { messages.append(body) }
    }
}

final class Nav: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    init(_ webView: WKWebView) { self.webView = webView }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard let js = try? String(contentsOfFile: jsPath, encoding: .utf8) else {
                print("cannot read \(jsPath)"); exit(2)
            }
            webView.evaluateJavaScript(js) { result, error in
                if let error { print("JSERR \(error)"); exit(2) }
                guard let json = result as? String,
                      let data = json.data(using: .utf8),
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let results = object["results"] as? [[String: Any]] else {
                    print("bad javascript result: \(String(describing: result))"); exit(2)
                }
                var passed = 0
                var failed = 0
                func check(_ condition: Bool, _ name: String, _ info: String = "") {
                    if condition { passed += 1 } else { failed += 1; print("✗ \(name) \(info)") }
                }
                for item in results {
                    check((item["pass"] as? Bool) ?? false, (item["name"] as? String) ?? "", (item["info"] as? String) ?? "")
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    let types = messages.compactMap { $0["type"] as? String }
                    check(types.contains("ready"), "收到 ready 消息")
                    let executes = messages.filter { ($0["type"] as? String) == "execute" }
                    check(executes.count == 3, "⌘↩ 发出 3 条 execute 消息", "实际 \(executes.count)")
                    check((executes.first?["latex"] as? String) == "f\\left(x\\right)=x^2+2x", "execute 携带当前行 LaTeX", String(describing: executes.first?["latex"]))
                    check((executes.dropFirst().first?["latex"] as? String) == "let f(x) meet f(2x)=1", "meet 行 execute 携带完整 let…meet…", String(describing: executes.dropFirst().first?["latex"]))
                    check((executes.last?["latex"] as? String) == "\\begin{cases} x+y=3 \\\\ x-y=1 \\end{cases}", "联立行 execute 携带完整 cases LaTeX", String(describing: executes.last?["latex"]))
                    let syncs = messages.filter { ($0["type"] as? String) == "sync" }
                    check(syncs.count >= 3, "多次 sync 消息", "实际 \(syncs.count)")
                    if let first = syncs.first, let lines = first["lines"] as? [[String: Any]] {
                        check((lines.first?["latex"] as? String) == "\\frac{1}{2}+\\sqrt{4}", "首次 sync 携带初始 LaTeX")
                    } else {
                        check(false, "首次 sync 结构")
                    }
                    if let last = syncs.last, let lines = last["lines"] as? [[String: Any]] {
                        check(lines.count == 1, "最终 sync 只剩 1 行", "实际 \(lines.count)")
                    } else {
                        check(false, "最终 sync 结构")
                    }
                    print("记事本页面测试：\(passed) 通过，\(failed) 失败")
                    exit(failed == 0 ? 0 : 1)
                }
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("NAVFAIL \(error)"); exit(2)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        print("NAVFAIL-P \(error)"); exit(2)
    }
}

let configuration = WKWebViewConfiguration()
let handler = Handler()
configuration.userContentController.add(handler, name: "mathcalc")
let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 900, height: 700), configuration: configuration)
let nav = Nav(webView)
webView.navigationDelegate = nav
webView.loadFileURL(URL(fileURLWithPath: htmlPath), allowingReadAccessTo: webDir)
DispatchQueue.main.asyncAfter(deadline: .now() + 30) { print("TIMEOUT"); exit(3) }
app.run()
