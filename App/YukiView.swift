import SwiftUI

struct YukiView: View {
    @EnvironmentObject var store: Store
    @StateObject private var voice = YukiVoice()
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
                    Spacer()
                    Button { voice.stopSpeaking(); aloud.toggle() } label: {
                        Image(systemName: aloud ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    }.buttonStyle(.glass)
                    Button { settings = true } label: { Image(systemName: "gearshape.fill") }.buttonStyle(.glass)
                }
                if !typing {
                    Heroine(lines: [], height: 220, talking: voice.speaking)
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 8) {
                            if chat.isEmpty {
                                Text(Keychain.read().isEmpty ? "Нажми на шестерёнку и впиши ключ GenAPI." : "Привет! Нажми на микрофон и говори.")
                                    .font(.callout).card(18)
                            }
                            ForEach(chat) { m in
                                Text(m.text)
                                    .padding(10)
                                    .glassEffect(m.mine ? .regular.tint(.neonViolet.opacity(0.5)) : .regular, in: RoundedRectangle(cornerRadius: 18))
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
        .onAppear { voice.onText = { send($0) } }
        .onDisappear { voice.cancel(); voice.stopSpeaking() }
        .sheet(isPresented: $settings) { YukiSettings() }
    }

    private func send(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !thinking else { return }
        let key = Keychain.read()
        if key.isEmpty { settings = true; return }
        draft = ""
        chat.append(ChatMessage(mine: true, text: t))
        thinking = true
        voice.problem = ""
        Task {
            do {
                let (reply, actions) = try await YukiBrain.ask(key: key, model: model, context: context(), history: chat)
                var done: [String] = []
                var english: [String] = []
                for a in actions { apply(a, done: &done, english: &english) }
                var shown = reply
                for e in english { shown += "\n\(e)" }
                for d in done { shown += "\n✓ \(d)" }
                chat.append(ChatMessage(mine: false, text: shown))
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
        default: break
        }
    }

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
        out += "Что Игорь просил помнить:\n" + (store.memory.isEmpty ? "пока пусто" : store.memory.map { "- " + $0 }.joined(separator: "\n"))
        return out
    }
}

private struct YukiSettings: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("yuki.model") private var model = "deepseek-v4-flash"
    @State private var key = Keychain.read()
    @State private var status = ""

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
                    Button("Готово") { Keychain.save(clean); dismiss() }
                }
            }
        }
    }

    private var clean: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }
}
