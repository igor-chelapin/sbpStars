import SwiftUI
import NetworkExtension

struct VPNServer: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var link: String
    var source: String   // "zpr" — личный ключ, "own" — своя ссылка, иначе адрес подписки
}

private let linkSchemes = ["vless://", "vmess://", "trojan://", "ss://", "socks://", "hysteria2://", "hy2://"]

@MainActor
final class VPNModel: ObservableObject {
    static let shared = VPNModel()

    @Published var servers: [VPNServer] = []
    @Published var selected: String = ""
    @Published var bypass = true
    @Published var status: NEVPNStatus = .disconnected
    @Published var message = ""
    @Published var busy = false

    // Вход в аккаунт Z.P.R.: держим только в памяти, не сохраняем
    var token = ""
    var origin = ""

    private var manager: NETunnelProviderManager?
    private var starting = false

    init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "vpn.servers"),
           let list = try? JSONDecoder().decode([VPNServer].self, from: data) { servers = list }
        selected = d.string(forKey: "vpn.selected") ?? ""
        if d.object(forKey: "vpn.bypass") != nil { bypass = d.bool(forKey: "vpn.bypass") }
        NotificationCenter.default.addObserver(forName: .NEVPNStatusDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshStatus() }
        }
        Task { await load() }
    }

    var isOn: Bool { status == .connected || status == .connecting || status == .reasserting }

    var statusText: String {
        switch status {
        case .connected: return "Подключено"
        case .connecting: return "Подключаюсь…"
        case .reasserting: return "Переподключаюсь…"
        case .disconnecting: return "Отключаюсь…"
        default: return "Выключено"
        }
    }

    private func save() {
        let d = UserDefaults.standard
        if let data = try? JSONEncoder().encode(servers) { d.set(data, forKey: "vpn.servers") }
        d.set(selected, forKey: "vpn.selected")
        d.set(bypass, forKey: "vpn.bypass")
    }

    private func load() async {
        manager = try? await NETunnelProviderManager.loadAllFromPreferences().first
        refreshStatus()
    }

    private func refreshStatus() {
        let new = manager?.connection.status ?? .disconnected
        let old = status
        status = new
        if new == .connected { starting = false; message = "" }
        if new == .disconnected && starting && old != .disconnected {
            starting = false
            showLastError()
        }
    }

    private func showLastError() {
        message = "Не удалось подключиться"
        if #available(iOS 16.0, *) {
            manager?.connection.fetchLastDisconnectError { [weak self] error in
                guard let text = error?.localizedDescription else { return }
                Task { @MainActor in self?.message = "Не удалось подключиться: " + text }
            }
        }
    }

    // Личный ключ с сервера Z.P.R. (входит в премиум)
    func fetchPersonal() async {
        if token.isEmpty { message = "Войдите в аккаунт, чтобы получить личный ключ"; return }
        guard let url = URL(string: origin + "/talk/api/vpn") else { return }
        var req = URLRequest(url: url)
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 20
        busy = true
        defer { busy = false }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            guard (resp as? HTTPURLResponse)?.statusCode == 200, let link = obj?["link"] as? String else {
                message = (obj?["error"] as? String) ?? "Сервер не выдал ключ"
                return
            }
            servers.removeAll { $0.source == "zpr" }
            servers.insert(VPNServer(id: "zpr", name: (obj?["name"] as? String) ?? "Z.P.R. VPN", link: link, source: "zpr"), at: 0)
            if selected.isEmpty || !servers.contains(where: { $0.id == selected }) { selected = "zpr" }
            save()
            message = ""
        } catch {
            message = "Нет связи с сервером"
        }
    }

    func add(_ text: String) async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return }
        if t.lowercased().hasPrefix("https://") {
            await subscribe(t)
            return
        }
        let found = parseLinks(t, source: "own")
        if found.isEmpty { message = "Не похоже на ссылку сервера или подписки"; return }
        servers.append(contentsOf: found.filter { n in !servers.contains { $0.link == n.link } })
        if selected.isEmpty { selected = servers.first?.id ?? "" }
        save()
        message = ""
    }

    func subscribe(_ address: String) async {
        guard let url = URL(string: address) else { message = "Неверный адрес подписки"; return }
        var req = URLRequest(url: url)
        req.setValue("v2rayNG/1.10", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 20
        busy = true
        defer { busy = false }
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            var body = String(data: data, encoding: .utf8) ?? ""
            if !body.contains("://") { body = decodeBase64(body) }
            let found = parseLinks(body, source: address)
            if found.isEmpty { message = "В подписке нет поддерживаемых серверов"; return }
            let previous = servers.first { $0.id == selected }
            servers.removeAll { $0.source == address }
            servers.append(contentsOf: found)
            if let p = previous, p.source == address {
                selected = (found.first { $0.name == p.name } ?? found[0]).id
            }
            if selected.isEmpty { selected = found[0].id }
            save()
            message = "Серверов в подписке: \(found.count)"
        } catch {
            message = "Не удалось загрузить подписку"
        }
    }

    func updateSubscriptions() async {
        let list = Set(servers.map { $0.source }.filter { $0.hasPrefix("http") })
        for s in list { await subscribe(s) }
        if !token.isEmpty { await fetchPersonal() }
    }

    private func decodeBase64(_ s: String) -> String {
        var t = s.components(separatedBy: .whitespacesAndNewlines).joined()
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        guard let d = Data(base64Encoded: t) else { return "" }
        return String(data: d, encoding: .utf8) ?? ""
    }

    private func parseLinks(_ text: String, source: String) -> [VPNServer] {
        var out: [VPNServer] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard linkSchemes.contains(where: { line.lowercased().hasPrefix($0) }) else { continue }
            var name = ""
            if let i = line.firstIndex(of: "#") {
                let frag = String(line[line.index(after: i)...])
                name = frag.removingPercentEncoding ?? frag
            }
            if name.isEmpty { name = "Сервер \(out.count + 1)" }
            out.append(VPNServer(id: UUID().uuidString, name: name, link: line, source: source))
        }
        return out
    }

    func remove(_ server: VPNServer) {
        servers.removeAll { $0.id == server.id }
        if selected == server.id { selected = servers.first?.id ?? "" }
        save()
    }

    func select(_ server: VPNServer) {
        selected = server.id
        save()
        if isOn { Task { await restart() } }
    }

    func setBypass(_ value: Bool) {
        bypass = value
        save()
        if isOn { Task { await restart() } }
    }

    private func restart() async {
        manager?.connection.stopVPNTunnel()
        for _ in 0..<25 {
            if (manager?.connection.status ?? .disconnected) == .disconnected { break }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        await start()
    }

    func toggle(_ on: Bool) {
        if on {
            Task { await start() }
        } else {
            starting = false
            manager?.connection.stopVPNTunnel()
        }
    }

    // Подписчик (ESign) может сменить идентификаторы, поэтому читаем их из самого расширения
    private func tunnelBundleId() -> String? {
        guard let dir = Bundle.main.builtInPlugInsURL,
              let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return nil }
        for u in items {
            guard let b = Bundle(url: u),
                  let ext = b.infoDictionary?["NSExtension"] as? [String: Any],
                  (ext["NSExtensionPointIdentifier"] as? String) == "com.apple.networkextension.packet-tunnel" else { continue }
            return b.bundleIdentifier
        }
        return nil
    }

    private func start() async {
        guard let server = servers.first(where: { $0.id == selected }) else {
            message = "Сначала выберите или добавьте сервер"
            return
        }
        guard let bundle = tunnelBundleId() else {
            message = "В приложении нет VPN-части: при подписи не удаляйте PlugIns"
            return
        }
        do {
            let m = try await NETunnelProviderManager.loadAllFromPreferences().first ?? NETunnelProviderManager()
            let p = NETunnelProviderProtocol()
            p.providerBundleIdentifier = bundle
            p.serverAddress = server.name
            p.providerConfiguration = ["link": server.link, "bypass": bypass]
            m.protocolConfiguration = p
            m.localizedDescription = "Z.P.R. VPN"
            m.isEnabled = true
            try await m.saveToPreferences()
            try await m.loadFromPreferences()
            manager = m
            starting = true
            message = ""
            try m.connection.startVPNTunnel()
            refreshStatus()
        } catch {
            starting = false
            message = "Ошибка: " + error.localizedDescription
        }
    }
}

