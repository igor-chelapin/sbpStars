import SwiftUI

struct YukiView: View {
    @EnvironmentObject var store: Store
    @StateObject private var voice = YukiVoice()
    @EnvironmentObject var weather: Weather
    @EnvironmentObject var bridge: ChatBridge
    @State private var mood = ""
    @State private var forecast = false
    @AppStorage("yuki.briefed") private var briefed = ""
    @AppStorage("yuki.model") private var model = "deepseek-v4-flash"
    @AppStorage("yuki.aloud") private var aloud = true
    @State private var chat: [ChatMessage] = []
    @State private var draft = ""
    @State private var thinking = false
    @State private var settings = false
    @FocusState private var typing: Bool

    var body: some View {
        ZStack {
            NeonBackground()
            VStack(spacing: 8) {
                HStack {
                    Text("Юки").font(.title2.bold())
                    if store.streak > 0 { Text("🔥\(store.streak)").font(.headline) }
                    Spacer()
                    Button { forecast = true } label: {
                        Text(weather.now.map { "\(Weather.word($0.code).1) \(Weather.degrees($0.temp))" } ?? "⛅️")
                    }.buttonStyle(.glass)
                    Button { brief() } label: { Image(systemName: "sun.max.fill") }.buttonStyle(.glass)
                    Button { voice.stopSpeaking(); aloud.toggle() } label: {
                        Image(systemName: aloud ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    }.buttonStyle(.glass)
                    Button { settings = true } label: { Image(systemName: "gearshape.fill") }.buttonStyle(.glass)
                }
                if !typing {
                    Heroine(lines: [], height: 260, talking: voice.speaking, mood: mood)
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 8) {
                            if chat.isEmpty {
                                Text(Keychain.read().isEmpty && !ServerClient.enabled ? "Нажми на шестерёнку и впиши ключ GenAPI." : "Привет! Нажми на микрофон и говори.")
                                    .font(.callout).card(18)
                            }
                            ForEach(chat) { m in
                                VStack(alignment: m.mine ? .trailing : .leading, spacing: 2) {
                                    Text(m.text)
                                        .padding(10)
                                        .glassEffect(m.mine ? .regular.tint(.neonViolet.opacity(0.5)) : .regular, in: RoundedRectangle(cornerRadius: 18))
                                    if let via = m.via { Text(via).font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 6) }
                                }
                                .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
                                .id(m.id)
                            }
                            if thinking { ProgressView().frame(maxWidth: .infinity, alignment: .leading).id("wait") }
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .scrollDismissesKeyboard(.immediately)
                    .onChange(of: chat.count) { withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
                }
                if voice.listening { Text(voice.partial.isEmpty ? "Слушаю…" : voice.partial).italic().font(.footnote) }
                if !voice.problem.isEmpty { Text(voice.problem).font(.footnote).foregroundStyle(Color.neonPink) }
                if let last = chat.last, !last.mine, last.via == "сервер", last.text.contains("?"), !thinking {
                    HStack(spacing: 8) {
                        Button("Да") { send("да") }.buttonStyle(.glassProminent).tint(.green)
                        Button("Нет") { send("нет") }.buttonStyle(.glass)
                    }
                }
                HStack(spacing: 8) {
                    TextField("Написать Юки…", text: $draft)
                        .focused($typing)
                        .submitLabel(.send)
                        .onSubmit { send(draft) }
                        .padding(12)
                        .glassEffect(.regular, in: Capsule())
                    Button {
                        if !draft.isEmpty { send(draft) }
                        else if voice.listening { voice.finish() }
                        else { typing = false; voice.start() }
                    } label: {
                        Image(systemName: !draft.isEmpty ? "arrow.up" : voice.listening ? "stop.fill" : "mic.fill")
                            .font(.title2).frame(width: 34, height: 34)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(voice.listening ? .red : .pink)
                    .disabled(thinking)
                }
            }
            .padding(14)
        }
        .onAppear { voice.onText = { send($0) }; morning(); takePending() }
        .onChange(of: bridge.pending) { takePending() }
        .onChange(of: weather.now?.temp) { morning() }
        .sheet(isPresented: $forecast) { WeatherSheet() }
        .onDisappear { voice.cancel(); voice.stopSpeaking() }
        .sheet(isPresented: $settings) { YukiSettings() }
    }

    /// The first time Yuki is opened each day she tells the summary herself.
    private func morning() {
        if weather.now != nil && briefed != Schedule.key(Date()) { brief() }
    }

    private func brief() {
        briefed = Schedule.key(Date())
        weather.refresh()
        let cal = Schedule.calendar
        let now = Date()
        let hour = cal.component(.hour, from: now)
        var lines = [hour < 5 ? "Доброй ночи, Игорёк!" : hour < 12 ? "Доброе утро, Игорёк!" : hour < 18 ? "Добрый день, Игорёк!" : "Добрый вечер, Игорёк!"]
        if weather.now != nil { lines.append("За окном \(weather.summary). \(weather.advice)") }
        if let m = store.marks[Schedule.key(now)] { lines.append("Сегодня \(m.name).") }
        else {
            let s = Schedule.shift(now)
            lines.append(s == .off ? "Сегодня выходной." : "Сегодня \(s.name), \(s.time), перекур №\(Schedule.queue(now) ?? 0).")
        }
        let today = store.reminders.filter { $0.daily || cal.isDateInToday($0.date) }
        if !today.isEmpty { lines.append("Напоминания: " + today.map(\.text).joined(separator: "; ") + ".") }
        let soon = store.payments.filter { $0.daysLeft <= 3 }
        if !soon.isEmpty { lines.append("Платежи: " + soon.map { "\($0.name) \(rub($0.amount))" }.joined(separator: ", ") + ".") }
        let key = Schedule.key(now)
        let waiting = store.goals.filter { !$0.done && $0.year == cal.component(.year, from: now) && !$0.days.contains(key) }
        if !waiting.isEmpty { lines.append("Ещё не отмечены цели: " + waiting.prefix(3).map(\.title).joined(separator: ", ") + ".") }
        if store.streak > 1 { lines.append("Серия \(store.streak) дн., не бросай!") }
        let text = lines.joined(separator: "\n")
        chat.append(ChatMessage(mine: false, text: text))
        show("happy")
        if aloud && !voice.listening { voice.say(text, english: []) }
    }

    private func show(_ face: String) {
        mood = face
        Task { try? await Task.sleep(for: .seconds(8)); mood = "" }
    }

    /// A phrase handed over from the Home tab.
    private func takePending() {
        guard let p = bridge.pending else { return }
        if thinking { return }
        bridge.pending = nil
        send(p)
    }

    private func send(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !thinking else { return }
        let key = Keychain.read()
        if key.isEmpty && !ServerClient.enabled { settings = true; return }
        draft = ""
        chat.append(ChatMessage(mine: true, text: t))
        thinking = true
        voice.problem = ""
        Task {
            do {
                let answer = try await YukiBrain.respond(key: key, model: model, context: context(), history: chat)
                let (reply, actions) = (answer.reply, answer.actions)
                var done: [String] = []
                var english: [String] = []
                for a in actions { apply(a, done: &done, english: &english) }
                var shown = reply
                for e in english { shown += "\n\(e)" }
                for d in done { shown += "\n✓ \(d)" }
                if let n = answer.note { shown += "\n\(n)" }
                chat.append(ChatMessage(mine: false, text: shown, via: answer.via))
                if aloud && !voice.listening { voice.say(reply, english: english) }
            } catch {
                chat.append(ChatMessage(mine: false, text: "Не получилось: \(error.localizedDescription)"))
            }
            thinking = false
        }
    }

    /// Only what really happened here gets a check mark.
    private func apply(_ a: YukiAction, done: inout [String], english: inout [String]) {
        let text = a.string("text").trimmingCharacters(in: .whitespacesAndNewlines)
        switch a.type {
        case "add_shopping":
            guard !text.isEmpty else { return }
            store.buy(text)
            done.append("В список покупок: \(text)")
        case "bought":
            if let i = store.shopping.firstIndex(where: { !$0.done && match($0.text, text) }) { store.shopping[i].done = true; done.append("Куплено: \(store.shopping[i].text)") }
        case "add_payment":
            let day = (a.fields["day"] as? NSNumber)?.intValue ?? 0
            guard !text.isEmpty, amount(a) > 0, (1...31).contains(day) else { return }
            store.payments.append(Payment(name: text, amount: amount(a), day: day))
            done.append("Платёж «\(text)»: \(rub(amount(a))), \(day) числа")
        case "paid":
            if let p = store.payments.first(where: { match($0.name, text) }) { store.pay(p.id); done.append("Отметила оплату «\(p.name)» и записала в расходы") }
        case "add_debt":
            guard !text.isEmpty, amount(a) > 0 else { return }
            let mine = a.fields["mine"] as? Bool ?? false
            store.debts.append(Debt(who: text, amount: amount(a), mine: mine))
            done.append(mine ? "Записала: ты должен \(text) \(rub(amount(a)))" : "Записала: \(text) должен тебе \(rub(amount(a)))")
        case "close_debt":
            if let i = store.debts.firstIndex(where: { match($0.who, text) }) { let d = store.debts.remove(at: i); done.append("Долг с «\(d.who)» закрыт") }
        case "mood": show(text)
        case "outfit":
            guard let o = Outfit(rawValue: text) else { return }
            UserDefaults.standard.set(o.rawValue, forKey: "yuki.outfit")
            done.append("Переоделась: \(o.name)")
        case "add_entry":
            let amount = (a.fields["amount"] as? NSNumber)?.doubleValue ?? Double(a.string("amount")) ?? 0
            guard amount > 0 else { return }
            let income = a.fields["income"] as? Bool ?? false
            let list = income ? incomeCategories : expenseCategories
            let category = list.contains(a.string("category")) ? a.string("category") : "Другое"
            store.entries.append(Entry(income: income, amount: amount, category: category, note: a.string("note"), date: date(a.string("date")) ?? Date()))
            done.append("\(income ? "Доход" : "Расход") \(rub(amount)), \(category)")
        case "set_mark":
            guard let d = date(a.string("date")) else { return }
            let mark: Mark? = a.string("mark") == "vacation" ? .vacation : a.string("mark") == "sick" ? .sick : nil
            store.marks[Schedule.key(d)] = mark
            done.append("\(Schedule.key(d)): \(mark?.name ?? "отметка снята")")
        case "say_english":
            if !text.isEmpty { english.append(text) }
        case "remember":
            guard !text.isEmpty, !store.memory.contains(text) else { return }
            store.memory.append(text)
            done.append("Запомнила")
        case "forget":
            guard !text.isEmpty else { return }
            let before = store.memory.count
            store.memory.removeAll { $0.localizedCaseInsensitiveContains(text) }
            if store.memory.count < before { done.append("Забыла") }
        case "add_reminder":
            guard !text.isEmpty, let d = date(a.string("date")) else { return }
            let t = a.string("time").split(separator: ":").compactMap { Int($0) }
            guard t.count == 2, let when = Schedule.calendar.date(bySettingHour: t[0], minute: t[1], second: 0, of: d) else { return }
            let daily = a.fields["daily"] as? Bool ?? false
            guard daily || when > Date() else { return }
            store.reminders.append(Reminder(text: text, date: when, daily: daily))
            let f = DateFormatter(); f.locale = Schedule.calendar.locale; f.dateFormat = daily ? "'каждый день в' HH:mm" : "d MMMM 'в' HH:mm"
            done.append("Напоминание \(f.string(from: when)): \(text)")
        case "delete_reminder":
            if let i = store.reminders.firstIndex(where: { match($0.text, text) }) { done.append("Убрала напоминание «\(store.reminders.remove(at: i).text)»") }
        case "add_note":
            guard !text.isEmpty else { return }
            store.notes.insert(Note(text: text), at: 0)
            done.append("Записала в заметки")
        case "delete_note":
            if let i = store.notes.firstIndex(where: { match($0.text, text) }) { store.notes.remove(at: i); done.append("Заметку удалила") }
        case "add_goal":
            guard !text.isEmpty else { return }
            let year = (a.fields["year"] as? NSNumber)?.intValue ?? Schedule.calendar.component(.year, from: Date())
            store.goals.append(Goal(title: text, year: year))
            done.append("Цель на \(year): \(text)")
        case "check_goal", "done_goal":
            guard let i = store.goals.firstIndex(where: { !$0.done && match($0.title, text) }) else { return }
            if a.type == "done_goal" { store.goals[i].done = true }
            else if !store.goals[i].days.contains(Schedule.key(Date())) { store.goals[i].days.append(Schedule.key(Date())) }
            store.touch()
            done.append("\(a.type == "done_goal" ? "Выполнена цель" : "Отметила на сегодня") «\(store.goals[i].title)»")
        case "add_saving":
            guard !text.isEmpty, amount(a) > 0 else { return }
            store.savings.append(Saving(name: text, target: amount(a)))
            done.append("Копим на «\(text)»: \(rub(amount(a)))")
        case "put_saving":
            guard amount(a) != 0, let i = store.savings.firstIndex(where: { match($0.name, text) }) else { return }
            store.savings[i].steps.append(.init(date: Date(), amount: amount(a)))
            if amount(a) > 0 { store.touch() }
            done.append("\(store.savings[i].name): \(rub(store.savings[i].saved)) из \(rub(store.savings[i].target))")
        default: break
        }
    }

    private func match(_ value: String, _ part: String) -> Bool { !part.isEmpty && value.localizedCaseInsensitiveContains(part) }
    private func amount(_ a: YukiAction) -> Double { (a.fields["amount"] as? NSNumber)?.doubleValue ?? Double(a.string("amount")) ?? 0 }

    private func date(_ s: String) -> Date? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Schedule.calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }

    private func context() -> String {
        let cal = Schedule.calendar
        let now = Date()
        let f = DateFormatter(); f.locale = cal.locale; f.dateFormat = "EEEE, d MMMM yyyy, HH:mm"
        var out = "Сейчас: \(f.string(from: now)) (\(Schedule.key(now)))\nСмены на 31 день (утро 7:00-16:00, ночь 16:00-01:00):\n"
        for i in 0..<31 {
            let d = cal.date(byAdding: .day, value: i, to: now)!
            let shift = store.marks[Schedule.key(d)]?.name ?? Schedule.shift(d).name
            let queue = Schedule.queue(d).map { ", перекур №\($0)" } ?? ""
            out += "\(Schedule.key(d)): \(shift)\(queue)\n"
        }
        let month = store.entries.filter { cal.isDate($0.date, equalTo: now, toGranularity: .month) }
        let income = month.filter(\.income).reduce(0) { $0 + $1.amount }
        let expense = month.filter { !$0.income }.reduce(0) { $0 + $1.amount }
        out += "Деньги за этот месяц: доходы \(rub(income)), расходы \(rub(expense)).\nПоследние записи:\n"
        for e in month.sorted(by: { $0.date > $1.date }).prefix(15) {
            out += "\(Schedule.key(e.date)) \(e.income ? "+" : "-")\(rub(e.amount)) \(e.category) \(e.note)\n"
        }
        if let w = weather.now {
            out += "Погода сейчас: \(weather.summary). Прогноз: " + w.days.map { "\($0.id) \(Weather.word($0.code).0) от \(Weather.degrees($0.min)) до \(Weather.degrees($0.max)), осадки \($0.rain)%" }.joined(separator: "; ") + "\n"
        }
        out += "Уровень Игоря в приложении \(store.level), серия дней \(store.streak).\n"
        out += "Покупки: " + store.shopping.filter { !$0.done }.map(\.text).joined(separator: ", ") + "\n"
        out += "Платежи: " + store.payments.map { "\($0.name) \(rub($0.amount)), через \($0.daysLeft) дн." }.joined(separator: "; ") + "\n"
        out += "Долги: " + store.debts.map { "\($0.mine ? "Игорь должен" : "Игорю должен") \($0.who) \(rub($0.amount))" }.joined(separator: "; ") + "\n"
        if let p = store.breaks.current(now, marks: store.marks) { out += "Перекуры ближайшей смены: " + p.breaks.map { f.string(from: $0) }.joined(separator: ", ") + "\n" }
        out += "Напоминания:\n" + store.reminders.filter { $0.daily || $0.date > now }.map { "- \(f.string(from: $0.date))\($0.daily ? " (каждый день)" : "") \($0.text)" }.joined(separator: "\n") + "\n"
        out += "Заметки:\n" + store.notes.prefix(10).map { "- " + $0.text.prefix(200) }.joined(separator: "\n") + "\n"
        out += "Цели:\n" + store.goals.map { "- \($0.year) \($0.title)\($0.done ? " (выполнена)" : ""), отмечено дней: \($0.days.count)" }.joined(separator: "\n") + "\n"
        out += "Накопления:\n" + store.savings.map { "- \($0.name): \(rub($0.saved)) из \(rub($0.target))" }.joined(separator: "\n") + "\n"
        let salary = store.pay.month(now, marks: store.marks)
        out += "Расчёт зарплаты за этот месяц по графику (ставка \(rub(store.pay.rate)) в час): на руки примерно \(rub(salary.net.rounded())), смен \(salary.shifts).\n"
        out += "Что Игорь просил помнить:\n" + (store.memory.isEmpty ? "пока пусто" : store.memory.map { "- " + $0 }.joined(separator: "\n"))
        return out
    }
}

private struct YukiSettings: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("yuki.model") private var model = "deepseek-v4-flash"
    @AppStorage("yuki.outfit") private var outfit = Outfit.auto.rawValue
    @State private var key = Keychain.read()
    @State private var status = ""
    @State private var serverURL = ServerKeychain.read(ServerKeychain.urlName)
    @State private var serverToken = ServerKeychain.read(ServerKeychain.tokenName)
    @State private var serverStatus = ""
    @AppStorage(ServerClient.enabledKey) private var useServer = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Ключ GenAPI") {
                    SecureField("Вставь ключ", text: $key).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Проверить ключ") {
                        status = "Проверяю…"
                        Task {
                            do { try await YukiBrain.test(key: clean); status = "Ключ принят" }
                            catch { status = error.localizedDescription }
                        }
                    }
                    .disabled(clean.isEmpty)
                    if !status.isEmpty { Text(status).font(.footnote) }
                }
                Section("Сервер Юки (дома)") {
                    TextField("http://192.168.x.x:8765", text: $serverURL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    SecureField("Токен", text: $serverToken).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Toggle("Отвечать через сервер, когда он доступен", isOn: $useServer)
                    Button("Проверить связь") {
                        saveServer()
                        serverStatus = "Проверяю…"
                        Task {
                            do { try await ServerClient.ping(timeout: 3, force: true); serverStatus = "Юки дома, сервер отвечает" }
                            catch { serverStatus = error.localizedDescription }
                        }
                    }
                    .disabled(serverURL.trimmingCharacters(in: .whitespaces).isEmpty || serverToken.trimmingCharacters(in: .whitespaces).isEmpty)
                    if !serverStatus.isEmpty { Text(serverStatus).font(.footnote) }
                }
                Section("Наряд") {
                    Picker("Наряд", selection: $outfit) { ForEach(Outfit.allCases.filter { o in Pet.unlock.allSatisfy { $0.0 != o || store.pet.love >= $0.1 } }, id: \.self) { Text($0.name).tag($0.rawValue) } }
                }
                Section("Модель") {
                    TextField("deepseek-v4-flash", text: $model).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section("Что Юки помнит") {
                    if store.memory.isEmpty { Text("Пока ничего").foregroundStyle(.secondary) }
                    ForEach(store.memory, id: \.self) { Text($0) }
                        .onDelete { store.memory.remove(atOffsets: $0) }
                }
            }
            .navigationTitle("Настройки Юки")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { Keychain.save(clean); saveServer(); dismiss() }
                }
            }
        }
    }

    private func saveServer() {
        ServerKeychain.save(ServerKeychain.urlName, serverURL.trimmingCharacters(in: .whitespacesAndNewlines))
        ServerKeychain.save(ServerKeychain.tokenName, serverToken.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var clean: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }
}
