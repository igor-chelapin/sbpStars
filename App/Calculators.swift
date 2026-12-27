import SwiftUI

struct VPNIncomeView: View {
    @AppStorage("vpn.people") private var people = 0
    @AppStorage("vpn.price") private var price = 0.0
    var body: some View {
        Page(title: "Доход от VPN") {
            VStack(spacing: 8) {
                HStack { Text("Подписчиков"); Spacer()
                    TextField("0", value: $people, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 100) }
                HStack { Text("Цена подписки в месяц, ₽"); Spacer()
                    TextField("0", value: $price, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 100) }
                Stepper("Добавить или убрать человека", value: $people, in: 0...100000)
            }
            .card()
            VStack(spacing: 6) {
                Text("В месяц").font(.subheadline).foregroundStyle(.secondary)
                Text(rub(Double(people) * price)).font(.system(size: 36, weight: .heavy, design: .rounded)).foregroundStyle(Color.neonCyan)
                Text("За год: \(rub(Double(people) * price * 12))").font(.headline)
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }
}

struct LeaveView: View {
    @EnvironmentObject var store: Store
    @State private var sick = false
    @State private var days = 14
    @AppStorage("leave.month") private var monthly = 0.0
    @AppStorage("leave.percent") private var percent = 60

    /// Average monthly pay before tax: what was typed, or this month's calculation by the schedule.
    private var average: Double { monthly > 0 ? monthly : store.pay.month(Date(), marks: store.marks).gross.rounded() }
    private var perDay: Double { sick ? average * 24 / 730 * Double(percent) / 100 : average / 29.3 }

    var body: some View {
        Page(title: "Отпускные и больничный") {
            Picker("Что считать", selection: $sick) { Text("Отпуск").tag(false); Text("Больничный").tag(true) }.pickerStyle(.segmented)
            VStack(spacing: 8) {
                HStack { Text("Средняя зарплата до налога, ₽").font(.subheadline); Spacer()
                    TextField("\(Int(average))", value: Binding<Double?>(get: { monthly > 0 ? monthly : nil }, set: { monthly = $0 ?? 0 }), format: .number)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 110) }
                Stepper("Дней (календарных): \(days)", value: $days, in: 1...140)
                if sick {
                    Picker("Стаж", selection: $percent) { Text("до 5 лет").tag(60); Text("5–8 лет").tag(80); Text("от 8 лет").tag(100) }.pickerStyle(.segmented)
                }
            }
            .card()
            VStack(spacing: 6) {
                Text("Примерно на руки").font(.subheadline).foregroundStyle(.secondary)
                Text(rub((perDay * Double(days) * (1 - store.pay.tax / 100)).rounded())).font(.system(size: 36, weight: .heavy, design: .rounded)).foregroundStyle(Color.neonCyan)
                Text("До налога \(rub((perDay * Double(days)).rounded())), за день \(rub(perDay.rounded()))").font(.footnote)
            }
            .frame(maxWidth: .infinity)
            .card()
            Text("Упрощённый расчёт: отпуск считается от средней за 12 месяцев, больничный от средней за 2 года. Неполные месяцы, минимум и максимум выплат не учтены. Точную сумму даст бухгалтерия.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @AppStorage("notify.off") private var off = false
    var body: some View {
        Page(title: "Настройки") {
            Toggle("Уведомления и будильник", isOn: Binding(get: { !off }, set: { off = !$0; store.replan() }))
                .card()
            Text(off ? "Всё выключено: ни напоминаний, ни перекуров, ни будильника." : "Выключи, чтобы приложение совсем не беспокоило.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
