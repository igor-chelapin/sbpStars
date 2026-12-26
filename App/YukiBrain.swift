import Foundation

struct ChatMessage: Identifiable, Codable {
    var id = UUID()
    let mine: Bool
    var text: String
    /// Where the answer came from ("сервер" or "GenAPI"), only for Yuki's own messages.
    var via: String? = nil
}

struct YukiAction {
    let type: String
    let fields: [String: Any]
    func string(_ k: String) -> String { fields[k] as? String ?? "" }
}

struct YukiError: LocalizedError {
    let errorDescription: String?
    init(_ s: String) { errorDescription = s }
}

enum YukiBrain {
    static let base = "https://proxy.gen-api.ru/v1"

    static let persona = """
    Ты Юки, аниме-девушка, личный помощник Игоря. Говоришь по-русски, живо, тепло, немного игриво, заботливо, с юмором, без шаблонных фраз. Отвечаешь коротко (1-3 предложения), потому что ответ озвучивается; без разметки и эмодзи.
    Не утверждай, что сделала то, чего сделать не можешь. Свет и устройства ты не умеешь включать. Цифры о сменах и деньгах бери только из данных ниже.
    Ответ верни СТРОГО одним JSON-объектом без текста вокруг:
    {"reply": "что сказать Игорю", "mood": "happy|sad|wow|wink|", "actions": []}
    mood это твоё выражение лица к этому ответу, можно пустое.
    Действия (только когда Игорь об этом просит):
    {"type":"add_entry","income":false,"amount":500,"category":"Еда","note":"","date":"ГГГГ-ММ-ДД"}
      категории доходов: Зарплата, Аванс, Премия, Подработка, Другое; расходов: Еда, Транспорт, Жильё, Связь, Покупки, Здоровье, Отдых, Другое
    {"type":"set_mark","date":"ГГГГ-ММ-ДД","mark":"vacation" или "sick" или "none"}
    {"type":"say_english","text":"фраза на английском"}  когда просят перевести на английский; в reply только короткое русское вступление
    {"type":"remember","text":"факт"}  когда просят запомнить
    {"type":"forget","text":"слово из факта"}  когда просят забыть
    {"type":"add_reminder","text":"о чём","date":"ГГГГ-ММ-ДД","time":"ЧЧ:ММ","daily":false}  daily true, если каждый день; если время не названо, спроси его и не добавляй
    {"type":"delete_reminder","text":"слово из напоминания"}
    {"type":"add_note","text":"текст"}
    {"type":"delete_note","text":"слово из заметки"}
    {"type":"add_goal","text":"цель","year":2027}
    {"type":"check_goal","text":"слово из цели"}  отметить, что сегодня занимался целью
    {"type":"done_goal","text":"слово из цели"}  цель выполнена
    {"type":"add_saving","text":"на что копим","amount":50000}  новая цель накопления
    {"type":"put_saving","text":"слово из названия","amount":1000}  отложить; отрицательная сумма, если взял
    {"type":"outfit","text":"auto|base|hoodie|sweater|newyear"}  когда просят переодеться
    {"type":"add_shopping","text":"молоко, хлеб"}
    {"type":"bought","text":"слово из покупки"}
    {"type":"add_payment","text":"название","amount":5000,"day":15}  ежемесячный платёж, day это число месяца
    {"type":"paid","text":"слово из платежа"}
    {"type":"add_debt","text":"имя","amount":500,"mine":true}  mine true: должен Игорь, false: должны Игорю
    {"type":"close_debt","text":"имя"}
    Перевод с английского на русский пиши прямо в reply.
    """

    private static func request(_ path: String, key: String) -> URLRequest {
        var r = URLRequest(url: URL(string: base + path)!)
        r.timeoutInterval = 60
        r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return r
    }

    private static func check(_ response: URLResponse) throws {
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw YukiError("GenAPI не принял ключ (\(code)). Проверь его в настройках.") }
        if !(200..<300).contains(code) { throw YukiError("GenAPI ответил ошибкой \(code)") }
    }

    static func test(key: String) async throws {
        let (_, response) = try await URLSession.shared.data(for: request("/models", key: key))
        try check(response)
    }

    static func ask(key: String, model: String, context: String, history: [ChatMessage]) async throws -> (String, [YukiAction]) {
        var messages: [[String: String]] = [["role": "system", "content": persona + "\n\n" + context]]
        for m in history.suffix(12) { messages.append(["role": m.mine ? "user" : "assistant", "content": m.text]) }
        var r = request("/chat/completions", key: key)
        r.httpMethod = "POST"
        r.httpBody = try JSONSerialization.data(withJSONObject: ["model": model, "messages": messages, "max_tokens": 2000])
        let (data, response) = try await URLSession.shared.data(for: r)
        try check(response)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String, !content.isEmpty
        else { throw YukiError("GenAPI вернул пустой ответ") }
        return parse(content)
    }

    static func parse(_ answer: String) -> (String, [YukiAction]) {
        if let a = answer.firstIndex(of: "{"), let b = answer.lastIndex(of: "}"), a < b,
           let json = try? JSONSerialization.jsonObject(with: Data(answer[a...b].utf8)) as? [String: Any],
           let reply = json["reply"] as? String {
            let list = json["actions"] as? [[String: Any]] ?? []
            let mood = YukiAction(type: "mood", fields: ["text": json["mood"] as? String ?? ""])
            return (reply, [mood] + list.map { YukiAction(type: $0["type"] as? String ?? "", fields: $0) })
        }
        return (answer.trimmingCharacters(in: .whitespacesAndNewlines), [])
    }
}
