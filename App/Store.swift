import Foundation

enum Mark: String, Codable { case vacation, sick
    var name: String { self == .vacation ? "отпуск" : "больничный" }
    var letter: String { self == .vacation ? "отп" : "бол" }
}

struct Entry: Codable, Identifiable {
    var id = UUID()
    var income: Bool
    var amount: Double
    var category: String
    var note: String
    var date: Date
}

@MainActor
final class Store: ObservableObject {
    @Published var marks: [String: Mark] = [:] { didSet { save(marks, "marks.json") } }
    @Published var entries: [Entry] = [] { didSet { save(entries, "money.json") } }

    @Published var memory: [String] = [] { didSet { save(memory, "yuki.json") } }

    init() {
        marks = load("marks.json") ?? [:]
        entries = load("money.json") ?? []
        memory = load("yuki.json") ?? []
    }

    private func url(_ name: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
    }
    private func load<T: Decodable>(_ name: String) -> T? {
        guard let d = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
    private func save<T: Encodable>(_ value: T, _ name: String) {
        if let d = try? JSONEncoder().encode(value) { try? d.write(to: url(name), options: .atomic) }
    }
}
