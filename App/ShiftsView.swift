import SwiftUI

struct ShiftsView: View {
    @EnvironmentObject var store: Store
    @State private var month = Date()
    @State private var selected = Date()
    @State private var forward = true
    private let cal = Schedule.calendar

    var body: some View {
        ZStack {
            NeonBackground()
            ScrollView {
                VStack(spacing: 12) {
                    Heroine(lines: phrases)
                    todayCard
                    header
                    grid
                        .id(Schedule.key(firstDay))
                        .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                                removal: .opacity))
                        .card()
                        .gesture(DragGesture(minimumDistance: 40).onEnded { v in
                            if abs(v.translation.width) > abs(v.translation.height) { move(v.translation.width < 0 ? 1 : -1) }
                        })
                    dayCard
                    summary
                }
                .padding(14)
            }
        }
    }

    private var phrases: [String] {
        let s = Schedule.shift(Date())
        let first: String
        if let m = store.marks[Schedule.key(Date())] { first = "Сегодня \(m.name). Отдыхай!" }
        else {
            switch s {
            case .morning: first = "Сегодня утро, 7:00–16:00. Удачной смены!"
            case .night: first = "Сегодня ночь, 16:00–01:00. Я с тобой!"
            case .off: first = "Выходной! Можно и повайбкодить."
            }
        }
        return [first, "Не забудь поесть и попить воды.", "Нажми на любой день, расскажу о нём.", "Ты отлично держишься!"]
    }

    private var todayCard: some View {
        let now = Date()
        let s = Schedule.shift(now)
        let free = s == .off || store.marks[Schedule.key(now)] != nil
        var next = ""
        for i in 1...90 {
            let d = cal.date(byAdding: .day, value: i, to: now)!
            let other = Schedule.shift(d)
            let otherFree = other == .off || store.marks[Schedule.key(d)] != nil
            if otherFree != free {
                next = free ? "Следующая смена: \(long(d)), \(other.name)" : "Ближайший выходной: \(long(d))"
                break
            }
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text("Сегодня, \(long(now)): \(describe(now))").font(.headline)
            Text(next).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var header: some View {
        HStack {
            Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 28, height: 28) }.buttonStyle(.glass)
            Spacer()
            Text(monthTitle).font(.title2.bold()).contentTransition(.numericText())
                .onTapGesture { withAnimation(.spring) { month = Date(); selected = Date() } }
            Spacer()
            Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 28, height: 28) }.buttonStyle(.glass)
        }
    }

    private var firstDay: Date { cal.date(from: cal.dateComponents([.year, .month], from: month))!.addingTimeInterval(43200) }
    private var monthDays: [Date] {
        (0..<cal.range(of: .day, in: .month, for: firstDay)!.count).map { cal.date(byAdding: .day, value: $0, to: firstDay)! }
    }
    private var monthTitle: String {
        let f = DateFormatter(); f.locale = cal.locale; f.dateFormat = "LLLL yyyy"
        return f.string(from: firstDay).capitalized
    }

    private var grid: some View {
        let lead = (cal.component(.weekday, from: firstDay) + 5) % 7
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"], id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary) }
            ForEach(0..<lead, id: \.self) { i in Color.clear.frame(height: 1).id("e\(i)") }
            ForEach(monthDays, id: \.self) { d in cell(d) }
        }
    }

    private func color(_ s: Shift) -> Color { s == .morning ? .yellow : s == .night ? .neonCyan : .neonPink }

    private func cell(_ d: Date) -> some View {
        let s = Schedule.shift(d)
        let mark = store.marks[Schedule.key(d)]
        let isSelected = cal.isDate(d, inSameDayAs: selected)
        let isToday = cal.isDateInToday(d)
        let c = mark == nil ? color(s) : mark == .extra ? Color.neonPink : Color.green
        return VStack(spacing: 0) {
            Text("\(cal.component(.day, from: d))").font(.body.bold())
            Text(mark?.letter ?? s.letter).font(.caption2)
        }
        .frame(maxWidth: .infinity).frame(height: 46)
        .background(c.opacity(isSelected ? 0.6 : 0.26), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isToday ? Color.white : c.opacity(0.9), lineWidth: isToday ? 2.5 : 1))
        .overlay(alignment: .topTrailing) {
            if Schedule.holiday(d) != nil { Circle().fill(.white).frame(width: 5, height: 5).padding(4) }
        }
        .overlay(alignment: .topLeading) {
            if mark == nil, let q = Schedule.queue(d) { Text("\(q)").font(.system(size: 9, weight: .bold)).padding(3) }
        }
        .shadow(color: isSelected ? c : .clear, radius: 8)
        .scaleEffect(isSelected ? 1.08 : 1)
        .onTapGesture { withAnimation(.bouncy) { selected = d } }
    }

    private var dayCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(long(selected)): \(describe(selected))").font(.headline)
            if let h = Schedule.holiday(selected) { Text("🎉 \(h)").font(.subheadline) }
            HStack {
                Button("Отпуск") { setMark(.vacation) }.buttonStyle(.glass)
                Button("Больничный") { setMark(.sick) }.buttonStyle(.glass)
                Button("Снять") { setMark(nil) }.buttonStyle(.glass)
            }
            .font(.footnote)
            Button("Внеплановый выходной") { setMark(.extra) }.buttonStyle(.glass).font(.footnote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var summary: some View {
        var m = 0, n = 0, o = 0, v = 0, b = 0
        for d in monthDays {
            if let mark = store.marks[Schedule.key(d)] { if mark == .vacation { v += 1 } else if mark == .sick { b += 1 } else { o += 1 }; continue }
            switch Schedule.shift(d) { case .morning: m += 1; case .night: n += 1; case .off: o += 1 }
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text("За месяц: утро \(m) · ночь \(n) · выходных \(o)").font(.subheadline.weight(.semibold))
            if v + b > 0 { Text("Отпуск \(v) · больничный \(b)").font(.subheadline) }
            Text("Цифра в углу дня: твоя очередь на перекур.").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func describe(_ d: Date) -> String {
        if let m = store.marks[Schedule.key(d)] { return m.name }
        let s = Schedule.shift(d)
        var t = s.name
        if !s.time.isEmpty { t += " \(s.time)" }
        if let q = Schedule.queue(d) { t += ", перекур №\(q)" }
        return t
    }
    private func long(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = cal.locale; f.dateFormat = "d MMMM"
        return f.string(from: d)
    }
    private func setMark(_ m: Mark?) { withAnimation { store.marks[Schedule.key(selected)] = m } }
    private func move(_ by: Int) {
        forward = by > 0
        withAnimation(.spring(response: 0.4)) { month = cal.date(byAdding: .month, value: by, to: firstDay)! }
    }
}
