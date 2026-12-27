import SwiftUI
import UniformTypeIdentifiers

/// Common look of the screens opened from "Ещё".
struct Page<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        ZStack {
            NeonBackground()
            ScrollView { VStack(spacing: 12) { content }.padding(14) }
                .scrollDismissesKeyboard(.immediately)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private func day(_ d: Date, time: Bool = false) -> String {
    let f = DateFormatter(); f.locale = Schedule.calendar.locale; f.dateFormat = time ? "d MMMM, HH:mm" : "d MMMM yyyy"
    return f.string(from: d)
}

struct MoreView: View {
    var body: some View {
        NavigationStack {
            ZStack {
                NeonBackground()
                ScrollView {
                    VStack(spacing: 10) {
                        link("Аниме", "play.rectangle") { AnimeView().navigationBarTitleDisplayMode(.inline) }
                        link("Забота о Юки", "heart.circle") { PetView() }
                        link("Игры с Юки", "gamecontroller") { GamesView() }
                        link("Колесо «что делать»", "circle.hexagongrid") { WheelView() }
                        link("Выходной", "sun.horizon") { WeekendView() }
                        link("Таймер смены", "timer") { TimerView() }
                        link("Платежи и долги", "creditcard") { PaymentsView() }
                        link("Покупки", "cart") { ShoppingView() }
                        link("Напоминания", "bell.badge") { RemindersView() }
                        link("Заметки", "note.text") { NotesView() }
                        link("Цели на год", "flag.checkered") { GoalsView() }
                        link("Накопления", "banknote") { SavingsView() }
                        link("Будильник", "alarm") { AlarmView() }
                        link("Зарплата", "rublesign.circle") { PayView() }
                        link("Отпускные и больничный", "beach.umbrella") { LeaveView() }
                        link("Доход от VPN", "network") { VPNIncomeView() }
                        link("Награды", "trophy") { RewardsView() }
                        link("Тренажёр", "brain.head.profile") { TrainerView() }
                        link("Ответы", "text.magnifyingglass") { AnswersView() }
                        link("Перевод", "waveform.badge.mic") { ContentView() }
                        link("Копия данных", "externaldrive") { BackupView() }
                        link("Настройки", "gearshape") { SettingsView() }
                    }
                    .padding(14)
                }
            }
            .navigationTitle("Ещё")
        }
    }

    private func link<V: View>(_ title: String, _ icon: String, @ViewBuilder to: @escaping () -> V) -> some View {
        NavigationLink { to() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 30).foregroundStyle(Color.neonCyan)
                Text(title).font(.headline).foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .card(20)
        }
    }
}

