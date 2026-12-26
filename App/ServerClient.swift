import Foundation
import Security

/// Address and token of the home Yuki server live only in the iPhone keychain, never in the code.
enum ServerKeychain {
    private static func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: name,
         kSecAttrAccount as String: "key"]
    }
    static func read(_ name: String) -> String {
        var q = query(name)
        q[kSecReturnData as String] = true
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return "" }
        return String(decoding: d, as: UTF8.self)
    }
    @discardableResult
    static func save(_ name: String, _ value: String) -> Bool {
        SecItemDelete(query(name) as CFDictionary)
        if value.isEmpty { return true }
        var q = query(name)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    static let urlName = "neon.server.url"
    static let tokenName = "neon.server.token"
}

enum ServerError: LocalizedError {
    case notConfigured, unauthorized, unreachable, bad(Int), empty
    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Сервер Юки не настроен"
        case .unauthorized: return "Сервер не принял токен"
        case .unreachable: return "Юки вне дома"
        case .bad(let c): return "Сервер ответил ошибкой \(c)"
        case .empty: return "Сервер вернул пустой ответ"
        }
    }
}

struct RoomState: Decodable {
    var temp: Double?
    var humidity: Double?
    var lightPercent: Double?
    var lightOn: Bool?
    var ageS: Double?
    enum CodingKeys: String, CodingKey { case temp, humidity, lightPercent = "light_percent", lightOn = "light_on", ageS = "age_s" }
}
struct PresenceState: Decodable {
    var atHome: Bool?
    var sinceMin: Double?
    enum CodingKeys: String, CodingKey { case atHome = "at_home", sinceMin = "since_min" }
}
struct CareState: Decodable {
    var enabled: Bool?
    var night: Bool?
    var nightSince: String?
    var nightUntil: String?
    var snoozedUntil: String?
    enum CodingKeys: String, CodingKey { case enabled, night, nightSince = "night_since", nightUntil = "night_until", snoozedUntil = "snoozed_until" }
}
struct TrafficState: Decodable {
    var enabled: Bool?
    var running: Bool?
}
struct HomeState: Decodable {
    var room: RoomState?
    var presence: PresenceState?
    var care: CareState?
    var traffic: TrafficState?
}

struct ServerReply {
    let reply: String
    let actions: [YukiAction]
}

/// Talks to Yuki on the home server. Every failure is a typed ServerError, nothing here can crash the app.
enum ServerClient {
    static let enabledKey = "yuki.useServer"

    static var url: String { normalize(ServerKeychain.read(ServerKeychain.urlName)) }
    static var token: String { ServerKeychain.read(ServerKeychain.tokenName).trimmingCharacters(in: .whitespacesAndNewlines) }
    static var configured: Bool { !url.isEmpty && !token.isEmpty }
    /// On by default as soon as an address and a token are set.
    static var enabled: Bool { configured && (UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true) }

    static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") { s = "http://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    private static func request(_ path: String, method: String = "GET", body: Any? = nil, timeout: TimeInterval) throws -> URLRequest {
        guard configured, let u = URL(string: url + path) else { throw ServerError.notConfigured }
        var r = URLRequest(url: u)
        r.httpMethod = method
        r.timeoutInterval = timeout
        r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return r
    }

    private static func send(_ r: URLRequest) async throws -> Data {
        let data: Data, response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: r) }
        catch { throw ServerError.unreachable }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw ServerError.unauthorized }
        if !(200..<300).contains(code) { throw ServerError.bad(code) }
        return data
    }

    // MARK: ping with a 30 second cache

    private static var cachedAt = Date.distantPast
    private static var cachedOK = false

    @discardableResult
    static func ping(timeout: TimeInterval = 2, force: Bool = false) async throws -> Bool {
        if !force, Date().timeIntervalSince(cachedAt) < 30 {
            if cachedOK { return true }
            throw ServerError.unreachable
        }
        do {
            let data = try await send(request("/v1/phone/ping", timeout: timeout))
            let ok = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["ok"] as? Bool ?? false
            cachedAt = Date(); cachedOK = ok
            if !ok { throw ServerError.unreachable }
            return true
        } catch let e as ServerError {
            if case .unauthorized = e { cachedAt = .distantPast } else { cachedAt = Date(); cachedOK = false }
            throw e
        }
    }

    static func chat(text: String, history: [ChatMessage], context: String) async throws -> ServerReply {
        try await ping(timeout: 3)
        let past = history.suffix(12).map { ["mine": $0.mine, "text": $0.text] as [String: Any] }
        let body: [String: Any] = ["text": text, "session_id": "neon", "persona": YukiBrain.persona, "context": context, "history": past]
        let data = try await send(request("/v1/phone/chat", method: "POST", body: body, timeout: 60))
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let reply = json["reply"] as? String, !reply.isEmpty else { throw ServerError.empty }
        let list = json["actions"] as? [[String: Any]] ?? []
        let mood = YukiAction(type: "mood", fields: ["text": json["mood"] as? String ?? ""])
        return ServerReply(reply: reply, actions: [mood] + list.map { YukiAction(type: $0["type"] as? String ?? "", fields: $0) })
    }

    static func home() async throws -> HomeState {
        let data = try await send(request("/v1/phone/home", timeout: 4))
        guard let s = try? JSONDecoder().decode(HomeState.self, from: data) else { throw ServerError.empty }
        return s
    }

    @discardableResult
    static func action(_ name: String, minutes: Int? = nil) async throws -> String {
        var body: [String: Any] = ["action": name]
        if let minutes { body["minutes"] = minutes }
        let data = try await send(request("/v1/phone/action", method: "POST", body: body, timeout: 10))
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if json?["ok"] as? Bool == false { throw ServerError.bad(0) }
        return json?["message"] as? String ?? ""
    }
}

/// Lets the Home tab hand a phrase to Yuki's chat and switch to it.
@MainActor
final class ChatBridge: ObservableObject {
    @Published var tab = 0
    @Published var pending: String?
    func ask(_ text: String) { pending = text; tab = 0 }
}

struct YukiAnswer {
    let reply: String
    let actions: [YukiAction]
    let via: String
    /// Extra line when the server was reachable but refused us.
    let note: String?
}

extension YukiBrain {
    /// Home server first, then GenAPI exactly as before. `history` already ends with the user's message.
    static func respond(key: String, model: String, context: String, history: [ChatMessage]) async throws -> YukiAnswer {
        var note: String?
        if ServerClient.enabled, let last = history.last, last.mine {
            do {
                let r = try await ServerClient.chat(text: last.text, history: Array(history.dropLast()), context: context)
                return YukiAnswer(reply: r.reply, actions: r.actions, via: "сервер", note: nil)
            } catch let e as ServerError {
                if case .unauthorized = e { note = "Сервер не принял токен, отвечаю через GenAPI." }
                if key.isEmpty {
                    if case .unreachable = e { throw YukiError("Юки вне дома, а ключ GenAPI не задан.") }
                    throw YukiError(e.localizedDescription)
                }
            } catch {
                if key.isEmpty { throw error }
            }
        }
        let (reply, actions) = try await ask(key: key, model: model, context: context, history: history)
        return YukiAnswer(reply: reply, actions: actions, via: "GenAPI", note: note)
    }
}
