import UIKit
import WebKit
import PhotosUI
import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { target = t }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        target?.userContentController(c, didReceive: m)
    }
}

private final class ReplyHandler: NSObject, WKScriptMessageHandlerWithReply {
    weak var target: WebViewController?
    init(_ t: WebViewController) { target = t }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        if let t = target { t.handleReply(m, replyHandler) } else { replyHandler(nil, "gone") }
    }
}

final class WebViewController: UIViewController, PHPickerViewControllerDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    static let home = URL(string: "https://mebelfit.bitgems.online/talk/")!
    static let trustedSuffix = "bitgems.online"
    private let bg = UIColor(red: 0x17 / 255.0, green: 0x21 / 255.0, blue: 0x2B / 255.0, alpha: 1)
    private var web: WKWebView!
    private var outHandle: FileHandle?
    private var outURL: URL?
    private var downloads: [ObjectIdentifier: URL] = [:]
    private var regFiles: [String: URL] = [:]
    static let groupId = "group.ru.zpr.chat"

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func loadView() {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.applicationNameForUserAgent = "ZPR-iOS/1.1"
        cfg.websiteDataStore = WKWebsiteDataStore.default()
        let ucc = WKUserContentController()
        ucc.add(WeakHandler(self), name: "zpr")
        ucc.addScriptMessageHandler(ReplyHandler(self), contentWorld: .page, name: "zprr")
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
        if webView.url == nil { showVPNButton(true) }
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
        keysPerm:function(){},
        download:function(u,t,n,m){q({a:'dl',u:u,t:t,n:n,m:m})},
        pickVideo:function(){q({a:'pickvid'})},
        _pend:'',
        shareTake:function(){var p=this._pend;this._pend='';return p}};
        setInterval(function(){
        var b=document.getElementById('sBody'),t=document.querySelector('#settings .ttl');
        if(!b||!t||t.textContent!=='Настройки'||!b.firstChild||document.getElementById('zprVpnRow'))return;
        var r=document.createElement('button');r.id='zprVpnRow';r.className='btn sec s-btn';r.textContent='VPN на весь телефон';
        r.addEventListener('click',function(){var a={};try{a=JSON.parse(localStorage.getItem('zpr_s'))||{}}catch(e){}
        q({a:'vpn',tok:a.tok||'',o:location.origin})});
        b.insertBefore(r,b.firstChild)},500);})();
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
        case "dl":
            if let u = d["u"] as? String, let t = d["t"] as? String {
                nativeDownload(u, t, (d["n"] as? String) ?? "file")
            }
        case "pickvid":
            pickVideo()
        case "vpn":
            openVPN(token: (d["tok"] as? String) ?? "", origin: (d["o"] as? String) ?? "")
        default:
            break
        }
    }

    // MARK: VPN

    private func openVPN(token: String, origin: String) {
        let model = VPNModel.shared
        if !token.isEmpty { model.token = token }
        if let u = URL(string: origin), u.scheme == "https", isTrusted(u.host) {
            model.origin = origin
        } else if model.origin.isEmpty {
            model.origin = "https://" + (WebViewController.home.host ?? "")
        }
        var top: UIViewController = self
        while let p = top.presentedViewController { top = p }
        if top is UIHostingController<VPNView> { return }
        let host = UIHostingController(rootView: VPNView(close: { [weak self] in self?.dismiss(animated: true) }))
        top.present(host, animated: true)
    }

    // Если сервер не открывается, VPN можно включить прямо с этого экрана
    private lazy var vpnButton: UIButton = {
        let b = UIButton(type: .system)
        b.setTitle("Не открывается? Включить VPN", for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        b.addTarget(self, action: #selector(vpnTapped), for: .touchUpInside)
        b.translatesAutoresizingMaskIntoConstraints = false
        return b
    }()

    @objc private func vpnTapped() { openVPN(token: "", origin: "") }

    private func showVPNButton(_ show: Bool) {
        if !show { vpnButton.removeFromSuperview(); return }
        if vpnButton.superview != nil { return }
        web.addSubview(vpnButton)
        NSLayoutConstraint.activate([
            vpnButton.centerXAnchor.constraint(equalTo: web.centerXAnchor),
            vpnButton.centerYAnchor.constraint(equalTo: web.centerYAnchor)
        ])
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        showVPNButton(false)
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

    // MARK: Нативное скачивание потоком

    private func js(_ code: String) {
        DispatchQueue.main.async { self.web.evaluateJavaScript(code, completionHandler: nil) }
    }

    private func jsStr(_ t: String) -> String {
        if let d = try? JSONSerialization.data(withJSONObject: [t]), let x = String(data: d, encoding: .utf8) {
            return String(x.dropFirst().dropLast())
        }
        return "\"\""
    }

    private func toastJS(_ t: String) {
        js("window.__zprMsg&&window.__zprMsg(\(jsStr(t)))")
    }

    private func nativeDownload(_ urlStr: String, _ token: String, _ name: String) {
        guard let u = URL(string: urlStr), u.scheme == "https", isTrusted(u.host) else { return }
        var req = URLRequest(url: u)
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 120
        toastJS("Скачивание: " + name)
        let task = URLSession.shared.downloadTask(with: req) { [weak self] tmp, resp, err in
            guard let self = self else { return }
            guard let tmp = tmp, let h = resp as? HTTPURLResponse, h.statusCode == 200 else {
                self.toastJS("Не удалось скачать файл")
                return
            }
            let dest = self.shareDir().appendingPathComponent(self.safeName(name))
            try? FileManager.default.removeItem(at: dest)
            do {
                try FileManager.default.moveItem(at: tmp, to: dest)
                self.share(dest)
            } catch {
                self.toastJS("Не удалось сохранить файл")
            }
        }
        task.resume()
    }

    // MARK: Чтение файлов для веб-части (по кускам)

    func handleReply(_ m: WKScriptMessage, _ reply: @escaping (Any?, String?) -> Void) {
        guard isTrusted(m.frameInfo.request.url?.host),
              let d = m.body as? [String: Any], (d["a"] as? String) == "read",
              let id = d["id"] as? String, let url = regFiles[id],
              let off = d["off"] as? Int, let len = d["len"] as? Int, len > 0, len <= 4_194_304 else {
            reply(nil, "bad")
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let h = try FileHandle(forReadingFrom: url)
                defer { try? h.close() }
                try h.seek(toOffset: UInt64(off))
                let data = try h.read(upToCount: len) ?? Data()
                reply(data.base64EncodedString(), nil)
            } catch {
                reply(nil, "read")
            }
        }
    }

    private func registerFile(_ url: URL) -> String {
        let id = UUID().uuidString
        regFiles[id] = url
        return id
    }

    // MARK: Видео со сжатием

    private func pickVideo() {
        DispatchQueue.main.async {
            var cfg = PHPickerConfiguration(photoLibrary: .shared())
            cfg.filter = .videos
            cfg.selectionLimit = 1
            cfg.preferredAssetRepresentationMode = .current
            let p = PHPickerViewController(configuration: cfg)
            p.delegate = self
            var top: UIViewController = self
            while let x = top.presentedViewController { top = x }
            top.present(p, animated: true)
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let r = results.first else { return }
        let ip = r.itemProvider
        guard ip.hasItemConformingToTypeIdentifier(UTType.movie.identifier) else { return }
        toastJS("Сжатие видео…")
        ip.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { [weak self] url, _ in
            guard let self = self, let url = url else { self?.toastJS("Не удалось открыть видео"); return }
            let tmpIn = self.shareDir().appendingPathComponent("in-" + UUID().uuidString + "." + (url.pathExtension.isEmpty ? "mov" : url.pathExtension))
            do { try FileManager.default.copyItem(at: url, to: tmpIn) } catch { self.toastJS("Не удалось открыть видео"); return }
            self.compress(tmpIn)
        }
    }

    private func compress(_ input: URL) {
        let asset = AVURLAsset(url: input)
        let out = shareDir().appendingPathComponent("video-" + String(UUID().uuidString.prefix(8)) + ".mp4")
        try? FileManager.default.removeItem(at: out)
        guard let ex = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1280x720) else {
            toastJS("Сжатие недоступно, отправьте через «Фото или видео»")
            return
        }
        ex.outputURL = out
        ex.outputFileType = .mp4
        ex.shouldOptimizeForNetworkUse = true
        ex.exportAsynchronously { [weak self] in
            guard let self = self else { return }
            defer { try? FileManager.default.removeItem(at: input) }
            guard ex.status == .completed,
                  let size = (try? FileManager.default.attributesOfItem(atPath: out.path))?[.size] as? Int else {
                self.toastJS("Не удалось сжать видео")
                return
            }
            let id = self.registerFile(out)
            let o: [String: Any] = ["id": id, "name": out.lastPathComponent, "type": "video/mp4", "size": size]
            if let d = try? JSONSerialization.data(withJSONObject: o), let t = String(data: d, encoding: .utf8) {
                self.js("window.__zprVid&&window.__zprVid(" + t + ")")
            }
        }
    }

    // MARK: «Поделиться в Z.P.R.»

    func handleURL(_ url: URL) {
        guard url.scheme == "zpr" else { return }
        if let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let t = c.queryItems?.first(where: { $0.name == "text" })?.value, !t.isEmpty {
            setPending(text: t, files: [])
        }
        checkShare()
    }

    private func setPending(text: String, files: [[String: Any]]) {
        let o: [String: Any] = ["text": text, "files": files]
        guard let d = try? JSONSerialization.data(withJSONObject: o), let t = String(data: d, encoding: .utf8) else { return }
        js("window.ZPRApp&&(window.ZPRApp._pend=" + jsStr(t) + ")")
    }

    func checkShare() {
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WebViewController.groupId) else { return }
        let dir = root.appendingPathComponent("share", isDirectory: true)
        let pj = dir.appendingPathComponent("pending.json")
        if let old = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) {
            for u in old where u.lastPathComponent != "pending.json" {
                if let d = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                   Date().timeIntervalSince(d) > 86400 { try? FileManager.default.removeItem(at: u) }
            }
        }
        guard let data = try? Data(contentsOf: pj),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        try? FileManager.default.removeItem(at: pj)
        var files: [[String: Any]] = []
        for f in (o["files"] as? [[String: Any]]) ?? [] {
            guard let rel = f["path"] as? String else { continue }
            let u = dir.appendingPathComponent(rel)
            guard FileManager.default.fileExists(atPath: u.path) else { continue }
            let size = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? Int ?? 0
            let id = registerFile(u)
            files.append(["id": id, "name": (f["name"] as? String) ?? u.lastPathComponent,
                          "type": (f["type"] as? String) ?? "application/octet-stream", "size": size, "ios": 1])
        }
        let text = (o["text"] as? String) ?? ""
        if text.isEmpty && files.isEmpty { return }
        setPending(text: text, files: files)
    }
}
