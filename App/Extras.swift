import SwiftUI

struct Item: Codable, Identifiable { var id = UUID(); var text: String; var done = false }

struct Payment: Codable, Identifiable {
    var id = UUID()
    var name: String
    var amount: Double
    var day: Int
    var paid = ""   // "ГГГГ-ММ" of the last paid month
    /// Nearest unpaid date; an unpaid date of this month stays visible as overdue.
    var due: Date {
        let cal = Schedule.calendar
        let now = Date()
        let shift = paid == Payment.month(now) ? 1 : 0
        let month = cal.date(byAdding: .month, value: shift, to: now)!
        var c = cal.dateComponents([.year, .month], from: month)
        c.day = min(day, cal.range(of: .day, in: .month, for: month)!.count)
        c.hour = 12
        return cal.date(from: c)!
    }
    var daysLeft: Int { Schedule.calendar.dateComponents([.day], from: Schedule.calendar.startOfDay(for: Date()), to: Schedule.calendar.startOfDay(for: due)).day ?? 0 }
    static func month(_ d: Date) -> String { String(Schedule.key(d).prefix(7)) }
}

struct Debt: Codable, Identifiable { var id = UUID(); var who: String; var amount: Double; var mine: Bool }

/// Break times are typed in by the user: they differ by queue (1...3) and by shift.
struct Breaks: Codable {
    var times: [String: String] = [:]   // "утро-1" -> "9:30, 12:00"
    var minutes = 40
    var work: Int?      // minutes of work between breaks, nil = 80
    var loop: Bool?     // repeat until the shift ends, nil = yes
    var warn: Int?      // minutes before the break ends, nil = 10
    var warnMinutes: Int { min(warn ?? 10, max(minutes - 1, 1)) }
    var workMinutes: Int { work ?? 80 }
    var repeats: Bool { loop ?? true }
    static func key(_ shift: Shift, _ queue: Int) -> String { "\(shift.name)-\(queue)" }

    /// Start and end of the shift that begins on this day, and its breaks.
    func plan(_ date: Date, marks: [String: Mark]) -> (start: Date, end: Date, breaks: [Date])? {
        let cal = Schedule.calendar
        let shift = Schedule.shift(date)
        guard shift != .off, marks[Schedule.key(date)] == nil, let queue = Schedule.queue(date) else { return nil }
        let day = cal.startOfDay(for: date)
        func at(_ h: Int, _ m: Int) -> Date { cal.date(byAdding: .minute, value: h * 60 + m, to: day)! }
        let start = shift == .morning ? at(7, 0) : at(16, 0)
        let end = shift == .morning ? at(16, 0) : at(25, 0)
        let list: [Date] = (times[Breaks.key(shift, queue)] ?? "").split { ",; ".contains($0) }.compactMap { part in
            let p = part.split { $0 == ":" || $0 == "." }.compactMap { Int($0) }
            guard let h = p.first, h < 24, p.count < 2 || p[1] < 60 else { return nil }
            // on the evening shift "5" means 17:00 and "0:20" is after midnight
            let hour = shift != .night ? h : h < 2 ? h + 24 : h < 12 ? h + 12 : h
            return at(hour, p.count > 1 ? p[1] : 0)
        }
        guard repeats else { return (start, end, list.sorted()) }
        // one time (or none) is the first break, the rest follow every "break + work" minutes
        if list.count > 1 { return (start, end, list.sorted()) }
        var next = list.first ?? start.addingTimeInterval(Double(20 + (queue - 1) * minutes) * 60)
        var all: [Date] = []
        while next < end && next >= start {
            all.append(next)
            next = next.addingTimeInterval(Double(minutes + workMinutes) * 60)
        }
        return (start, end, all)
    }

    /// The shift that is on now (including a night shift that started yesterday), or the next one.
    func current(_ now: Date, marks: [String: Mark]) -> (start: Date, end: Date, breaks: [Date])? {
        let cal = Schedule.calendar
        for i in -1..<8 {
            if let p = plan(cal.date(byAdding: .day, value: i, to: now)!, marks: marks), p.end > now { return p }
        }
        return nil
    }
}