struct VPNView: View {
    @ObservedObject var model = VPNModel.shared
    @State private var input = ""
    var close: () -> Void

    var body: some View {
        NavigationView {
            List {
                Section(footer: Text(model.message)) {
                    Toggle(isOn: Binding(get: { model.isOn }, set: { model.toggle($0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("VPN на весь телефон")
                            Text(model.statusText).font(.caption).foregroundColor(model.status == .connected ? .green : .secondary)
                        }
                    }
                    Toggle("Российские сайты напрямую", isOn: Binding(get: { model.bypass }, set: { model.setBypass($0) }))
                }
                Section(header: Text("Серверы")) {
                    if model.servers.isEmpty { Text("Пока нет серверов").foregroundColor(.secondary) }
                    ForEach(model.servers) { s in
                        Button { model.select(s) } label: {
                            HStack {
                                Text(s.name).foregroundColor(.primary)
                                Spacer()
                                if s.id == model.selected { Image(systemName: "checkmark") }
                            }
                        }
                        .swipeActions { Button("Удалить", role: .destructive) { model.remove(s) } }
                    }
                    Button("Обновить ключ и подписки") { Task { await model.updateSubscriptions() } }
                }
                Section(header: Text("Добавить"), footer: Text("Ссылка vless://, vmess://, trojan://, ss://, hy2:// или адрес подписки https://")) {
                    TextField("Вставьте ссылку", text: $input)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    Button("Добавить") {
                        let text = input
                        input = ""
                        Task { await model.add(text) }
                    }
                    .disabled(input.isEmpty)
                }
            }
            .navigationTitle("VPN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { Button("Готово") { close() } }
                ToolbarItem(placement: .navigationBarLeading) { if model.busy { ProgressView() } }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .task {
            if !model.token.isEmpty { await model.fetchPersonal() }
        }
    }
}
