import Foundation

struct Question: Codable, Identifiable {
    let number: Int
    let text: String
    let options: [String]
    let answers: [String]
    var id: Int { number }
}

/// Reads a .docx test: "N) question", option lines, the right one highlighted with a marker.
final class Docx: NSObject, XMLParserDelegate {
    private var paragraphs: [(text: String, marked: Int)] = []
    private var text = ""
    private var marked = 0
    private var runText = ""
    private var runMarked = false
    private var inRun = false
    private var inText = false

    static func questions(from data: Data) throws -> [Question] {
        let xml = try entry("word/document.xml", in: data)
        let reader = Docx()
        let parser = XMLParser(data: xml)
        parser.delegate = reader
        guard parser.parse() else { throw YukiError("Не удалось прочитать документ") }
        let list = build(reader.paragraphs)
        if list.isEmpty { throw YukiError("В документе не нашлось вопросов вида «1) …»") }
        return list
    }

    private static func build(_ paragraphs: [(text: String, marked: Int)]) -> [Question] {
        var out: [Question] = []
        var number = 0
        var title = ""
        var options: [String] = []
        var answers: [String] = []
        func close() {
            if number > 0 { out.append(Question(number: number, text: title, options: options, answers: answers)) }
        }
        for p in paragraphs {
            let t = p.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty { continue }
            let digits = t.prefix { $0.isNumber }
            let rest = t.dropFirst(digits.count).drop { $0 == " " }
            if let n = Int(digits), rest.first == ")", abs(n - (number + 1)) <= 3 {
                close()
                number = n
                title = rest.dropFirst().trimmingCharacters(in: .whitespaces)
                options = []
                answers = []
            } else if number > 0 {
                options.append(t)
                if p.marked > 0 { answers.append(t) }
            }
        }
        close()
        return out
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
        switch name {
        case "w:p": text = ""; marked = 0
        case "w:r": inRun = true; runText = ""; runMarked = false
        case "w:t": inText = true
        case "w:tab", "w:br": if inRun { runText += " " }
        case "w:highlight": if inRun && a["w:val"] != "none" { runMarked = true }
        case "w:shd": if inRun && a["w:fill"]?.uppercased() == "FFFF00" { runMarked = true }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inText { runText += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        switch name {
        case "w:t": inText = false
        case "w:r":
            inRun = false
            text += runText
            if runMarked { marked += runText.trimmingCharacters(in: .whitespaces).count }
        case "w:p": paragraphs.append((text, marked)); text = ""; marked = 0
        default: break
        }
    }

    /// Minimal ZIP reader: finds one file through the central directory.
    private static func entry(_ wanted: String, in data: Data) throws -> Data {
        let b = [UInt8](data)
        func u16(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        let bad = YukiError("Это не файл .docx")
        guard b.count > 22 else { throw bad }
        var end = b.count - 22
        while end >= 0 && u32(end) != 0x06054b50 { end -= 1 }
        guard end >= 0 else { throw bad }
        var p = u32(end + 16)
        for _ in 0..<u16(end + 10) {
            guard p + 46 <= b.count, u32(p) == 0x02014b50 else { throw bad }
            let method = u16(p + 10), size = u32(p + 20), nameLen = u16(p + 28), local = u32(p + 42)
            guard p + 46 + nameLen <= b.count else { throw bad }
            if String(decoding: b[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self) == wanted {
                guard local + 30 <= b.count else { throw bad }
                let start = local + 30 + u16(local + 26) + u16(local + 28)
                guard start + size <= b.count else { throw bad }
                let raw = Data(b[start..<(start + size)])
                if method == 0 { return raw }
                return try (raw as NSData).decompressed(using: .zlib) as Data
            }
            p += 46 + nameLen + u16(p + 30) + u16(p + 32)
        }
        throw bad
    }
}