struct NotesView: View {
    @EnvironmentObject var store: Store
    @State private var draft = ""
    var body: some View {
        Page(title: "Заметки") {
            VStack {
                TextField("Новая заметка", text: $draft, axis: .vertical).lineLimit(1...6)
                Button("Сохранить") {
                    store.notes.insert(Note(text: draft.trimmingCharacters(in: .whitespacesAndNewlines)), at: 0)
                    draft = ""
                }
                .buttonStyle(.glassProminent)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .card()
            ForEach(store.notes) { n in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(n.text).textSelection(.enabled)
                        Text(day(n.date, time: true)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { withAnimation { store.notes.removeAll { $0.id == n.id } } } label: { Image(systemName: "trash") }
                }
                .card(18)
            }
        }
    }
}

struct RemindersView: View {
    @EnvironmentObject var store: Store
    @State private var text = ""
    @State private var date = Date().addingTimeInterval(3600)
    @State private var daily = false
    var body: some View {
        Page(title: "Напоминания") {
            VStack(alignment: .leading, spacing: 8) {
                TextField("О чём напомнить", text: $text)
                DatePicker("Когда", selection: $date).environment(\.locale, Locale(identifier: "ru_RU"))
                Toggle("Каждый день в это время", isOn: $daily)
                Button("Поставить") {
                    store.reminders.append(Reminder(text: text, date: date, daily: daily))
                    text = ""
                }
                .buttonStyle(.glassProminent)
                .disabled(text.isEmpty || (!daily && date <= Date()))
            }
            .card()
            Toggle("О смене накануне в 20:00", isOn: $store.shiftAlerts).card(18)
            ForEach(store.reminders.sorted { $0.date < $1.date }) { r in
                HStack {
                    VStack(alignment: .leading) {
                        Text(r.text)
                        Text(r.daily ? "каждый день в " + r.date.formatted(date: .omitted, time: .shortened) : day(r.date, time: true))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .opacity(!r.daily && r.date < Date() ? 0.45 : 1)
                    Spacer()
                    Button { store.reminders.removeAll { $0.id == r.id } } label: { Image(systemName: "trash") }
                }
                .card(18)
            }
        }
    }
}

struct GoalsView: View {
    @EnvironmentObject var store: Store
    @State private var year = Schedule.calendar.component(.year, from: Date())
    @State private var draft = ""
    var body: some View {
        let list = store.goals.filter { $0.year == year }
        let done = list.filter(\.done).count
        Page(title: "Цели на год") {
            HStack {
                Button { year -= 1 } label: { Image(systemName: "chevron.left") }.buttonStyle(.glass)
                Spacer()
                Text(String(year)).font(.title2.bold())
                Spacer()
                Button { year += 1 } label: { Image(systemName: "chevron.right") }.buttonStyle(.glass)
            }
            if !list.isEmpty {
                VStack(alignment: .leading) {
                    Text("Выполнено \(done) из \(list.count)")
                    ProgressView(value: Double(done), total: Double(list.count)).tint(.neonPink)
                }
                .card()
            }
            HStack {
                TextField("Новая цель", text: $draft)
                Button { store.goals.append(Goal(title: draft, year: year)); draft = "" } label: { Image(systemName: "plus") }
                    .buttonStyle(.glassProminent)
                    .disabled(draft.isEmpty)
            }
            .card(18)
            ForEach(list) { g in
                let today = Schedule.key(Date())
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button { change(g) { $0.done.toggle() }; store.touch() } label: {
                            Image(systemName: g.done ? "checkmark.circle.fill" : "circle").font(.title2)
                        }
                        Text(g.title).strikethrough(g.done)
                        Spacer()
                        Button { store.goals.removeAll { $0.id == g.id } } label: { Image(systemName: "trash") }
                    }
                    HStack {
                        Text("Отмечено дней: \(g.days.count)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(g.days.contains(today) ? "Сегодня ✓" : "Отметить сегодня") {
                            change(g) { if $0.days.contains(today) { $0.days.removeAll { $0 == today } } else { $0.days.append(today) } }
                            store.touch()
                        }
                        .buttonStyle(.glass).font(.footnote)
                    }
                }
                .card(18)
            }
        }
    }
    private func change(_ g: Goal, _ edit: (inout Goal) -> Void) {
        if let i = store.goals.firstIndex(where: { $0.id == g.id }) { withAnimation { edit(&store.goals[i]) } }
    }
}

private func number(_ s: String) -> Double? {
    Double(s.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: " ", with: ""))
}

