import UserNotifications

/// Local notifications. iOS keeps at most 64 pending ones, so the plan is rebuilt on every change and launch.
enum Notifier {
    final class Foreground: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
    }
    static let foreground = Foreground()

    static func start() {
        let c = UNUserNotificationCenter.current()
        c.delegate = foreground
        c.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func plan(reminders: [Reminder], marks: [String: Mark], shiftAlerts: Bool, breaks: Breaks, payments: [Payment]) {
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        if UserDefaults.standard.bool(forKey: "notify.off") { return }
        let cal = Schedule.calendar
        let now = Date()
        func add(_ id: String, _ title: String, _ body: String, _ when: Date, daily: Bool) {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let parts = cal.dateComponents(daily ? [.hour, .minute] : [.year, .month, .day, .hour, .minute], from: when)
            c.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: daily)))
        }
        for r in reminders.filter({ $0.daily || $0.date > now }).sorted(by: { $0.date < $1.date }).prefix(18) {
            add(r.id.uuidString, "Юки напоминает", r.text, r.date, daily: r.daily)
        }
        for p in payments.sorted(by: { $0.due < $1.due }).prefix(6) {
            for (back, title) in [(1, "Завтра платёж"), (0, "Сегодня платёж")] {
                let d = cal.date(byAdding: .day, value: -back, to: p.due)!
                guard let when = cal.date(bySettingHour: 11, minute: 0, second: 0, of: d), when > now else { continue }
                add("pay-\(p.id.uuidString)-\(back)", title, "\(p.name): \(rub(p.amount))", when, daily: false)
            }
        }
        var planned = 0
        for i in -1..<6 {
            guard let shift = breaks.plan(cal.date(byAdding: .day, value: i, to: now)!, marks: marks) else { continue }
            for b in shift.breaks {
                for (offset, title, body) in [(Double((breaks.minutes - breaks.warnMinutes) * 60), "Перекур заканчивается", "Осталось \(breaks.warnMinutes) мин, пора на смену"), (Double(breaks.minutes * 60), "Перекур окончен", "Ты должен быть на смене")] {
                    let when = b.addingTimeInterval(offset)
                    if when > now && planned < 30 { add("break-\(Int(when.timeIntervalSince1970))", title, body, when, daily: false); planned += 1 }
                }
            }
        }
        guard shiftAlerts else { return }
        var count = 0
        for i in 0..<45 where count < 4 {
            let day = cal.date(byAdding: .day, value: i, to: now)!
            let next = cal.date(byAdding: .day, value: 1, to: day)!
            let shift = Schedule.shift(next)
            if shift == .off || marks[Schedule.key(next)] != nil { continue }
            guard let when = cal.date(bySettingHour: 20, minute: 0, second: 0, of: day), when > now else { continue }
            add("shift-" + Schedule.key(next), "Завтра смена", "Завтра \(shift.name), \(shift.time)", when, daily: false)
            count += 1
        }
    }
}
