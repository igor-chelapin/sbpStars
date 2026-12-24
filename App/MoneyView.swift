import SwiftUI

private let incomeCategories = ["Зарплата", "Аванс", "Премия", "Подработка", "Другое"]
private let expenseCategories = ["Еда", "Транспорт", "Жильё", "Связь", "Покупки", "Здоровье", "Отдых", "Другое"]

private func rub(_ v: Double) -> String {
    v.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "ru_RU"))) + " ₽"
}

struct MoneyView: View {
    @EnvironmentObject var store: Store
    @State private var month = Date()
    @State private var adding: AddKind?
    private let cal = Schedule.calendar

    struct AddKind: Identifiable { let income: Bool; var id: Bool { income } }

    private var items: [Entry] {
        store.entries.filter { cal.isDate($0.date, equalTo: month, toGranularity: .month) }.sorted { $0.date > $1.date }
    }
    private var income: Double { items.filter(\.income).reduce(0) { $0 + $1.amount } }
    private var expense: Double { items.filter { !$0.income }.reduce(0) { $0 + $1.amount } }
    private var monthTitle: String {
        let f = DateFormatter(); f.locale = cal.locale; f.dateFormat = "LLLL yyyy"
        return f.string(from: month).capitalized
    }

    var body: some View {
        ZStack {
            NeonBackground()
            ScrollView {
                VStack(spacing: 12) {
                    Heroine(lines: phrases, height: 130)
                    HStack {
                        Button { move(-1) } label: { Image(systemName: "chevron.left") }.buttonStyle(.glass)
                        Spacer()
                        Text(monthTitle).font(.title3.bold())
                        Spacer()
                        Button { move(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(.glass)
                    }
                    VStack(spacing: 6) {
                        Text("Остаток за месяц").font(.subheadline).foregroundStyle(.secondary)
                        Text(rub(income - expense))
                            .font(.system(size: 38, weight: .heavy, design: .rounded))
                            .foregroundStyle(income >= expense ? Color.neonCyan : Color.neonPink)
                            .contentTransition(.numericText())
                        HStack {
                            Text("Доходы \(rub(income))").foregroundStyle(Color.neonCyan)
                            Spacer()
                            Text("Расходы \(rub(expense))").foregroundStyle(Color.neonPink)
                        }
                        .font(.footnote.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .card()

                    HStack(spacing: 10) {
                        Button { adding = AddKind(income: true) } label: { Label("Доход", systemImage: "plus").frame(maxWidth: .infinity) }
                            .buttonStyle(.glassProminent).tint(.teal)
                        Button { adding = AddKind(income: false) } label: { Label("Расход", systemImage: "minus").frame(maxWidth: .infinity) }
                            .buttonStyle(.glassProminent).tint(.pink)
                    }
                    .font(.headline)

                    if expense > 0 { bars }

                    if items.isEmpty {
                        Text("Записей за этот месяц пока нет.").foregroundStyle(.secondary).padding(.top, 8)
                    }
                    ForEach(items) { e in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(e.category).font(.headline)
                                Text(e.date.formatted(.dateTime.day().month().locale(cal.locale!)) + (e.note.isEmpty ? "" : " · " + e.note))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text((e.income ? "+" : "−") + rub(e.amount))
                                .font(.headline).foregroundStyle(e.income ? Color.neonCyan : Color.neonPink)
                        }
                        .card(18)
                        .contextMenu {
                            Button("Удалить", role: .destructive) { withAnimation { store.entries.removeAll { $0.id == e.id } } }
                        }
                        .transition(.scale.combined(with: .opacity))
                    }
                    if !items.isEmpty { Text("Чтобы удалить запись, подержи на ней палец.").font(.caption).foregroundStyle(.secondary) }
                }
                .padding(14)
            }
        }
        .sheet(item: $adding) { kind in AddEntry(income: kind.income) }
    }

    private var phrases: [String] {
        if items.isEmpty { return ["Запиши первый доход или расход!", "Я всё посчитаю сама."] }
        if expense > income { return ["Расходы обогнали доходы. Притормозим?", "Посмотри, на что ушло больше всего."] }
        return ["Ты в плюсе, так держать!", "Может, отложить часть на мечту?"]
    }

    private var bars: some View {
        let sums = Dictionary(grouping: items.filter { !$0.income }, by: \.category)
            .mapValues { $0.reduce(0) { $0 + $1.amount } }
            .sorted { $0.value > $1.value }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Куда ушли деньги").font(.headline)
            ForEach(sums, id: \.key) { name, value in
                VStack(alignment: .leading, spacing: 3) {
                    HStack { Text(name); Spacer(); Text(rub(value)) }.font(.footnote)
                    GeometryReader { g in
                        Capsule().fill(LinearGradient(colors: [.neonViolet, .neonPink], startPoint: .leading, endPoint: .trailing))
                            .frame(width: g.size.width * value / max(expense, 1))
                            .shadow(color: .neonPink, radius: 5)
                    }
                    .frame(height: 7)
                }
            }
        }
        .card()
    }

    private func move(_ by: Int) { withAnimation(.spring) { month = cal.date(byAdding: .month, value: by, to: month)! } }
}

private struct AddEntry: View {
    let income: Bool
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var category = ""
    @State private var note = ""
    @State private var date = Date()
    @FocusState private var focused: Bool

    private var value: Double? {
        let v = Double(amount.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: " ", with: ""))
        return (v ?? 0) > 0 ? v : nil
    }

    var body: some View {
        let categories = income ? incomeCategories : expenseCategories
        NavigationStack {
            Form {
                TextField("Сумма, ₽", text: $amount).keyboardType(.decimalPad).font(.title).focused($focused)
                Picker("Категория", selection: $category) { ForEach(categories, id: \.self) { Text($0) } }
                DatePicker("Дата", selection: $date, displayedComponents: .date).environment(\.locale, Locale(identifier: "ru_RU"))
                TextField("Заметка", text: $note)
            }
            .navigationTitle(income ? "Доход" : "Расход")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        guard let v = value else { return }
                        withAnimation(.spring) {
                            store.entries.append(Entry(income: income, amount: v, category: category, note: note, date: date))
                        }
                        dismiss()
                    }
                    .disabled(value == nil)
                }
            }
            .onAppear { category = categories[0]; focused = true }
        }
        .presentationDetents([.medium, .large])
    }
}
