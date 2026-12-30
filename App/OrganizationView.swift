import SwiftData
import SwiftUI

struct OrganizationView: View {
    let today: Date
    @Binding var editor: Editor?
    @State private var habits = false

    var body: some View {
        HStack(spacing: 28) {
            section("Tareas", isHabit: false)
            section("Hábitos", isHabit: true)
        }
        .padding(.leading, 4)
        if habits {
            HabitList(today: today, summary: false, editor: $editor)
            Button("Añadir hábito") { editor = .habit(nil) }
                .foregroundStyle(Theme.accent).frame(minHeight: 44)
        } else {
            TaskList(today: today, summary: false, editor: $editor)
        }
    }

    private func section(_ title: String, isHabit: Bool) -> some View {
        let active = habits == isHabit
        return Button(title) { habits = isHabit }
            .fontWeight(active ? .semibold : .regular)
            .foregroundStyle(active ? Theme.text : Theme.secondary)
            .frame(minHeight: 44)
            .overlay(alignment: .bottom) {
                if active { Capsule().fill(Theme.accent).frame(height: 2) }
            }
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct TaskList: View {
    let today: Date
    let summary: Bool
    @Binding var editor: Editor?
    @Query(sort: \DailyTask.title) private var tasks: [DailyTask]
    @State private var expanded = false
    @State private var showDone = false
    @State private var revealed: DailyTask?

    var body: some View {
        let agenda = TaskAgenda(tasks, today: today)
        if summary {
            let due = agenda.due
            Panel(title: "Tareas") {
                if due.isEmpty {
                    EmptyRows(done: agenda.finishedToday, message: "Sin tareas para hoy")
                }
                ForEach(due.prefix(expanded ? due.count : 4)) { row($0) }
                if due.count > 4 {
                    Button(expanded ? "Ver menos" : "Ver \(due.count - 4) más") { expanded.toggle() }
                        .foregroundStyle(Theme.accent).frame(minHeight: 44)
                }
            }
        } else {
            if tasks.allSatisfy(\.isDone) { Text("Sin tareas pendientes").foregroundStyle(Theme.secondary) }
            ForEach(TaskAgenda.Group.allCases, id: \.self) { group in
                let items = agenda[group]
                if !items.isEmpty {
                    if group == .completed {
                        Button(showDone ? "Ocultar completadas" : "Ver completadas") { showDone.toggle() }
                            .foregroundStyle(Theme.accent).frame(minHeight: 44)
                            .padding(.leading, Theme.inset)
                    }
                    if group != .completed || showDone {
                        Panel(title: group.rawValue) { ForEach(items) { row($0) } }
                    }
                }
            }
        }
    }

    private func row(_ task: DailyTask) -> some View {
        TaskRow(task: task, today: today, revealed: $revealed) {
            revealed = nil
            editor = .task(task)
        }
    }
}

private struct TaskRow: View {
    let task: DailyTask
    let today: Date
    @Binding var revealed: DailyTask?
    let edit: () -> Void
    @Environment(CompletionStore.self) private var completion
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var deleting = false

    private var late: Bool { !task.isDone && (task.scheduledAt ?? .distantFuture) < today }

    private var detail: String {
        guard let date = task.scheduledAt else { return "" }
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let locale = Locale(identifier: "es_ES")
        let day = date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        let time = date.formatted(.dateTime.hour().minute().locale(locale))
        if late { return day }
        if task.isDone || (date >= tomorrow && !calendar.isDate(date, inSameDayAs: tomorrow)) {
            return task.hasTime ? "\(day) · \(time)" : day
        }
        return task.hasTime ? time : ""
    }

    private var spokenLabel: String {
        var parts = [task.title]
        if let project = task.project { parts.append(project.name) }
        if let date = task.scheduledAt {
            let locale = Locale(identifier: "es_ES")
            parts.append(date.formatted(.dateTime.day().month(.wide).locale(locale)))
            if task.hasTime { parts.append(date.formatted(.dateTime.hour().minute().locale(locale))) }
        } else {
            parts.append("Sin fecha")
        }
        if late { parts.append("Atrasada") }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        let shown = revealed == task
        HStack(spacing: 0) {
            CheckButton(title: task.title, done: task.isDone, color: task.project?.color.tint ?? Theme.accent,
                        action: toggle)
            Button(action: edit) {
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title)
                        if let project = task.project {
                            Text(project.name).font(.footnote).foregroundStyle(project.color.tint)
                        }
                    }
                    if !size.isAccessibilitySize { Spacer(minLength: 4) }
                    if !detail.isEmpty {
                        Text(detail).font(.subheadline.monospacedDigit())
                            .foregroundStyle(late ? Theme.expense : Theme.secondary)
                    }
                }
                .padding(.vertical, 4).panelRow()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spokenLabel)
        .accessibilityValue(task.isDone ? "Completada" : "Pendiente")
        .accessibilityAction { edit() }
        .accessibilityAction(named: task.isDone ? "Desmarcar" : "Completar", toggle)
        .accessibilityActions {
            if !task.isDone { Button("Mover a mañana") { move() } }
            Button("Eliminar") { deleting = true }
        }
        .opacity(shown ? 0 : 1)
        .allowsHitTesting(!shown)
        .accessibilityHidden(shown)
        .overlay {
            if shown {
                HStack {
                    Button { revealed = nil } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.accessibilityLabel("Cerrar")
                    Spacer()
                    if !task.isDone {
                        Button("Mañana") { move() }.foregroundStyle(Theme.accent).frame(minHeight: 44)
                    }
                    Button("Eliminar") { deleting = true }.foregroundStyle(Theme.expense).frame(minHeight: 44)
                }
                .transition(.move(edge: .trailing))
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 28).onEnded { value in
            let distance = value.translation.width
            guard abs(distance) > 48, abs(distance) > abs(value.translation.height) * 2 else { return }
            if distance > 0 && !shown { toggle() }
            else { revealed = distance < 0 ? task : nil }
        })
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: shown)
        .confirmationDialog("¿Eliminar esta tarea?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                revealed = nil
                context.delete(task)
                save("Tarea eliminada")
            }
        }
    }

    private func toggle() {
        revealed = nil
        completion.change(task, message: "Tarea completada", undoable: !task.isDone) {
            task.toggle(in: context)
        }
    }

    private func move() {
        revealed = nil
        task.moveToTomorrow()
        save("Tarea movida a mañana")
    }

    private func save(_ message: String) {
        do {
            try context.save()
            completion.taskSaved(message)
        } catch {
            context.rollback()
            completion.failed = true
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
