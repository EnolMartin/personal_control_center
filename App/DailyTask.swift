import Foundation
import SwiftData

@Model
final class Project {
    var name: String
    var color: ProjectColor
    var details = ""
    var archived = false

    init(name: String, color: ProjectColor) {
        self.name = name
        self.color = color
    }
}

enum ProjectColor: String, Codable, CaseIterable {
    case green = "Verde", blue = "Azul", ochre = "Ocre", purple = "Lila", orange = "Naranja"
}

enum TaskFrequency: String, Codable, CaseIterable {
    case daily = "Cada día", weekly = "Cada semana", monthly = "Cada mes"
}

@Model
final class DailyTask {
    var title: String
    var scheduledAt: Date?
    var hasTime = true
    var project: Project?
    var notes = ""
    var frequency: TaskFrequency?
    var monthlyDay: Int?
    var reminderID: UUID?
    var isDone = false
    var completedAt: Date?
    var generated = false
    @Relationship(deleteRule: .nullify, inverse: \DailyTask.previous)
    var next: DailyTask?
    var previous: DailyTask?

    init(title: String, scheduledAt: Date?, hasTime: Bool = true) {
        self.title = title
        self.scheduledAt = scheduledAt
        self.hasTime = scheduledAt != nil && hasTime
    }

    func moveToTomorrow(now: Date = .now, calendar: Calendar = .current) {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        scheduledAt = Self.combine(day: tomorrow, time: hasTime ? scheduledAt : nil, calendar: calendar)
        monthlyDay = nil
        generated = false
    }

    static func combine(day: Date, time: Date?, calendar: Calendar = .current) -> Date {
        guard let time else { return calendar.startOfDay(for: day) }
        return calendar.date(bySettingHour: calendar.component(.hour, from: time),
                             minute: calendar.component(.minute, from: time), second: 0, of: day) ?? day
    }

    func toggle(in context: ModelContext, now: Date = .now, calendar: Calendar = .current) {
        isDone.toggle()
        completedAt = isDone ? now : nil
        if !isDone {
            // Una edición manual de la siguiente tarea debe sobrevivir a Deshacer.
            if let next, next.generated, !next.isDone, next.next == nil {
                self.next = nil
                context.delete(next)
            }
            return
        }
        guard next == nil, let date = scheduledAt, let frequency else { return }
        let following: Date?
        switch frequency {
        case .daily: following = calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly: following = calendar.date(byAdding: .day, value: 7, to: date)
        case .monthly:
            guard let start = calendar.dateInterval(of: .month, for: date)?.end,
                  let days = calendar.range(of: .day, in: .month, for: start) else { return }
            let day = min(monthlyDay ?? calendar.component(.day, from: date), days.count)
            following = calendar.date(byAdding: .day, value: day - 1, to: start)
        }
        guard let following else { return }
        let when = Self.combine(day: following, time: hasTime ? date : nil, calendar: calendar)
        let item = DailyTask(title: title, scheduledAt: when, hasTime: hasTime)
        context.insert(item)
        item.project = project
        item.notes = notes
        item.frequency = frequency
        if frequency == .monthly { item.monthlyDay = monthlyDay ?? calendar.component(.day, from: date) }
        item.reminderID = reminderID == nil ? nil : UUID()
        item.generated = true
        next = item
    }
}

struct TaskAgenda {
    enum Group: String, CaseIterable {
        case overdue = "Atrasadas", today = "Hoy", tomorrow = "Mañana", later = "Próximas"
        case undated = "Sin fecha", completed = "Completadas"
    }

    private var groups: [Group: [DailyTask]] = [:]
    private(set) var finishedToday = false
    subscript(group: Group) -> [DailyTask] { groups[group] ?? [] }
    var due: [DailyTask] { self[.overdue] + self[.today] }

    init(_ tasks: [DailyTask], today: Date, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: today)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: start) ?? .distantFuture
        let later = calendar.date(byAdding: .day, value: 1, to: tomorrow) ?? .distantFuture
        for task in tasks {
            let group: Group
            if task.isDone {
                group = .completed
                if let date = task.completedAt ?? task.scheduledAt, calendar.isDate(date, inSameDayAs: start) {
                    finishedToday = true
                }
            } else if let date = task.scheduledAt {
                if date < start { group = .overdue }
                else if date < tomorrow { group = .today }
                else if date < later { group = .tomorrow }
                else { group = .later }
            } else {
                group = .undated
            }
            groups[group, default: []].append(task)
        }
        for group in Group.allCases {
            groups[group]?.sort { a, b in
                if group == .completed { return (a.completedAt ?? .distantPast) > (b.completedAt ?? .distantPast) }
                guard let first = a.scheduledAt, let second = b.scheduledAt else { return false }
                if a.hasTime != b.hasTime && calendar.isDate(first, inSameDayAs: second) { return a.hasTime }
                return first < second
            }
        }
    }
}
