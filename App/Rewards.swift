import SwiftUI

extension Store {
    var xp: Int {
        goals.reduce(0) { $0 + $1.days.count * 10 + ($1.done ? 100 : 0) }
            + trainer.values.reduce(0) { $0 + $1 * 3 }
            + savings.reduce(0) { $0 + $1.steps.filter { $0.amount > 0 }.count * 15 }
            + activity.count * 5
    }
    var level: Int { xp / 100 + 1 }
    /// Days in a row with a goal mark, a trainer answer or a deposit. Today may still be empty.
    var streak: Int {
        let days = Set(activity)
        let cal = Schedule.calendar
        var d = Date()
        if !days.contains(Schedule.key(d)) { d = cal.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while days.contains(Schedule.key(d)) { n += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }
        return n
    }
    func touch() {
        let today = Schedule.key(Date())
        if !activity.contains(today) { activity.append(today) }
    }
}

struct RewardsView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let learned = store.trainer.values.filter { $0 >= 2 }.count
        let saved = store.savings.reduce(0) { $0 + max($1.saved, 0) }
        let marks = store.goals.reduce(0) { $0 + $1.days.count }
        let badges: [(String, String, String, Bool)] = [
            ("👣", "Первый шаг", "отметить цель", marks > 0),
            ("🔥", "Неделя подряд", "7 дней без пропуска", store.streak >= 7),
            ("🌋", "Железная воля", "30 дней без пропуска", store.streak >= 30),
            ("🎓", "Знаток цеха", "выучить 50 вопросов", learned >= 50),
            ("👑", "Профессор упаковки", "выучить 160 вопросов", learned >= 160),
            ("🐷", "Копилка", "отложить 10 000 ₽", saved >= 10000),
            ("💎", "Капитал", "отложить 100 000 ₽", saved >= 100000),
            ("🏆", "Мечта сбылась", "выполнить цель", store.goals.contains(where: \.done))]
        Page(title: "Награды") {
            VStack(spacing: 6) {
                Text("Уровень \(store.level)").font(.system(size: 34, weight: .heavy, design: .rounded))
                ProgressView(value: Double(store.xp % 100), total: 100).tint(.neonPink)
                Text("Очков \(store.xp), серия \(store.streak) дн.").font(.footnote)
            }
            .card()
            ForEach(badges, id: \.1) { icon, name, how, got in
                HStack(spacing: 12) {
                    Text(icon).font(.largeTitle).grayscale(got ? 0 : 1)
                    VStack(alignment: .leading) {
                        Text(name).font(.headline)
                        Text(how).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if got { Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.neonCyan) }
                }
                .opacity(got ? 1 : 0.55)
                .card(18)
            }
        }
    }
}
