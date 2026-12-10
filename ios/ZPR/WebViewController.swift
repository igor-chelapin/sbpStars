import UIKit
import WebKit

private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { target = t }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        target?.userContentController(c, didReceive: m)
    }
}

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    static let home = URL(string: "https://mebelfit.bitgems.online/talk/")!
    static let trustedSuffix = "bitgems.online"
    private let bg = UIColor(red: 0x17 / 255.0, green: 0x21 / 255.0, blue: 0x2B / 255.0, alpha: 1)
    private var web: WKWebView!
    private var outHandle: FileHandle?
    private var outURL: URL?
    private var downloads: [ObjectIdentifier: URL] = [:]

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func loadView() {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.applicationNameForUserAgent = "ZPR-iOS/1.1"
        cfg.websiteDataStore = WKWebsiteDataStore.default()
        let ucc = WKUserContentController()
        ucc.add(WeakHandler(self), name: "zpr")
        ucc.addUserScript(WKUserScript(source: bridgeScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        cfg.userContentController = ucc

        let w = WKWebView(frame: .zero, configuration: cfg)
        w.navigationDelegate = self
        w.uiDelegate = self
        w.isOpaque = false
        w.backgroundColor = bg
        w.scrollView.backgroundColor = bg
        w.scrollView.contentInsetAdjustmentBehavior = .never
        w.scrollView.bounces = false
        w.allowsBackForwardNavigationGestures = false
        if #available(iOS 16.4, *) { w.isInspectable = true }
        web = w
        view = w
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = bg
        web.load(URLRequest(url: WebViewController.home))
    }

    private func isTrusted(_ host: String?) -> Bool {
        guard let h = host else { return false }
        return h == WebViewController.trustedSuffix || h.hasSuffix("." + WebViewController.trustedSuffix)
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.shouldPerformDownload { decisionHandler(.download); return }
        guard let url = navigationAction.request.url else { decisionHandler(.allow); return }
        let scheme = (url.scheme ?? "").lowercased()
        if scheme == "http" || scheme == "https" {
            let mainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            if mainFrame && navigationAction.navigationType == .linkActivated && !isTrusted(url.host) {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
            return
        }
        if scheme == "about" || scheme == "blob" || scheme == "data" || scheme == "file" {
            decisionHandler(.allow)
            return
        }
        // tel:, mailto:, tg: и т.п.
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        retryLater()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        retryLater()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    private func retryLater() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self = self else { return }
            if self.web.url == nil {
                self.web.load(URLRequest(url: WebViewController.home))
            }
        }
    }

    // MARK: WKUIDelegate

    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if isTrusted(url.host) {
                webView.load(navigationAction.request)
            } else {
                UIApplication.shared.open(url)
            }
        }
        return nil
    }

    @available(iOS 15.0, *)
    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(isTrusted(origin.host) ? .grant : .deny)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(a, animated: true)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        a.addTextField { $0.text = defaultText }
        a.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(nil) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(a.textFields?.first?.text) })
        present(a, animated: true)
    }

    // MARK: Файлы, ключи и «Поделиться»

    private func safeName(_ n: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?*\"<>|\n\r\t")
        var out = n.components(separatedBy: bad).joined(separator: "_").trimmingCharacters(in: .whitespaces)
        if out.isEmpty { out = "file" }
        return String(out.prefix(100))
    }

    private func shareDir() -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("zpr-share", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private func documentsDir() -> URL {
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private func share(_ url: URL) {
        DispatchQueue.main.async {
            let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            if let pop = vc.popoverPresentationController {
                pop.sourceView = self.view
                pop.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1, height: 1)
                pop.permittedArrowDirections = []
            }
            var top: UIViewController = self
            while let p = top.presentedViewController { top = p }
            top.present(vc, animated: true)
        }
    }

    private func closeOut() {
        try? outHandle?.close()
        outHandle = nil
        outURL = nil
    }

    private func loadKeyFiles() -> [String: String] {
        var out: [String: String] = [:]
        let dir = documentsDir()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        for n in names where n.hasSuffix(".json") {
            let u = dir.appendingPathComponent(n)
            guard let t = try? String(contentsOf: u, encoding: .utf8),
                  let data = t.data(using: .utf8),
                  let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  (o["zpr"] as? Int) == 1,
                  let uid = o["u"] as? String else { continue }
            out[uid] = t
        }
        return out
    }

    private func saveKeys(_ uid: String, _ text: String) {
        let allowed = CharacterSet.alphanumerics
        let id = String(uid.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        let url = documentsDir().appendingPathComponent("zpr-keys-" + id + ".json")
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    // Дата окончания подписи приложения (из embedded.mobileprovision), мс; 0 — не удалось определить
    private func signExpiryMs() -> Int64 {
        guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
              let d = FileManager.default.contents(atPath: path),
              let a = d.range(of: Data("<?xml".utf8)),
              let b = d.range(of: Data("</plist>".utf8)) else { return 0 }
        let xml = d.subdata(in: a.lowerBound..<b.upperBound)
        guard let o = try? PropertyListSerialization.propertyList(from: xml, options: [], format: nil) as? [String: Any],
              let date = o["ExpirationDate"] as? Date else { return 0 }
        return Int64(date.timeIntervalSince1970 * 1000)
    }

    private func bridgeScript() -> String {
        let data = (try? JSONSerialization.data(withJSONObject: loadKeyFiles())) ?? Data("{}".utf8)
        let json = String(data: data, encoding: .utf8) ?? "{}"
        let exp = signExpiryMs()
        return """
        (function(){var K=\(json);
        var q=function(o){try{window.webkit.messageHandlers.zpr.postMessage(o)}catch(e){}};
        window.ZPRApp={ios:true,signExp:\(exp),
        begin:function(n,m){q({a:'begin',n:n,m:m})},
        append:function(b){q({a:'append',b:b})},
        end:function(){q({a:'end'})},
        saveKeys:function(u,t){K[u]=t;q({a:'keys',u:u,t:t});return true},
        loadKeys:function(u){return K[u]||''},
        keysAccess:function(){return true},
        keysPerm:function(){}};})();
        """
    }

    // MARK: WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard isTrusted(message.frameInfo.request.url?.host),
              let d = message.body as? [String: Any],
              let a = d["a"] as? String else { return }
        switch a {
        case "begin":
            closeOut()
            let url = shareDir().appendingPathComponent(safeName((d["n"] as? String) ?? "file"))
            try? FileManager.default.removeItem(at: url)
            FileManager.default.createFile(atPath: url.path, contents: nil)
            outHandle = try? FileHandle(forWritingTo: url)
            outURL = url
        case "append":
            if let b = d["b"] as? String,
               let data = Data(base64Encoded: b, options: .ignoreUnknownCharacters) {
                try? outHandle?.write(contentsOf: data)
            }
        case "end":
            let u = outURL
            closeOut()
            if let u = u { share(u) }
        case "keys":
            if let uid = d["u"] as? String, let t = d["t"] as? String { saveKeys(uid, t) }
        default:
            break
        }
    }

    // MARK: WKDownloadDelegate

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let url = shareDir().appendingPathComponent(safeName(suggestedFilename))
        try? FileManager.default.removeItem(at: url)
        downloads[ObjectIdentifier(download)] = url
        completionHandler(url)
    }

    func downloadDidFinish(_ download: WKDownload) {
        if let u = downloads.removeValue(forKey: ObjectIdentifier(download)) { share(u) }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloads.removeValue(forKey: ObjectIdentifier(download))
    }
}
