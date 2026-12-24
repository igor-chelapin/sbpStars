import Foundation

enum Shift { case morning, night, off
    var name: String { switch self { case .morning: "утро"; case .night: "ночь"; case .off: "выходной" } }
    var time: String { switch self { case .morning: "7:00–16:00"; case .night: "16:00–01:00"; case .off: "" } }
    var letter: String { switch self { case .morning: "У"; case .night: "Н"; case .off: "В" } }
}

/// 2 mornings, 2 nights, 2 days off, counted from 20 October 2026.
enum Schedule {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "ru_RU")
        c.firstWeekday = 2
        return c
    }()
    static let anchor = calendar.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 12))!

    static func days(_ date: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: anchor), to: calendar.startOfDay(for: date)).day ?? 0
    }
    static func shift(_ date: Date) -> Shift {
        let k = ((days(date) % 6) + 6) % 6
        return k < 2 ? .morning : k < 4 ? .night : .off
    }
    /// Smoke-break queue 1...3 over working shifts, 27.10.2026 = 1.
    static func queue(_ date: Date) -> Int? {
        let diff = days(date)
        let k = ((diff % 6) + 6) % 6
        if k >= 4 { return nil }
        let idx = Int((Double(diff) / 6).rounded(.down)) * 4 + k
        return (((idx - 5) % 3) + 3) % 3 + 1
    }
    static let holidays: [String: String] = [
        "1-1": "Новогодние каникулы", "1-2": "Новогодние каникулы", "1-3": "Новогодние каникулы", "1-4": "Новогодние каникулы",
        "1-5": "Новогодние каникулы", "1-6": "Новогодние каникулы", "1-7": "Рождество", "1-8": "Новогодние каникулы",
        "2-23": "День защитника Отечества", "3-8": "Женский день", "5-1": "Праздник Весны и Труда",
        "5-9": "День Победы", "6-12": "День России", "11-4": "День народного единства"]
    static func holiday(_ date: Date) -> String? {
        let c = calendar.dateComponents([.month, .day], from: date)
        return holidays["\(c.month!)-\(c.day!)"]
    }
    static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
