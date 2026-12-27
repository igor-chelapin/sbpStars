import Foundation

enum Mark: String, Codable { case vacation, sick, extra
    var name: String { switch self { case .vacation: "отпуск"; case .sick: "больничный"; case .extra: "внеплановый выходной" } }
    var letter: String { switch self { case .vacation: "отп"; case .sick: "бол"; case .extra: "вых" } }
}

struct Entry: Codable, Identifiable {
    var id = UUID()
    var income: Bool
    var amount: Double
    var category: String
    var note: String
    var date: Date
}

struct Note: Codable, Identifiable {
    var id = UUID()
    var text: String
    var date = Date()
}

struct Reminder: Codable, Identifiable {
    var id = UUID()
    var text: String
    var date: Date
    var daily = false
}

struct Goal: Codable, Identifiable {
    var id = UUID()
    var title: String
    var year: Int
    var done = false
    var days: [String] = []
}

struct Saving: Codable, Identifiable {
    struct Step: Codable { var date: Date; var amount: Double }
    var id = UUID()
    var name: String
    var target: Double
    var steps: [Step] = []
    var saved: Double { steps.reduce(0) { $0 + $1.amount } }
    /// Date the target is reached at the average pace so far.
    var forecast: Date? {
        guard saved > 0, saved < target, let first = steps.map(\.date).min() else { return nil }
        let days = max(Date().timeIntervalSince(first) / 86400, 30)
        return Date().addingTimeInterval((target - saved) / (saved / days) * 86400)
    }
}

struct Pay: Codable {
    var rate = 196.0
    var hours = 8.0
    var nightHours = 3.0
    var nightExtra = 20.0
    var premium = 0.0
    var tax = 13.0
    var doubleHolidays = true

    struct Month { var shifts = 0; var hours = 0.0; var base = 0.0; var night = 0.0; var holiday = 0.0; var gross = 0.0; var net = 0.0; var away = 0 }
    func month(_ date: Date, marks: [String: Mark]) -> Month {
        let cal = Schedule.calendar
        let first = cal.date(from: cal.dateComponents([.year, .month], from: date))!.addingTimeInterval(43200)
        var m = Month()
        for i in 0..<cal.range(of: .day, in: .month, for: first)!.count {
            let d = cal.date(byAdding: .day, value: i, to: first)!
            let shift = Schedule.shift(d)
            if shift == .off { continue }
            if let mark = marks[Schedule.key(d)] { if mark != .extra { m.away += 1 }; continue }
            m.shifts += 1
            m.hours += hours
            m.base += hours * rate
            if shift == .night { m.night += nightHours * rate * nightExtra / 100 }
            if doubleHolidays && Schedule.holiday(d) != nil { m.holiday += hours * rate }
        }
        m.gross = m.base + m.night + m.holiday + (m.shifts > 0 ? premium : 0)
        m.net = m.gross * (1 - tax / 100)
        return m
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var marks: [String: Mark] = [:] { didSet { Schedule.skip(marks); save(marks, "marks.json"); replan() } }
    @Published var entries: [Entry] = [] { didSet { save(entries, "money.json") } }

    @Published var memory: [String] = [] { didSet { save(memory, "yuki.json") } }
    @Published var notes: [Note] = [] { didSet { save(notes, "notes.json") } }
    @Published var reminders: [Reminder] = [] { didSet { save(reminders, "reminders.json"); replan() } }
    @Published var goals: [Goal] = [] { didSet { save(goals, "goals.json") } }
    @Published var savings: [Saving] = [] { didSet { save(savings, "savings.json") } }
    @Published var trainer: [String: Int] = [:] { didSet { save(trainer, "trainer.json") } }
    @Published var shopping: [Item] = [] { didSet { save(shopping, "shopping.json") } }
    @Published var payments: [Payment] = [] { didSet { save(payments, "payments.json"); replan() } }
    @Published var debts: [Debt] = [] { didSet { save(debts, "debts.json") } }
    @Published var breaks = Breaks() { didSet { save(breaks, "breaks.json"); replan() } }
    @Published var pet = Pet() { didSet { save(pet, "pet.json") } }
    @Published var liked: [Short] = [] { didSet { save(liked, "liked.json") } }
    @Published var activity: [String] = [] { didSet { save(activity, "activity.json") } }
    @Published var pay = Pay() { didSet { save(pay, "pay.json") } }
    @Published var received: [String: Received] = [:] { didSet { save(received, "received.json") } }
    @Published var shiftAlerts = true { didSet { UserDefaults.standard.set(shiftAlerts, forKey: "shiftAlerts"); replan() } }

    init() {
        marks = load("marks.json") ?? [:]
        Schedule.skip(marks)
        entries = load("money.json") ?? []
        memory = load("yuki.json") ?? []
        notes = load("notes.json") ?? []
        reminders = load("reminders.json") ?? []
        goals = load("goals.json") ?? []
        savings = load("savings.json") ?? []
        trainer = load("trainer.json") ?? [:]
        pay = load("pay.json") ?? Pay()
        received = load("received.json") ?? [:]
        activity = load("activity.json") ?? []
        shopping = load("shopping.json") ?? []
        pet = load("pet.json") ?? Pet()
        liked = load("liked.json") ?? []
        payments = load("payments.json") ?? []
        debts = load("debts.json") ?? []
        breaks = load("breaks.json") ?? Breaks()
        shiftAlerts = UserDefaults.standard.object(forKey: "shiftAlerts") as? Bool ?? true
    }

    func replan() {
        Notifier.plan(reminders: reminders, marks: marks, shiftAlerts: shiftAlerts, breaks: breaks, payments: payments)
        WakeAlarm.sync(marks: marks)
    }

    struct Backup: Codable {
        var marks: [String: Mark]; var entries: [Entry]; var memory: [String]; var notes: [Note]
        var reminders: [Reminder]; var goals: [Goal]; var savings: [Saving]; var trainer: [String: Int]; var pay: Pay; var activity: [String]?
        var shopping: [Item]?; var payments: [Payment]?; var debts: [Debt]?; var breaks: Breaks?; var pet: Pet?; var liked: [Short]?; var received: [String: Received]?
    }
    func backup() throws -> Data {
        try JSONEncoder().encode(Backup(marks: marks, entries: entries, memory: memory, notes: notes,
                                        reminders: reminders, goals: goals, savings: savings, trainer: trainer, pay: pay, activity: activity,
                                        shopping: shopping, payments: payments, debts: debts, breaks: breaks, pet: pet, liked: liked, received: received))
    }
    func restore(_ data: Data) throws {
        let b = try JSONDecoder().decode(Backup.self, from: data)
        marks = b.marks; entries = b.entries; memory = b.memory; notes = b.notes
        reminders = b.reminders; goals = b.goals; savings = b.savings; trainer = b.trainer; pay = b.pay; activity = b.activity ?? []
        shopping = b.shopping ?? []; payments = b.payments ?? []; debts = b.debts ?? []; breaks = b.breaks ?? Breaks()
        pet = b.pet ?? Pet(); liked = b.liked ?? []; received = b.received ?? [:]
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
