import SwiftData
import SwiftUI

struct OrganizationView: View {
    let today: Date
    @Binding var editor: Editor?
    @State private var habits = false

    var body: some View {
        Picker("Organización", selection: $habits) {
            Text("Tareas").tag(false)
            Text("Hábitos").tag(true)
        }
        .pickerStyle(.segmented)
        if habits {
            HabitList(today: today, summary: false, editor: $editor)
            Button("Añadir hábito") { editor = .habit(nil) }
                .foregroundStyle(Theme.accent).frame(minHeight: 44)
        } else {
            TaskList(today: today, summary: false, editor: $editor)
        }
    }
}

struct TaskList: View {
    let today: Date
    let summary: Bool
    @Binding var editor: Editor?
    @Environment(CompletionStore.self) private var completion
    @Query(sort: \DailyTask.scheduledAt) private var tasks: [DailyTask]
    @State private var expanded = false
    @State private var showDone = false

    var body: some View {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) ?? .distantFuture
        let pending = tasks.filter { !$0.isDone }
        if summary {
            let due = pending.filter { $0.scheduledAt < tomorrow }
            Panel(title: "Tareas") {
                if due.isEmpty {
                    EmptyRows(done: tasks.contains {
                        $0.isDone && Calendar.current.isDate($0.completedAt ?? $0.scheduledAt, inSameDayAs: today)
                    }, message: "Sin tareas para hoy")
                }
                ForEach(due.prefix(expanded ? due.count : 4)) { row($0) }
                if due.count > 4 {
                    Button(expanded ? "Ver menos" : "Ver \(due.count - 4) más") { expanded.toggle() }
                        .foregroundStyle(Theme.accent).frame(minHeight: 44)
                }
            }
        } else {
            let done = tasks.filter(\.isDone)
            let later = Calendar.current.date(byAdding: .day, value: 1, to: tomorrow) ?? .distantFuture
            group("Atrasadas", pending.filter { $0.scheduledAt < today })
            group("Hoy", pending.filter { $0.scheduledAt >= today && $0.scheduledAt < tomorrow })
            group("Mañana", pending.filter { $0.scheduledAt >= tomorrow && $0.scheduledAt < later })
            group("Próximas", pending.filter { $0.scheduledAt >= later })
            if pending.isEmpty { Text("Sin tareas pendientes").foregroundStyle(Theme.secondary) }
            if !done.isEmpty {
                Button(showDone ? "Ocultar completadas" : "Ver completadas") { showDone.toggle() }
                    .foregroundStyle(Theme.accent).frame(minHeight: 44)
                if showDone { group("Completadas", done) }
            }
        }
    }

    @ViewBuilder private func group(_ title: String, _ items: [DailyTask]) -> some View {
        if !items.isEmpty {
            Panel(title: title) { ForEach(items) { row($0) } }
        }
    }

    private func row(_ task: DailyTask) -> some View {
        let late = task.scheduledAt < today && !task.isDone
        let date = task.scheduledAt
        let showDate = late || !Calendar.current.isDate(date, inSameDayAs: today)
        return HStack(spacing: 0) {
            CheckButton(title: task.title, done: task.isDone) {
                completion.change(task, message: "Tarea completada", undoable: !task.isDone) {
                    task.isDone.toggle()
                    task.completedAt = task.isDone ? .now : nil
                }
            }
            Button { editor = .task(task) } label: {
                LabeledContent(task.title) {
                    Text(date, format: showDate ? .dateTime.day().month(.abbreviated) : .dateTime.hour().minute())
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(late ? Theme.expense : Theme.secondary)
                }.panelRow()
            }
        }
    }
}

struct EmptyRows: View {
    let done: Bool
    let message: String

    var body: some View {
        Group {
            if done {
                Label("Todo hecho", systemImage: "checkmark").foregroundStyle(Theme.income)
            } else {
                Text(message).foregroundStyle(Theme.secondary)
            }
        }
        .padding(.vertical, 6)
        .padding(.bottom, 5)
    }
}

struct TaskEditor: View {
    let task: DailyTask?
    @Environment(\.modelContext) private var context
    @State private var title: String
    @State private var date: Date
    @FocusState private var focused: Bool

    init(task: DailyTask?) {
        self.task = task
        _title = State(initialValue: task?.title ?? "")
        _date = State(initialValue: task?.scheduledAt ?? .now)
    }

    var body: some View {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        EntryForm(title: task == nil ? "Nueva tarea" : "Tarea",
                  changed: title != (task?.title ?? "") || date != (task?.scheduledAt ?? date),
                  valid: !name.isEmpty, remove: task.map { item in { context.delete(item) } }) {
            if let task {
                task.title = name
                task.scheduledAt = date
            } else {
                context.insert(DailyTask(title: name, scheduledAt: date))
            }
        } fields: {
            TextField("Título", text: $title, axis: .vertical)
                .font(.title2.weight(.semibold))
                .focused($focused)
                .padding(.vertical, Theme.gap)
                .onAppear { focused = task == nil }
            Panel {
                DatePicker("Fecha", selection: $date, displayedComponents: .date).panelRow()
                Divider()
                DatePicker("Hora", selection: $date, displayedComponents: .hourAndMinute).panelRow()
            }
            if task != nil {
                Button("Mover a mañana") {
                    let calendar = Calendar.current
                    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                                       to: calendar.startOfDay(for: .now)).day ?? 0
                    date = calendar.date(byAdding: .day, value: days + 1, to: date) ?? date
                }.foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
        }
    }
}
