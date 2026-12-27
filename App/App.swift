import SwiftUI
import NetworkExtension

@main
struct VPNTestApp: App { var body: some Scene { WindowGroup { TestView() } } }

@MainActor
final class Test: ObservableObject {
    @Published var log: [String] = []
    @Published var result = ""
    private var manager: NETunnelProviderManager?

    /// The id is read from the embedded extension, because the signer may rename it.
    private var extensionID: String? {
        guard let dir = Bundle.main.builtInPlugInsURL,
              let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil),
              let appex = items.first(where: { $0.pathExtension == "appex" }) else { return nil }
        return Bundle(url: appex)?.bundleIdentifier
    }

    func run() {
        log = []; result = "Проверяю…"
        Task {
            log.append("Приложение: \(Bundle.main.bundleIdentifier ?? "?")")
            guard let id = extensionID else { return fail("VPN-часть удалена при подписи. В ESign не удаляй расширения (PlugIns).") }
            log.append("VPN-часть: \(id)")
            do {
                let manager = try await NETunnelProviderManager.loadAllFromPreferences().first ?? NETunnelProviderManager()
                let p = NETunnelProviderProtocol()
                p.providerBundleIdentifier = id
                p.serverAddress = "тест"
                manager.protocolConfiguration = p
                manager.localizedDescription = "VPN тест"
                manager.isEnabled = true
                try await manager.saveToPreferences()
                try await manager.loadFromPreferences()
                self.manager = manager
                log.append("Профиль VPN сохранён")
                try manager.connection.startVPNTunnel()
                for _ in 0..<20 where manager.connection.status != .connected {
                    try await Task.sleep(for: .milliseconds(500))
                }
                if manager.connection.status == .connected {
                    result = "✅ VPN с твоей подписью РАБОТАЕТ"
                    (manager.connection as? NETunnelProviderSession).map { session in
                        try? session.sendProviderMessage(Data("ping".utf8)) { reply in
                            Task { @MainActor in self.log.append("Ответ VPN-части: \(reply.map { String(decoding: $0, as: UTF8.self) } ?? "нет")") }
                        }
                    }
                } else {
                    var why = "статус \(manager.connection.status.rawValue)"
                    do { try await manager.connection.fetchLastDisconnectError() } catch { why = describe(error) }
                    fail("VPN-часть не запустилась: \(why)")
                }
            } catch {
                fail(describe(error))
            }
        }
    }

    func stop() {
        manager?.connection.stopVPNTunnel()
        manager?.removeFromPreferences()
        result = "VPN выключен, тестовый профиль удалён"
    }
    private func describe(_ e: Error) -> String { let n = e as NSError; return "\(n.domain) \(n.code): \(n.localizedDescription)" }
    private func fail(_ text: String) { result = "❌ Не работает"; log.append(text) }
}

struct TestView: View {
    @StateObject private var test = Test()
    var body: some View {
        VStack(spacing: 16) {
            Text("Проверка VPN").font(.title.bold())
            Button("Проверить") { test.run() }.buttonStyle(.borderedProminent)
            Text(test.result).font(.headline).multilineTextAlignment(.center)
            ScrollView { Text(test.log.joined(separator: "\n")).font(.footnote.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            Button("Выключить и удалить профиль") { test.stop() }
        }
        .padding()
    }
}