struct SavingsView: View {
    @EnvironmentObject var store: Store
    @State private var name = ""
    @State private var target = ""
    @State private var amounts: [UUID: String] = [:]
    var body: some View {
        Page(title: "Накопления") {
            VStack(spacing: 8) {
                TextField("На что копим", text: $name)
                TextField("Сколько нужно, ₽", text: $target).keyboardType(.decimalPad)
                Button("Добавить цель") {
                    store.savings.append(Saving(name: name, target: number(target) ?? 0))
                    name = ""; target = ""
                }
                .buttonStyle(.glassProminent)
                .disabled(name.isEmpty || (number(target) ?? 0) <= 0)
            }
            .card()
            ForEach(store.savings) { s in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(s.name).font(.headline)
                        Spacer()
                        Button { store.savings.removeAll { $0.id == s.id } } label: { Image(systemName: "trash") }
                    }
                    ProgressView(value: min(max(s.saved, 0), s.target), total: s.target).tint(.neonCyan)
                    Text("\(rub(s.saved)) из \(rub(s.target))").font(.subheadline)
                    if s.saved >= s.target { Text("Накоплено!").font(.subheadline.bold()) }
                    else if let f = s.forecast { Text("В таком темпе: к \(day(f))").font(.caption).foregroundStyle(.secondary) }
                    HStack {
                        TextField("Сумма", text: Binding(get: { amounts[s.id] ?? "" }, set: { amounts[s.id] = $0 }))
                            .keyboardType(.decimalPad)
                        Button("Отложить") { put(s, 1) }.buttonStyle(.glass)
                        Button("Взять") { put(s, -1) }.buttonStyle(.glass)
                    }
                    .font(.footnote)
                }
                .card(18)
            }
        }
    }
    private func put(_ s: Saving, _ sign: Double) {
        guard let v = number(amounts[s.id] ?? ""), v > 0, let i = store.savings.firstIndex(where: { $0.id == s.id }) else { return }
        store.savings[i].steps.append(.init(date: Date(), amount: v * sign))
        if sign > 0 { store.touch() }
        amounts[s.id] = ""
    }
}

