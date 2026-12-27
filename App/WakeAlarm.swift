import SwiftUI
import AlarmKit
import ActivityKit

struct WakeInfo: AlarmMetadata {}

/// Real system alarms (ring in silent mode too), planned three weeks ahead from the shift schedule.
@MainActor
enum WakeAlarm {
    static let days = 21
    private static let d = UserDefaults.standard
    static var on: Bool { d.bool(forKey: "alarm.on") }
    /// Minutes from midnight.
    static var morning: Int { d.object(forKey: "alarm.morning") as? Int ?? 330 }
    static var evening: Int { d.object(forKey: "alarm.evening") as? Int ?? 870 }
    static var eveningOn: Bool { d.object(forKey: "alarm.eveningOn") as? Bool ?? true }

    static func upcoming(marks: [String: Mark]) -> [(date: Date, shift: Shift)] {
        let cal = Schedule.calendar
        let now = Date()
        return (0..<days).compactMap { i in
            let day = cal.date(byAdding: .day, value: i, to: now)!
            let shift = Schedule.shift(day)
            if shift == .off || marks[Schedule.key(day)] != nil || (shift == .night && !eveningOn) { return nil }
            let m = shift == .morning ? morning : evening
            guard let when = cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: day), when > now else { return nil }
            return (when, shift)
        }
    }

    /// The same moment always gets the same id, so unchanged alarms are left alone.
    private static func id(_ date: Date) -> UUID {
        let t = String(format: "%012llx", UInt64(date.timeIntervalSince1970))
        return UUID(uuidString: "00000000-0000-4000-8000-" + t)!
    }

    private static var running: Task<Void, Never>?

    static func sync(marks: [String: Mark]) {
        let previous = running
        running = Task {
            await previous?.value
            let manager = AlarmManager.shared
            guard manager.authorizationState == .authorized else { d.set("", forKey: "alarm.error"); return }
            let wanted = on && !d.bool(forKey: "notify.off") ? upcoming(marks: marks) : []
            let ids = Set(wanted.map { id($0.date) })
            let existing = (try? manager.alarms) ?? []
            for a in existing where !ids.contains(a.id) && a.state != .alerting { try? manager.cancel(id: a.id) }
            let have = Set(existing.map(\.id))
            var error = ""
            for w in wanted where !have.contains(id(w.date)) {
                let title: LocalizedStringResource = w.shift == .morning ? "Подъём! Утренняя смена" : "Пора! Смена с 16:00"
                let alert = AlarmPresentation.Alert(title: title,
                                                    stopButton: AlarmButton(text: "Встаю", textColor: .white, systemImageName: "sun.max.fill"))
                let attributes = AlarmAttributes<WakeInfo>(presentation: AlarmPresentation(alert: alert), tintColor: .pink)
                let config = AlarmManager.AlarmConfiguration.alarm(schedule: .fixed(w.date), attributes: attributes, sound: .named("wake.caf"))
                do { _ = try await manager.schedule(id: id(w.date), configuration: config) }
                catch let e { error = e.localizedDescription }
            }
            d.set(error, forKey: "alarm.error")
        }
    }

    static func ask() async -> Bool {
        (try? await AlarmManager.shared.requestAuthorization()) == .authorized
    }
}

struct AlarmView: View {
    @EnvironmentObject var store: Store
    @AppStorage("alarm.on") private var on = false
    @AppStorage("alarm.morning") private var morning = 330
    @AppStorage("alarm.evening") private var evening = 870
    @AppStorage("alarm.eveningOn") private var eveningOn = true
    @AppStorage("alarm.error") private var error = ""
    @State private var denied = false

    var body: some View {
        Page(title: "Будильник") {
            VStack(spacing: 10) {
                Toggle("Будить по графику", isOn: Binding(get: { on }, set: { turn($0) }))
                DatePicker("Утренняя смена", selection: time($morning), displayedComponents: .hourAndMinute)
                Toggle("Будить на смену с 16:00", isOn: $eveningOn)
                if eveningOn { DatePicker("Смена с 16:00", selection: time($evening), displayedComponents: .hourAndMinute) }
            }
            .card()
            if UserDefaults.standard.bool(forKey: "notify.off") { Text("Сейчас всё выключено в «Настройках», будильник не зазвонит.").font(.footnote).foregroundStyle(Color.neonPink) }
            if denied { Text("Разреши будильники: Настройки → Неон → Будильники.").font(.footnote).foregroundStyle(Color.neonPink) }
            if !error.isEmpty { Text("Не получилось поставить: \(error)").font(.footnote).foregroundStyle(Color.neonPink) }
            if on {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ближайшие").font(.headline)
                    ForEach(Array(WakeAlarm.upcoming(marks: store.marks).prefix(6)), id: \.date) { a in
                        Text(label(a.date)).font(.subheadline)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            Text("Будильники ставятся на 3 недели вперёд и продлеваются, когда открываешь приложение. В отпуск, больничный и выходные молчат. Первый раз проверь: поставь время на пару минут вперёд.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: morning) { WakeAlarm.sync(marks: store.marks) }
        .onChange(of: evening) { WakeAlarm.sync(marks: store.marks) }
        .onChange(of: eveningOn) { WakeAlarm.sync(marks: store.marks) }
    }

    private func turn(_ value: Bool) {
        Task {
            if value {
                let ok = await WakeAlarm.ask()
                denied = !ok
                on = ok
            } else {
                on = false
            }
            WakeAlarm.sync(marks: store.marks)
        }
    }
    private func time(_ minutes: Binding<Int>) -> Binding<Date> {
        let cal = Schedule.calendar
        return Binding(get: { cal.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: Date())! },
                       set: { let c = cal.dateComponents([.hour, .minute], from: $0); minutes.wrappedValue = c.hour! * 60 + c.minute! })
    }
    private func label(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Schedule.calendar.locale; f.calendar = Schedule.calendar; f.dateFormat = "EEEE, d MMMM, HH:mm"
        return f.string(from: date).capitalized
    }
}