private func left(_ from: Date, _ to: Date) -> String {
    let s = max(Int(to.timeIntervalSince(from)), 0)
    if s >= 86400 { return "\(s / 86400) дн. \(s % 86400 / 3600) ч" }
    return String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
}

struct TimerView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Page(title: "Таймер смены") {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                VStack(spacing: 10) {
                    if let p = store.breaks.current(ctx.date, marks: store.marks) {
                        let inside = p.start <= ctx.date
                        big(inside ? "До конца смены" : "До начала смены", left(ctx.date, inside ? p.end : p.start))
                        if inside {
                            ProgressView(value: min(ctx.date.timeIntervalSince(p.start) / p.end.timeIntervalSince(p.start), 1)).tint(.neonPink)
                        }
                        let length = Double(store.breaks.minutes * 60)
                        if let b = p.breaks.first(where: { $0.addingTimeInterval(length) > ctx.date }) {
                            if b <= ctx.date { big("Перекур! Осталось", left(ctx.date, b.addingTimeInterval(length))) }
                            else { big("До перекура", left(ctx.date, b)) }
                        } else if p.breaks.isEmpty {
                            Text("Впиши ниже первый перекур своей очереди.").font(.footnote)
                        }
                    } else {
                        Text("Ближайших смен нет.")
                    }
                }
                .frame(maxWidth: .infinity)
                .card()
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Первый перекур очереди").font(.headline)
                Toggle("Повторять до конца смены", isOn: Binding(get: { store.breaks.repeats }, set: { store.breaks.loop = $0 }))
                ForEach([Shift.morning, Shift.night], id: \.name) { shift in
                    ForEach(1...3, id: \.self) { q in
                        HStack {
                            Text("\(shift.name.capitalized), очередь \(q)").font(.caption).frame(width: 120, alignment: .leading)
                            TextField(Self.first(shift, q, store.breaks.minutes), text: Binding(
                                get: { store.breaks.times[Breaks.key(shift, q)] ?? "" },
                                set: { store.breaks.times[Breaks.key(shift, q)] = $0 }))
                                .keyboardType(.numbersAndPunctuation)
                        }
                    }
                }
                Stepper("Перекур: \(store.breaks.minutes) мин", value: $store.breaks.minutes, in: 5...60, step: 5)
                Stepper("Работа между перекурами: \(store.breaks.workMinutes) мин", value: Binding(get: { store.breaks.workMinutes }, set: { store.breaks.work = $0 }), in: 20...240, step: 10)
                Stepper("Звать на смену за \(store.breaks.warnMinutes) мин до конца", value: Binding(get: { store.breaks.warnMinutes }, set: { store.breaks.warn = $0 }), in: 1...20)
                if let p = store.breaks.current(.now, marks: store.marks), !p.breaks.isEmpty {
                    Text("Перекуры этой смены: " + p.breaks.map { $0.formatted(date: .omitted, time: .shortened) }.joined(separator: ", ")).font(.subheadline)
                }
                Text("Пустое поле: первый перекур через 20 минут после начала, у 2 и 3 очереди позже на длину перекура. Два времени и больше через запятую берутся как есть. Напомню за 5 минут до перекура, перед его концом и когда он закончится.").font(.caption).foregroundStyle(.secondary)
            }
            .card()
        }
    }
    private static func first(_ shift: Shift, _ queue: Int, _ length: Int) -> String {
        let m = (shift == .morning ? 7 : 16) * 60 + 20 + (queue - 1) * length
        return String(format: "%d:%02d", m / 60, m % 60)
    }
    private func big(_ title: String, _ value: String) -> some View {
        VStack {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(value).font(.system(size: 36, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(Color.neonCyan)
        }
    }
}

private func number(_ s: String) -> Double? {
    Double(s.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: " ", with: ""))
}

