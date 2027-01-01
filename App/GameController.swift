import OSLog
import UIKit
import WebKit

/// Owns the web view that runs the game and answers the messages the game sends.
///
/// The game itself is the `web` folder, copied into the app, so it runs with no connection.
@MainActor
final class GameController: NSObject {
    let webView: WKWebView
    private let saves = SaveStore()
    private let haptics = Haptics()
    private let gameCenter = GameCenter()
    private let log = Logger(subsystem: "com.chadjara.deadspan", category: "game")
    private let folder = Bundle.main.url(forResource: "web", withExtension: nil)

    override init() {
        let setup = WKWebViewConfiguration()
        setup.mediaTypesRequiringUserActionForPlayback = []
        setup.allowsInlineMediaPlayback = true
        setup.preferences.isTextInteractionEnabled = false  // there is no text to select, only buttons to tap
        webView = WKWebView(frame: .zero, configuration: setup)
        super.init()

        webView.navigationDelegate = self
        webView.allowsLinkPreview = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.delaysContentTouches = false
        #if DEBUG
        webView.isInspectable = true
        #endif

        webView.configuration.userContentController.add(self, name: "deadspan")
        saves.onCloudChange = { [weak self] json in self?.call("load", json) }
        load()
    }

    /// Pauses a run, for example when a call comes in.
    func pause() {
        webView.evaluateJavaScript("window.deadspan?.pause()", completionHandler: nil)
    }

    /// Draws the picture again: iOS may have dropped it while the app was in the background.
    func resume() {
        stopDelayingTouches()
        webView.evaluateJavaScript("window.deadspan?.resume()", completionHandler: nil)
    }

    /// Hands every touch to the game at once.
    ///
    /// By default UIKit holds touches back while it checks for scrolling and system swipes. That adds lag,
    /// and on a very busy device UIKit can crash while holding them (`_delayTouchesForEvent:inPhase:`).
    private func stopDelayingTouches() {
        var views: [UIView] = [webView]
        var parent = webView.superview
        while let view = parent {
            release(view)
            parent = view.superview
        }
        while let view = views.popLast() {
            release(view)
            views += view.subviews
        }
    }

    private func release(_ view: UIView) {
        for gesture in view.gestureRecognizers ?? [] where gesture.delaysTouchesBegan || gesture.delaysTouchesEnded {
            gesture.delaysTouchesBegan = false
            gesture.delaysTouchesEnded = false
            #if DEBUG
            log.debug("No longer delaying touches: \(String(describing: Swift.type(of: gesture)), privacy: .public)")
            #endif
        }
    }

    private func load() {
        guard let folder else {
            assertionFailure("The web folder is missing from the app.")
            return
        }
        let scripts = webView.configuration.userContentController
        scripts.removeAllUserScripts()
        if let save = saves.read(), let text = Self.javaScript(save) {
            scripts.addUserScript(WKUserScript(source: "window.deadspanSave = \(text);",
                                               injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        #if DEBUG
        // UI tests log every touch the page receives, to tell a lost tap from a broken button.
        if ProcessInfo.processInfo.environment["DEADSPAN_UITEST"] != nil {
            scripts.addUserScript(WKUserScript(source: """
            for (const kind of ['pointerdown', 'pointercancel', 'click']) addEventListener(kind, event =>
              window.webkit.messageHandlers.deadspan.postMessage({ type: 'log', text: kind + ' ' + event.target.id }), true);
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        #endif
        webView.loadFileURL(folder.appending(path: "index.html"), allowingReadAccessTo: folder)
    }

    private func call(_ function: String, _ argument: String) {
        guard let text = Self.javaScript(argument) else { return }
        webView.evaluateJavaScript("window.deadspan?.\(function)(\(text))", completionHandler: nil)
    }

    /// Writes text as a JavaScript string, with everything in it escaped.
    private static func javaScript(_ text: String) -> String? {
        guard let data = try? JSONEncoder().encode(text) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

extension GameController: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any] else { return }
        switch body["type"] as? String {
        case "save":
            if let json = body["json"] as? String { saves.write(json) }
        case "haptic":
            if let kind = body["k"] as? String { haptics.play(kind) }
        case "progress":
            gameCenter.report(Progress(body))
        case "gamecenter":
            gameCenter.show()
        case "ready":
            log.notice("The game is ready")
            stopDelayingTouches()
            gameCenter.signIn()
        case "log":
            if let text = body["text"] as? String { log.error("\(text.prefix(300), privacy: .public)") }
        default:
            break
        }
    }
}

extension GameController: WKNavigationDelegate {
    /// Only the app's own files may open. The web view can read nothing outside the web folder.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.request.url?.isFileURL == true ? .allow : .cancel
    }

    /// iOS can stop a web view in the background to free memory. Start the game again from the save.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        log.error("iOS stopped the web view. Loading the game again.")
        load()
    }
}
