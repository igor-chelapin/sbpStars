import SwiftUI

/// Home tab: room, care status and quick phrases. Everything comes from the home server; without it the tab says Yuki is away.
struct HomeView: View {
    @EnvironmentObject var bridge: ChatBridge
    @Environment(\.scenePhase) private var phase
    @State private var state: HomeState?
    @State private var problem: String?
    @State private var offline = false
    @State private var loading = false
    @State private var busy = false
    @State private var loadedAt = Date.distantPast

    private let phrases = ["Включи музыку", "Что играет?", "Кто в сети?", "Открой YouTube на компьютере",
                           "Что с фильмом на Toshiba?", "Прочитай последние сообщения Z.P.R."]

    var body: some View {
        NavigationStack {
            ZStack {
                NeonBackground()
                ScrollView {
                    VStack(spacing: 12) {
                        if !ServerClient.configured {
                            Text("Сервер Юки не настроен. Адрес и токен вводятся в настройках Юки (шестерёнка на первой вкладке).")
                                .font(.callout).card(18)
                        } else if offline {
                            Text("Юки вне дома").font(.headline).frame(maxWidth: .infinity, alignment: .leading).card(18)
                            if let problem { Text(problem).font(.footnote).foregroundStyle(.secondary) }
                        } else if let s = state {
                            room(s)
                            care(s)
                        } else if loading {
                            ProgressView().padding()
                        }
                        if ServerClient.configured { ask }
                    }
                    .padding(14)
                }
                .refreshable { await load() }
            }
            .navigationTitle("Дом")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
        .task { await load() }
        .onChange(of: phase) { if phase == .active { Task { await load() } } }
        .onChange(of: bridge.tab) { if bridge.tab == 5 { Task { await load() } } }
    }

    // MARK: blocks

    private func room(_ s: HomeState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Комната").font(.headline)
            if let r = s.room {
                row("thermometer.medium", "Температура", r.temp.map { String(format: "%.1f °C", $0) })
                row("humidity", "Влажность", r.humidity.map { "\(Int($0.rounded())) %" })
                row("sun.max", "Освещённость", r.lightPercent.map { "\(Int($0.rounded())) %" })
                if let on = r.lightOn {
                    Toggle(isOn: Binding(get: { on }, set: { act($0 ? "light_on" : "light_off") })) {
                        Label("Свет", systemImage: "lightbulb")
                    }.disabled(busy)
                } else {
                    row("lightbulb", "Свет", nil)
                }
                if let age = r.ageS { Text("обновлено \(Int(age.rounded())) с назад").font(.caption).foregroundStyle(.secondary) }
            } else {
                Text("Датчики не отвечают").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).card(18)
    }

    private func care(_ s: HomeState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Забота").font(.headline)
            row("house", "Дома", s.presence?.atHome.map { $0 ? "да" : "нет" })
            if let m = s.presence?.sinceMin, s.presence?.atHome == true { Text("уже \(minutes(m))").font(.caption).foregroundStyle(.secondary) }
            if s.care?.enabled == false {
                row("moon.zzz", "Ночной режим", "выключен")
            } else if s.care?.night == true {
                row("moon.zzz.fill", "Ночной режим", "идёт")
                if let t = s.care?.nightSince { Text("Интернет отключили: \(clock(t))").font(.footnote) }
                if let t = s.care?.nightUntil { Text("Вернут: \(clock(t))").font(.footnote) }
            } else {
                row("moon.zzz", "Ночной режим", "сейчас не действует")
                if let t = s.care?.nightUntil { Text("Следующее включение интернета: \(clock(t))").font(.footnote) }
            }
            if let t = s.care?.snoozedUntil { Text("Отложено до \(clock(t))").font(.footnote).foregroundStyle(Color.neonCyan) }
            Button("Отложи на 30 минут") { act("snooze", minutes: 30) }
                .buttonStyle(.glass).disabled(busy)
            if let tr = s.traffic, let on = tr.enabled {
                Toggle(isOn: Binding(get: { on }, set: { act($0 ? "traffic_on" : "traffic_off") })) {
                    Label("Мониторинг трафика", systemImage: "waveform.path.ecg")
                }.disabled(busy)
                if tr.running == true { Text("сейчас работает").font(.caption).foregroundStyle(.secondary) }
            }
            if let problem, !offline { Text(problem).font(.footnote).foregroundStyle(Color.neonPink) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).card(18)
    }

    private var ask: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Спросить Юки").font(.headline)
            ForEach(phrases, id: \.self) { p in
                Button { bridge.ask(p) } label: { Text(p).frame(maxWidth: .infinity, alignment: .leading) }
                    .buttonStyle(.glass)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).card(18)
    }

    private func row(_ icon: String, _ title: String, _ value: String?) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text(value ?? "нет данных").foregroundStyle(value == nil ? .secondary : .primary)
        }
    }

    // MARK: data

    private func load() async {
        guard ServerClient.configured, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            try await ServerClient.ping(timeout: 2)
            state = try await ServerClient.home()
            offline = false
            problem = nil
        } catch let e as ServerError {
            if case .unauthorized = e { offline = false; problem = e.localizedDescription; state = nil }
            else { offline = true; problem = nil; state = nil }
        } catch {
            offline = true; state = nil
        }
    }

    private func act(_ name: String, minutes: Int? = nil) {
        busy = true
        Task {
            do { try await ServerClient.action(name, minutes: minutes); problem = nil }
            catch { problem = (error as? ServerError)?.localizedDescription ?? "Не получилось" }
            try? await Task.sleep(for: .seconds(1))
            state = try? await ServerClient.home()
            busy = false
        }
    }

    private func minutes(_ m: Double) -> String {
        let v = Int(m.rounded())
        return v < 60 ? "\(v) мин" : "\(v / 60) ч \(v % 60) мин"
    }

    /// The server sends ISO times; show only the clock, or the raw text if it is not a date.
    private func clock(_ iso: String) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let g = ISO8601DateFormatter()
        if let d = f.date(from: iso) ?? g.date(from: iso) {
            let o = DateFormatter(); o.dateFormat = "HH:mm"; o.locale = Schedule.calendar.locale
            return o.string(from: d)
        }
        let plain = DateFormatter(); plain.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"; plain.locale = Locale(identifier: "en_US_POSIX")
        if let d = plain.date(from: String(iso.prefix(19))) {
            let o = DateFormatter(); o.dateFormat = "HH:mm"; return o.string(from: d)
        }
        return iso
    }
}