struct PaymentsView: View {
    @EnvironmentObject var store: Store
    @State private var name = ""
    @State private var amount = ""
    @State private var day = 1
    @State private var who = ""
    @State private var sum = ""
    @State private var mine = false
    var body: some View {
        Page(title: "Платежи и долги") {
            VStack(spacing: 8) {
                TextField("Платёж: кредит, квартплата…", text: $name)
                TextField("Сумма, ₽", text: $amount).keyboardType(.decimalPad)
                Stepper("Каждый месяц \(day) числа", value: $day, in: 1...31)
                Button("Добавить платёж") {
                    store.payments.append(Payment(name: name, amount: number(amount) ?? 0, day: day))
                    name = ""; amount = ""
                }
                .buttonStyle(.glassProminent).disabled(name.isEmpty || (number(amount) ?? 0) <= 0)
            }
            .card()
            ForEach(store.payments.sorted { $0.due < $1.due }) { p in
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(p.name): \(rub(p.amount))")
                        Text(p.daysLeft < 0 ? "просрочен на \(-p.daysLeft) дн." : p.daysLeft == 0 ? "сегодня" : "через \(p.daysLeft) дн.")
                            .font(.caption).foregroundStyle(p.daysLeft <= 0 ? Color.neonPink : .secondary)
                    }
                    Spacer()
                    Button("Оплатил") { store.pay(p.id) }.buttonStyle(.glass).font(.footnote)
                    Button { store.payments.removeAll { $0.id == p.id } } label: { Image(systemName: "trash") }
                }
                .card(18)
            }
            VStack(spacing: 8) {
                TextField("Долг: имя", text: $who)
                TextField("Сумма, ₽", text: $sum).keyboardType(.decimalPad)
                Picker("", selection: $mine) { Text("Мне должны").tag(false); Text("Я должен").tag(true) }.pickerStyle(.segmented)
                Button("Записать долг") {
                    store.debts.append(Debt(who: who, amount: number(sum) ?? 0, mine: mine))
                    who = ""; sum = ""
                }
                .buttonStyle(.glassProminent).disabled(who.isEmpty || (number(sum) ?? 0) <= 0)
            }
            .card()
            ForEach(store.debts) { d in
                HStack {
                    Text(d.mine ? "Я должен: \(d.who)" : "Мне должен: \(d.who)")
                    Spacer()
                    Text(rub(d.amount)).bold()
                    Button { store.debts.removeAll { $0.id == d.id } } label: { Image(systemName: "checkmark") }.buttonStyle(.glass)
                }
                .card(18)
            }
        }
    }
}

struct ShoppingView: View {
    @EnvironmentObject var store: Store
    @State private var draft = ""
    var body: some View {
        Page(title: "Список покупок") {
            HStack {
                TextField("Что купить (можно через запятую)", text: $draft).onSubmit(add)
                Button(action: add) { Image(systemName: "plus") }.buttonStyle(.glassProminent)
            }
            .card(18)
            ForEach(store.shopping.sorted { !$0.done && $1.done }) { item in
                Button {
                    if let i = store.shopping.firstIndex(where: { $0.id == item.id }) { withAnimation { store.shopping[i].done.toggle() } }
                } label: {
                    HStack {
                        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                        Text(item.text).strikethrough(item.done)
                        Spacer()
                    }
                    .foregroundStyle(.white).opacity(item.done ? 0.5 : 1).card(16)
                }
            }
            if store.shopping.contains(where: \.done) {
                Button("Убрать купленное") { store.shopping.removeAll(where: \.done) }.buttonStyle(.glass)
            }
        }
    }
    private func add() {
        store.buy(draft)
        draft = ""
    }
}

extension Store {
    func buy(_ text: String) {
        shopping += text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map { Item(text: $0) }
    }
    /// Marks this month as paid and puts the amount into expenses.
    func pay(_ id: UUID) {
        guard let i = payments.firstIndex(where: { $0.id == id }) else { return }
        let p = payments[i]
        payments[i].paid = Payment.month(p.due)
        entries.append(Entry(income: false, amount: p.amount, category: "Другое", note: p.name, date: Date()))
    }
}
