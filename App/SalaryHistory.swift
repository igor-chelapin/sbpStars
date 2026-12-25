import SwiftUI
import Charts

/// What actually arrived for a month's work.
struct Received: Codable {
    var advance = 0.0
    var salary = 0.0
    var total: Double { advance + salary }
}

struct SalaryHistory: View {
    @EnvironmentObject var store: Store
    let month: Date

    private var key: String { String(Schedule.key(month).prefix(7)) }

    var body: some View {
        let calc = store.pay.month(month, marks: store.marks).net.rounded()
        let got = store.received[key] ?? Received()
        VStack(spacing: 8) {
            Text("Что пришло за этот месяц").font(.headline)
            field("Аванс, ₽", \.advance)
            field("Зарплата, ₽", \.salary)
            if got.total > 0 {
                Text("Всего \(rub(got.total))").font(.subheadline.bold())
                if got.advance > 0 && got.salary > 0 {
                    let diff = got.total - calc
                    Text(abs(diff) < 1 ? "Совпало с расчётом" : diff > 0 ? "На \(rub(diff)) больше расчёта" : "На \(rub(-diff)) меньше расчёта")
                        .font(.footnote).foregroundStyle(diff >= 0 ? Color.neonCyan : Color.neonPink)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .card()
        chart
    }

    private struct Bar: Identifiable { let id = UUID(); let month: String; let kind: String; let sum: Double }

    private var bars: [Bar] {
        let cal = Schedule.calendar
        let f = DateFormatter(); f.locale = cal.locale; f.dateFormat = "LLL"
        return (-5...0).flatMap { i -> [Bar] in
            let d = cal.date(byAdding: .month, value: i, to: month)!
            // the schedule starts in October 2026
            guard Schedule.key(d) >= "2026-10" else { return [] }
            let name = f.string(from: d)
            return [Bar(month: name, kind: "расчёт", sum: store.pay.month(d, marks: store.marks).net),
                    Bar(month: name, kind: "пришло", sum: store.received[String(Schedule.key(d).prefix(7))]?.total ?? 0)]
        }
    }

    private var chart: some View {
        VStack(alignment: .leading) {
            Text("По месяцам").font(.headline)
            Chart(bars) { b in
                BarMark(x: .value("Месяц", b.month), y: .value("₽", b.sum))
                    .foregroundStyle(by: .value("Что", b.kind))
                    .position(by: .value("Что", b.kind))
            }
            .chartForegroundStyleScale(["расчёт": Color.neonViolet, "пришло": Color.neonCyan])
            .frame(height: 200)
        }
        .card()
    }

    private func field(_ name: String, _ path: WritableKeyPath<Received, Double>) -> some View {
        let value = Binding<Double?>(
            get: { let v = store.received[key]?[keyPath: path] ?? 0; return v == 0 ? nil : v },
            set: { var r = store.received[key] ?? Received(); r[keyPath: path] = $0 ?? 0; store.received[key] = r })
        return HStack {
            Text(name).font(.subheadline)
            Spacer()
            TextField("0", value: value, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 120)
        }
        .id(key + name)
    }
}
