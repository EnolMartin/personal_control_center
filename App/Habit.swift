import Foundation
import SwiftData

enum HabitFrequency: String, Codable, CaseIterable {
    case daily = "Todos los días"
    case weekdays = "Días concretos"
    case weekly = "Veces por semana"
}

@Model
final class Habit {
    var name: String
    var createdAt = Date.now
    var days: [Int] = []
    var color: ProjectColor?
    var frequency: HabitFrequency?
    var weekdays: [Int] = []
    var weeklyTarget = 3
    var reminderMinute: Int?
    var reminderID: UUID?

    init(name: String) { self.name = name }

    var schedule: HabitFrequency { frequency ?? .daily }
    var target: Int {
        switch schedule {
        case .daily: 7
        case .weekdays: weekdays.count
        case .weekly: weeklyTarget
        }
    }

    static func key(_ date: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.year, from: date) * 10000
            + calendar.component(.month, from: date) * 100
            + calendar.component(.day, from: date)
    }

    static func weekday(_ date: Date, calendar: Calendar = .current) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    static func week(of date: Date, calendar: Calendar = .current) -> [Date] {
        let offset = weekday(date, calendar: calendar)
        let start = calendar.startOfDay(for: date)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - offset, to: start) }
    }

    func completed(_ date: Date, calendar: Calendar = .current) -> Bool {
        days.contains(Self.key(date, calendar: calendar))
    }

    func count(inWeekOf date: Date, calendar: Calendar = .current) -> Int {
        Self.week(of: date, calendar: calendar).filter { completed($0, calendar: calendar) }.count
    }

    func due(_ date: Date, calendar: Calendar = .current) -> Bool {
        if completed(date, calendar: calendar) { return false }
        switch schedule {
        case .daily: return true
        case .weekdays: return weekdays.contains(Self.weekday(date, calendar: calendar))
        case .weekly: return count(inWeekOf: date, calendar: calendar) < weeklyTarget
        }
    }

    func toggle(_ date: Date, today: Date, calendar: Calendar = .current) {
        guard calendar.startOfDay(for: date) <= calendar.startOfDay(for: today) else { return }
        let key = Self.key(date, calendar: calendar)
        if days.contains(key) {
            days.removeAll { $0 == key }
        } else if due(date, calendar: calendar) {
            days.append(key)
        }
    }
}