struct PayView: View {
    @EnvironmentObject var store: Store
    @State private var month = Date()
    var body: some View {
        let m = store.pay.month(month, marks: store.marks)
        Page(title: "Зарплата") {
            HStack {
                Button { move(-1) } label: { Image(systemName: "chevron.left") }.buttonStyle(.glass)
                Spacer()
                Text(title).font(.title3.bold())
                Spacer()
                Button { move(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(.glass)
            }
            VStack(spacing: 6) {
                Text("Примерно на руки").font(.subheadline).foregroundStyle(.secondary)
                Text(rub(m.net.rounded())).font(.system(size: 36, weight: .heavy, design: .rounded)).foregroundStyle(Color.neonCyan)
                Text("Смен \(m.shifts), часов \(Int(m.hours))").font(.footnote)
                Text("По ставке \(rub(m.base.rounded())), ночные \(rub(m.night.rounded())), праздники \(rub(m.holiday.rounded()))").font(.footnote)
                Text("До налога \(rub(m.gross.rounded()))").font(.footnote)
                if m.away > 0 { Text("Отпуск и больничный (\(m.away) смен) здесь не считаются.").font(.caption).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .card()
            SalaryHistory(month: month)
            VStack(spacing: 8) {
                field("Ставка за час, ₽", $store.pay.rate)
                field("Оплачиваемых часов в смене", $store.pay.hours)
                field("Ночных часов в ночную смену", $store.pay.nightHours)
                field("Доплата за ночь, %", $store.pay.nightExtra)
                field("Премии за месяц, ₽", $store.pay.premium)
                field("Налог, %", $store.pay.tax)
                Toggle("Праздники вдвойне", isOn: $store.pay.doubleHolidays)
            }
            .card()
            Text("Это расчёт по графику, а не расчётный листок. Сверь с ним и поправь цифры.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func field(_ name: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(name).font(.subheadline)
            Spacer()
            TextField("0", value: value, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
        }
    }
    private var title: String {
        let f = DateFormatter(); f.locale = Schedule.calendar.locale; f.dateFormat = "LLLL yyyy"
        return f.string(from: month).capitalized
    }
    private func move(_ by: Int) { month = Schedule.calendar.date(byAdding: .month, value: by, to: month)! }
}

/// Questions answered wrong come back first.
struct TrainerView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var quiz: Quiz
    @State private var current: Question?
    @State private var options: [String] = []
    @State private var picked: String?

    var body: some View {
        Page(title: "Тренажёр") {
            if let q = current {
                Text("Выучено \(store.trainer.values.filter { $0 >= 2 }.count) из \(quiz.questions.count)").font(.footnote)
                Text(q.text).font(.headline).frame(maxWidth: .infinity, alignment: .leading).card()
                ForEach(options, id: \.self) { o in
                    Button { pick(o, q) } label: {
                        Text(strip(o)).multilineTextAlignment(.leading).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                            .background(tint(o, q), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .disabled(picked != nil)
                }
                if picked != nil { Button("Дальше") { next() }.buttonStyle(.glassProminent) }
            } else {
                Text("Вопросов нет. Загрузи документ в разделе «Ответы».").card()
            }
        }
        .onAppear { if current == nil { next() } }
    }

    private func strip(_ s: String) -> String {
        s.replacingOccurrences(of: "^\\s*([а-яa-d]\\)|\\d\\.)\\s*", with: "", options: .regularExpression)
    }
    private func tint(_ o: String, _ q: Question) -> Color {
        if picked == nil { return .white.opacity(0.12) }
        if q.answers.contains(o) { return .green.opacity(0.65) }
        return o == picked ? .red.opacity(0.65) : .white.opacity(0.08)
    }
    private func pick(_ o: String, _ q: Question) {
        picked = o
        let key = String(q.number)
        let right = q.answers.contains(o)
        store.trainer[key] = right ? (store.trainer[key].map { $0 + 1 } ?? 2) : 0
        store.touch()
        UINotificationFeedbackGenerator().notificationOccurred(right ? .success : .error)
    }
    private func next() {
        let pool = quiz.questions.filter { !$0.answers.isEmpty && $0.number != current?.number }
        let wrong = pool.filter { (store.trainer[String($0.number)] ?? 1) == 0 }
        let fresh = pool.filter { store.trainer[String($0.number)] == nil }
        let choice: Question?
        if !wrong.isEmpty && (fresh.isEmpty || Int.random(in: 0..<3) == 0) { choice = wrong.randomElement() }
        else if !fresh.isEmpty { choice = fresh.randomElement() }
        else { choice = pool.shuffled().min { (store.trainer[String($0.number)] ?? 0) < (store.trainer[String($1.number)] ?? 0) } }
        current = choice ?? quiz.questions.first
        options = current?.options.shuffled() ?? []
        picked = nil
    }
}

struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data = Data()
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct BackupView: View {
    @EnvironmentObject var store: Store
    @State private var saving = false
    @State private var picking = false
    @State private var file = BackupFile(data: Data())
    @State private var chosen: Data?
    @State private var status = ""
    var body: some View {
        Page(title: "Копия данных") {
            Text("В копии смены, деньги, заметки, напоминания, цели, накопления, память Юки и тренажёр. Ключ GenAPI и чат в неё не входят.")
                .font(.callout).card()
            Button("Сохранить копию в файл") {
                if let d = try? store.backup() { file = BackupFile(data: d); saving = true }
            }
            .buttonStyle(.glassProminent)
            Button("Восстановить из файла") { picking = true }.buttonStyle(.glass)
            if !status.isEmpty { Text(status).font(.footnote) }
        }
        .fileExporter(isPresented: $saving, document: file, contentType: .json, defaultFilename: "neon-" + Schedule.key(Date())) { r in
            if case .success = r { status = "Копия сохранена" }
        }
        .sheet(isPresented: $picking) {
            FilePicker { url in
                let data = try? Data(contentsOf: url)
                // the question appears after the picker has closed
                Task { try? await Task.sleep(for: .seconds(0.7)); chosen = data }
            }
            .ignoresSafeArea()
        }
        .alert("Заменить все данные копией?", isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } })) {
            Button("Заменить", role: .destructive) {
                do { try store.restore(chosen ?? Data()); status = "Данные восстановлены" }
                catch { status = "Это не копия «Неона»" }
            }
            Button("Отмена", role: .cancel) {}
        }
    }
}
