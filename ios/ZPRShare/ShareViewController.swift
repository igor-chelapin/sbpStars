import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let groupId = "group.ru.zpr.chat"

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0, alpha: 0.35)
        process()
    }

    private func finish() {
        DispatchQueue.main.async { self.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil) }
    }

    private func process() {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupId)
        var dir: URL?
        if let r = root {
            let d = r.appendingPathComponent("share", isDirectory: true)
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
            dir = d
        }
        var text = ""
        var files: [[String: Any]] = []
        var skippedFiles = false
        let lock = NSLock()
        let group = DispatchGroup()
        for it in items {
            for p in it.attachments ?? [] {
                let isFile = p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
                    || p.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                    || p.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
                    || p.hasItemConformingToTypeIdentifier(UTType.audio.identifier)
                if isFile {
                    guard let dir = dir else { skippedFiles = true; continue }
                    var tid = UTType.data.identifier
                    if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) { tid = UTType.image.identifier }
                    else if p.hasItemConformingToTypeIdentifier(UTType.movie.identifier) { tid = UTType.movie.identifier }
                    group.enter()
                    p.loadFileRepresentation(forTypeIdentifier: tid) { url, _ in
                        defer { group.leave() }
                        guard let url = url else { return }
                        let name = url.lastPathComponent
                        let rel = UUID().uuidString.prefix(8) + "-" + name
                        let dest = dir.appendingPathComponent(String(rel))
                        try? FileManager.default.removeItem(at: dest)
                        guard (try? FileManager.default.copyItem(at: url, to: dest)) != nil else { return }
                        let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                        lock.lock()
                        files.append(["path": String(rel), "name": name, "type": mime])
                        lock.unlock()
                    }
                } else if p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    group.enter()
                    p.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { v, _ in
                        defer { group.leave() }
                        if let u = v as? URL {
                            lock.lock(); text += (text.isEmpty ? "" : "\n") + u.absoluteString; lock.unlock()
                        }
                    }
                } else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    group.enter()
                    p.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { v, _ in
                        defer { group.leave() }
                        if let t = v as? String {
                            lock.lock(); text += (text.isEmpty ? "" : "\n") + t; lock.unlock()
                        }
                    }
                }
            }
        }
        group.notify(queue: .main) {
            if let dir = dir {
                let o: [String: Any] = ["text": text, "files": files]
                if let d = try? JSONSerialization.data(withJSONObject: o) {
                    try? d.write(to: dir.appendingPathComponent("pending.json"), options: .atomic)
                }
                self.openHost(nil)
            } else if !text.isEmpty {
                var c = URLComponents(string: "zpr://share")!
                c.queryItems = [URLQueryItem(name: "text", value: String(text.prefix(4000)))]
                self.openHost(c.url)
            }
            if skippedFiles {
                let a = UIAlertController(title: "Z.P.R.", message: "Файлы можно отправлять, если приложение подписано с App Groups. Текст и ссылки отправляются без этого.", preferredStyle: .alert)
                a.addAction(UIAlertAction(title: "OK", style: .default) { _ in self.finish() })
                self.present(a, animated: true)
            } else {
                self.finish()
            }
        }
    }

    // Открыть основное приложение. Если iOS не даёт, файлы подхватятся при ручном открытии Z.P.R.
    private func openHost(_ u: URL?) {
        guard let url = u ?? URL(string: "zpr://share") else { return }
        var r: UIResponder? = self
        while let x = r {
            let sel = NSSelectorFromString("openURL:options:completionHandler:")
            if x.responds(to: sel) {
                typealias F = @convention(c) (AnyObject, Selector, URL, [String: Any], ((Bool) -> Void)?) -> Void
                let imp = x.method(for: sel)
                unsafeBitCast(imp, to: F.self)(x, sel, url, [:], nil)
                return
            }
            r = x.next
        }
    }
}
