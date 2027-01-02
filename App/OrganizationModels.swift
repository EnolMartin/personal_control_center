import Foundation
import SwiftData

enum GoalSource: String, CaseIterable, Codable {
    case manual = "A mano"
    case savings = "Con el ahorro"
    case habit = "Con un hábito"
}

@Model
final class PersonalGoal {
    var name: String
    var source: GoalSource
    var target: Int64
    var value: Int64 = 0
    var unit = ""
    var start: Date
    var end: Date?
    var project: Project?
    var habit: Habit?

    init(name: String, source: GoalSource, target: Int64, start: Date = .now) {
        self.name = name
        self.source = source
        self.target = target
        self.start = start
    }

    func progress(entries: [Movement], today: Date, calendar: Calendar = .current) -> Int64 {
        switch source {
        case .manual: return value
        case .habit: return Int64(habit?.count(inWeekOf: today, calendar: calendar) ?? 0)
        case .savings:
            let first = calendar.startOfDay(for: start)
            let last = min(end ?? today, today)
            let until = calendar.dateInterval(of: .day, for: last)?.end ?? last
            return entries.reduce(into: Int64.zero) { total, item in
                if !item.business && item.date >= first && item.date < until {
                    total += item.savingChange
                }
            }
        }
    }

    func step(_ delta: Int64) {
        guard source == .manual else { return }
        if delta == 1 && value < target { value += 1 }
        if delta == -1 && value > 0 { value -= 1 }
    }
}

@Model
final class SmokeFreePeriod {
    var start: Date
    var end: Date?

    init(start: Date) { self.start = start }

    func days(until now: Date, calendar: Calendar = .current) -> Int {
        max(0, calendar.dateComponents([.day], from: start, to: end ?? now).day ?? 0)
    }

    func restart(at date: Date, now: Date = .now, in context: ModelContext) -> Bool {
        guard end == nil, date > start, date <= now else { return false }
        end = date
        context.insert(SmokeFreePeriod(start: date))
        return true
    }
}

extension Project {
    func remove(in context: ModelContext) throws {
        for item in try context.fetch(FetchDescriptor<DailyTask>()) where item.project == self { item.project = nil }
        for item in try context.fetch(FetchDescriptor<Movement>()) where item.project == self { item.project = nil }
        for item in try context.fetch(FetchDescriptor<MonthlyRule>()) where item.project == self { item.project = nil }
        for item in try context.fetch(FetchDescriptor<PersonalGoal>()) where item.project == self { item.project = nil }
        for item in try context.fetch(FetchDescriptor<Note>()) where item.project == self { item.project = nil }
        context.delete(self)
    }
}
