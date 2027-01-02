import Foundation
import UserNotifications

struct TaskReminder: Equatable {
    private static let prefix = "task."
    let identifier: String
    let title: String
    let date: Date

    init(identifier: String, title: String, date: Date) {
        self.identifier = identifier
        self.title = title
        self.date = date
    }

    init?(_ task: DailyTask) {
        guard !task.isDone, let id = task.reminderID, let date = task.scheduledAt,
              task.hasTime, date > .now else { return nil }
        identifier = Self.prefix + id.uuidString
        title = task.title
        self.date = date
    }

    static func authorize() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func refresh(_ reminders: [Self]) async throws {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        try Task.checkCancellation()
        var obsolete = Set(pending.map(\.identifier).filter { $0.hasPrefix(prefix) || $0.hasPrefix("habit.") })
        var updates: [UNNotificationRequest] = []
        for task in reminders.sorted(by: { $0.date < $1.date }).prefix(64) {
            let key = task.identifier
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: task.date)
            obsolete.remove(key)
            if let current = pending.first(where: { $0.identifier == key }),
               current.content.title == task.title,
               let trigger = current.trigger as? UNCalendarNotificationTrigger,
               trigger.dateComponents == components { continue }
            let content = UNMutableNotificationContent()
            content.title = task.title
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            updates.append(UNNotificationRequest(identifier: key, content: content, trigger: trigger))
        }
        if !obsolete.isEmpty { center.removePendingNotificationRequests(withIdentifiers: Array(obsolete)) }
        for request in updates {
            try Task.checkCancellation()
            try await center.add(request)
        }
    }
}
