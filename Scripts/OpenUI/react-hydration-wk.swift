import AppKit
import Foundation
import Darwin
import WebKit

@MainActor
final class HydrationHarness: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKScriptMessageHandlerWithReply {
    let assets: URL
    let bootstrap: String
    let tests: String
    let output: URL
    var webView: WKWebView!
    var window: NSWindow!
    var exitCode: Int32 = 2
    var completed = false

    init(assets: URL, bootstrap: String, tests: String, output: URL) {
        self.assets = assets
        self.bootstrap = bootstrap
        self.tests = tests
        self.output = output
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "hanlinOpenUI")
        configuration.userContentController.addUserScript(
            WKUserScript(source: bootstrap, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 700, height: 900),
                            configuration: configuration)
        webView.navigationDelegate = self
        window = NSWindow(contentRect: webView.frame, styleMask: [.titled],
                          backing: .buffered, defer: false)
        window.contentView = webView
        window.orderFront(nil)
        webView.loadFileURL(assets.appendingPathComponent("index.html"),
                            allowingReadAccessTo: assets)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            do {
                _ = try await webView.evaluateJavaScript(tests + "\n;null;")
                let value = try await webView.callAsyncJavaScript(
                    "return JSON.stringify(await window.__runHanlinHydrationSuite());",
                    arguments: [:], in: nil, contentWorld: .page
                )
                guard let json = value as? String,
                      let data = json.data(using: .utf8),
                      let result = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    finish(["passed": false, "harnessError": "Invalid JSON result transport",
                            "returnType": String(reflecting: type(of: value)),
                            "returnValue": String(describing: value)], code: 2)
                    return
                }
                guard let counts = result["counts"] as? [String: Int],
                      counts["pass", default: 0] + counts["fail", default: 0] == 8,
                      counts["skip"] == 0 else {
                    finish(["passed": false, "harnessError": "Expected exactly eight cases", "result": result], code: 2)
                    return
                }
                finish(result, code: result["passed"] as? Bool == true ? 0 : 1)
            } catch {
                finish(["passed": false, "harnessError": String(describing: error)], code: 2)
            }
        }
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        do {
            let data = try JSONSerialization.data(withJSONObject: message.body, options: [.sortedKeys])
            let json = String(decoding: data, as: UTF8.self)
            Task { @MainActor in
                do {
                    _ = try await webView.evaluateJavaScript("window.__receiveHanlinProofMessage(" + json + ");null;")
                    replyHandler(NSNull(), nil)
                } catch { replyHandler(nil, String(describing: error)) }
            }
        } catch { replyHandler(nil, String(describing: error)) }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(["passed": false, "navigationError": String(describing: error)], code: 2)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        finish(["passed": false, "navigationError": String(describing: error)], code: 2)
    }

    func finish(_ result: [String: Any], code: Int32) {
        guard !completed else { return }
        completed = true
        do {
            let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: output, options: .atomic)
            print(String(decoding: data, as: UTF8.self))
            exitCode = code
        } catch {
            print("Harness result write failed: \(error)")
            exitCode = 2
        }
        window?.close()
        Darwin.exit(exitCode)
    }
}

let args = CommandLine.arguments
guard args.count == 5 else {
    fatalError("Usage: harness <asset-directory> <bootstrap.js> <tests.js> <result.json>")
}
let application = NSApplication.shared
let harness = HydrationHarness(
    assets: URL(fileURLWithPath: args[1], isDirectory: true),
    bootstrap: try String(contentsOfFile: args[2], encoding: .utf8),
    tests: try String(contentsOfFile: args[3], encoding: .utf8),
    output: URL(fileURLWithPath: args[4])
)
application.delegate = harness
application.run()
exit(harness.exitCode)
