import Foundation
import SwiftData

@main
struct TaskTests {
    @MainActor static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Madrid")!
        func date(_ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2028, month: month, day: day, hour: hour))!
        }
        let container = try ModelContainer(for: DailyTask.self, Project.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let today = date(1, 31)
        let late = DailyTask(title: "Atrasada", scheduledAt: date(1, 30))
        let early = DailyTask(title: "Primera", scheduledAt: date(1, 31, 9))
        let untimed = DailyTask(title: "Sin hora", scheduledAt: today, hasTime: false)
        let other = DailyTask(title: "Sin fecha", scheduledAt: nil)
        let tomorrow = DailyTask(title: "Mañana", scheduledAt: date(2, 1))
        let later = DailyTask(title: "Próxima", scheduledAt: date(2, 2))
        let tasks = [untimed, early, later, late, tomorrow, other]
        for task in tasks { context.insert(task) }
        let agenda = TaskAgenda(tasks, today: today, calendar: calendar)
        precondition(agenda.due == [late, early, untimed])
        precondition(agenda[.tomorrow] == [tomorrow] && agenda[.later] == [later])
        precondition(agenda[.undated] == [other] && !agenda.finishedToday)
        other.moveToTomorrow(now: today, calendar: calendar)
        precondition(!other.hasTime && other.scheduledAt == date(2, 1))

        let project = Project(name: "Estudios", color: .blue)
        context.insert(project)
        early.project = project
        early.notes = "Temario"
        early.reminderID = UUID()
        early.frequency = .monthly
        early.toggle(in: context, now: today, calendar: calendar)
        try context.save()
        let february = early.next!
        precondition(february.scheduledAt == date(2, 29, 9))
        precondition(february.project == project && february.notes == early.notes)
        precondition(february.reminderID != nil && february.reminderID != early.reminderID)
        let finished = TaskAgenda([early], today: today, calendar: calendar)
        precondition(finished.due.isEmpty && finished.finishedToday && finished[.completed] == [early])
        february.toggle(in: context, calendar: calendar)
        precondition(february.next?.scheduledAt == date(3, 31, 9))
        february.toggle(in: context, calendar: calendar)
        early.toggle(in: context, calendar: calendar)
        try context.save()
        let count = try context.fetchCount(FetchDescriptor<DailyTask>())
        precondition(count == tasks.count && early.next == nil && early.completedAt == nil)

        late.frequency = .weekly
        late.toggle(in: context, calendar: calendar)
        let edited = late.next!
        precondition(edited.scheduledAt == date(2, 6))
        edited.moveToTomorrow(now: today, calendar: calendar)
        late.toggle(in: context, calendar: calendar)
        late.toggle(in: context, calendar: calendar)
        precondition(late.next == edited && edited.scheduledAt == date(2, 1))

        later.frequency = .daily
        later.scheduledAt = date(3, 25, 10)
        later.toggle(in: context, calendar: calendar)
        precondition(later.next?.scheduledAt == date(3, 26, 10))

        let reminder = DailyTask(title: "Aviso", scheduledAt: .distantFuture)
        precondition(TaskReminder(reminder) == nil)
        reminder.reminderID = UUID()
        let initial = TaskReminder(reminder)!
        reminder.title = "Aviso editado"
        let changed = TaskReminder(reminder)!
        precondition(initial.identifier == changed.identifier && initial.title != changed.title)
        reminder.isDone = true
        precondition(TaskReminder(reminder) == nil)
        reminder.isDone = false
        reminder.scheduledAt = .distantPast
        precondition(TaskReminder(reminder) == nil)
        print("Pruebas de tareas superadas")
    }
}
