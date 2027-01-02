import SwiftData
import SwiftUI

struct TaskEditor: View {
    private struct Draft: Equatable {
        var title: String
        var date: Date?
        var hasTime: Bool
        var project: Project?
        var reminder: Bool
        var frequency: TaskFrequency?
        var notes: String

        init(_ task: DailyTask?) {
            title = task?.title ?? ""
            date = task == nil ? Calendar.current.startOfDay(for: .now) : task?.scheduledAt
            hasTime = task?.hasTime ?? false
            project = task?.project
            reminder = task?.reminderID != nil
            frequency = task?.frequency
            notes = task?.notes ?? ""
        }

        mutating func setDay(_ day: Date?) {
            date = day.map { DailyTask.combine(day: $0, time: hasTime ? date : nil) }
            if day == nil {
                hasTime = false
                reminder = false
                frequency = nil
            }
        }
    }

    private enum Field: String, Identifiable {
        case day = "Fecha", time = "Hora", project = "Nuevo proyecto"
        var id: String { rawValue }
    }

    let task: DailyTask?
    private let original: Draft
    @State private var draft: Draft
    @State private var more: Bool
    @State private var field: Field?
    @State private var selection = Date.now
    @State private var projectName = ""
    @State private var color = ProjectColor.blue
    @State private var permissionDenied = false
    @State private var requesting = false
    @FocusState private var focused: Bool
    @Query(sort: \Project.name) private var projects: [Project]
    @Environment(\.modelContext) private var context
    @Environment(CompletionStore.self) private var completion

    init(task: DailyTask?, project: Project? = nil) {
        self.task = task
        var initial = Draft(task)
        if task == nil { initial.project = project }
        original = initial
        _draft = State(initialValue: initial)
        _more = State(initialValue: task != nil)
    }

