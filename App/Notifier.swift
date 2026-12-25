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

    static func plan(reminders: [Reminder], marks: [String: Mark], shiftAlerts: Bool) {
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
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
        for r in reminders.filter({ $0.daily || $0.date > now }).sorted(by: { $0.date < $1.date }).prefix(40) {
            add(r.id.uuidString, "Юки напоминает", r.text, r.date, daily: r.daily)
        }
        guard shiftAlerts else { return }
        var count = 0
        for i in 0..<45 where count < 20 {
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