    private var name: String { draft.title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var tomorrow: Date { Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now }
    private var pastReminder: Bool {
        draft.reminder && task?.isDone != true && (draft.date ?? .distantPast) <= .now
    }

    var body: some View {
        EntryForm(title: task == nil ? "Nueva tarea" : "Tarea",
                  changed: draft != original, valid: !name.isEmpty && !pastReminder && !requesting,
                  remove: task.map { item in { context.delete(item) } },
                  onCommit: { completion.taskSaved($0 ? "Tarea eliminada" : "Tarea guardada") },
                  save: save) {
            TextField("Título", text: $draft.title, prompt: Text("Título").foregroundStyle(Theme.secondary),
                      axis: .vertical)
                .font(.title2.weight(.semibold))
                .focused($focused)
                .padding(.vertical, Theme.gap)
                .onAppear { focused = task == nil }
            Panel {
                dateMenu
                Divider()
                timeMenu
                Divider()
                projectMenu
            }
            if more {
                extraFields
            } else {
                Button("Más opciones") { more = true }
                    .foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
            if let task, !task.isDone {
                Button("Mover a mañana") { draft.setDay(tomorrow) }
                    .foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
        }
        .sheet(item: $field) { field in
            NavigationStack {
                if field == .project {
                    projectForm
                } else {
                    DatePicker(field.rawValue, selection: $selection,
                               displayedComponents: field == .day ? .date : .hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden()
                        .navigationTitle(field.rawValue)
                        .toolbar {
                            Button("Listo") {
                                if field == .day {
                                    draft.setDay(selection)
                                } else {
                                    draft.date = DailyTask.combine(day: draft.date ?? .now, time: selection)
                                    draft.hasTime = true
                                }
                                self.field = nil
                            }
                        }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .presentationDetents([.medium, .large])
        }
    }

    private var dateMenu: some View {
        Menu {
            Button("Hoy") { draft.setDay(.now) }
            Button("Mañana") { draft.setDay(tomorrow) }
            Button("Elegir fecha") {
                selection = draft.date ?? .now
                field = .day
            }
            Button("Sin fecha") { draft.setDay(nil) }
        } label: {
            LabeledContent("Fecha", value: dateLabel).panelRow()
        }
    }

    private var dateLabel: String {
        guard let day = draft.date else { return "Sin fecha" }
        if Calendar.current.isDateInToday(day) { return "Hoy" }
        if Calendar.current.isDateInTomorrow(day) { return "Mañana" }
        return day.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_ES")))
    }

    private var timeMenu: some View {
        Menu {
            Button("Elegir hora") {
                selection = draft.hasTime ? draft.date ?? .now : .now.addingTimeInterval(3600)
                field = .time
            }
            Button("Sin hora") {
                draft.hasTime = false
                draft.reminder = false
                draft.setDay(draft.date)
            }
        } label: {
            LabeledContent("Hora") {
                if draft.hasTime, let date = draft.date {
                    Text(date, format: .dateTime.hour().minute()).monospacedDigit()
                } else { Text("Sin hora") }
            }.panelRow()
        }
        .disabled(draft.date == nil)
    }

    private var projectMenu: some View {
        Menu {
            Button("Ninguno") { draft.project = nil }
            ForEach(projects.filter { !$0.archived }) { project in
                Button(project.name) { draft.project = project }
            }
            Button("Nuevo proyecto") {
                projectName = ""
                color = .blue
                field = .project
            }
        } label: {
            LabeledContent("Proyecto", value: draft.project?.name ?? "Ninguno").panelRow()
        }
    }

    private var projectForm: some View {
        let value = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
        let duplicate = projects.contains { $0.name.localizedCaseInsensitiveCompare(value) == .orderedSame }
        return Form {
            TextField("Nombre", text: $projectName)
            if duplicate { Text("Ya hay un proyecto con ese nombre.").foregroundStyle(Theme.expense) }
            Picker("Color", selection: $color) {
                ForEach(ProjectColor.allCases, id: \.self) { option in
                    Label(option.rawValue, systemImage: "circle.fill").foregroundStyle(option.tint).tag(option)
                }
            }
        }
        .navigationTitle("Nuevo proyecto")
        .toolbar {
            Button("Listo") {
                draft.project = Project(name: value, color: color)
                field = nil
            }.disabled(value.isEmpty || duplicate)
        }
    }

    private var extraFields: some View {
        Panel {
            Menu {
                Button("Ninguno") {
                    draft.reminder = false
                    permissionDenied = false
                }
                Button("A la hora") {
                    requesting = true
                    Task {
                        let allowed = (try? await TaskReminder.authorize()) == true
                        draft.reminder = allowed && draft.hasTime
                        permissionDenied = !allowed
                        requesting = false
                    }
                }
            } label: {
                LabeledContent("Recordatorio", value: draft.reminder ? "A la hora" : "Ninguno").panelRow()
            }
            .disabled(!draft.hasTime || requesting || task?.isDone == true)
            if permissionDenied {
                Text("Activa las notificaciones de la app en Ajustes.").foregroundStyle(Theme.expense)
            } else if pastReminder {
                Text("Elige una hora futura o quita el recordatorio.").foregroundStyle(Theme.expense)
            }
            Divider()
            Menu {
                Button("Nunca") { draft.frequency = nil }
                ForEach(TaskFrequency.allCases, id: \.self) { option in
                    Button(option.rawValue) { draft.frequency = option }
                }
            } label: {
                LabeledContent("Se repite", value: draft.frequency?.rawValue ?? "Nunca").panelRow()
            }
            .disabled(draft.date == nil)
            Divider()
            LabeledContent("Notas") {
                TextField("Opcional", text: $draft.notes, prompt: Text("Opcional").foregroundStyle(Theme.secondary),
                          axis: .vertical)
                    .multilineTextAlignment(.trailing)
            }.panelRow()
        }
    }

    private func save() throws {
        if pastReminder { throw EntryError(message: "Elige una hora futura o quita el recordatorio.") }
        let item = task ?? DailyTask(title: name, scheduledAt: draft.date)
        if let project = draft.project, project.modelContext == nil { context.insert(project) }
        if task == nil { context.insert(item) }
        item.title = name
        item.scheduledAt = draft.date
        item.hasTime = draft.hasTime
        item.project = draft.project
        item.notes = draft.notes
        item.reminderID = draft.reminder ? (item.reminderID ?? UUID()) : nil
        item.frequency = draft.frequency
        if original.date != draft.date || original.frequency != draft.frequency { item.monthlyDay = nil }
        if draft != original { item.generated = false }
    }
}
