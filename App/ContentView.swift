import SwiftData
import SwiftUI

enum SectionTab: String, CaseIterable {
    case today = "Hoy"
    case finance = "Finanzas"
    case organization = "Organización"
    case notes = "Notas"

    var icon: String {
        switch self {
        case .today: "calendar"
        case .finance: "eurosign"
        case .organization: "list.bullet"
        case .notes: "square.and.pencil"
        }
    }
}

enum Editor: Identifiable {
    case task(DailyTask?)
    case movement(MovementKind, Movement?)
    case note(Note?)
    case habit(Habit?)
    case project(Project?)
    case goal(PersonalGoal?, Project?)

    var id: String {
        switch self {
        case .task: "Tarea"
        case .movement(let kind, _): kind.rawValue
        case .note: "Nota"
        case .habit: "Hábito"
        case .project: "Proyecto"
        case .goal: "Meta"
        }
    }
}

struct ContentView: View {
    @State private var tab = SectionTab.today
    @State private var adding = false
    @State private var pendingEditor: Editor?
    @State private var editor: Editor?
    @State private var settings = false
    @State private var business = false
    @State private var financePage = FinancePage.overview
    @State private var financeMonth = Date.now
    @State private var organization = OrganizationPage.section(.tasks)
    @State private var completion = CompletionStore()
    @Query(filter: #Predicate<DailyTask> { !$0.isDone && $0.reminderID != nil })
    private var scheduledTasks: [DailyTask]
    @Query private var habits: [Habit]
    @State private var reminderFailed = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    @State private var recurringError: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("appearance") private var appearance = "Sistema"

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let today = Calendar.current.startOfDay(for: timeline.date)
            let reminders = scheduledTasks.compactMap(TaskReminder.init) + habits.flatMap { $0.reminders(from: timeline.date) }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gap) {
                    switch tab {
                    case .today:
                        header(today)
                        TaskList(today: today, summary: true, editor: $editor)
                        HabitList(today: today, summary: true) { habit in
                            organization = .habit(habit)
                            tab = .organization
                        }
                        Button {
                            business = false
                            financeMonth = .now
                            tab = .finance
                        } label: {
                            FinanceSummary(today: today)
                        }
                    case .finance:
                        FinanceView(business: $business, editor: $editor, page: $financePage, month: $financeMonth)
                    case .organization:
                        OrganizationView(today: today, page: $organization, editor: $editor)
                    case .notes:
                        NotesView(editor: $editor)
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.gap)
            }
            .id(tab)
            .id(financePage)
            .id(organization)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 6) {
                    if let message = completion.message {
                        HStack {
                            Text(message)
                            Spacer()
                            if completion.canUndo {
                                Button("Deshacer") { completion.undo() }
                                    .fontWeight(.semibold).foregroundStyle(Theme.accent)
                                    .frame(minHeight: 44)
                            }
                        }
                        .frame(minHeight: 44)
                        .padding(.horizontal, Theme.inset)
                        .background(Theme.control, in: RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal, Theme.margin)
                        .task(id: completion.changeID) {
                            do { try await Task.sleep(for: .seconds(5)) } catch { return }
                            completion.clear()
                        }
                    }
                    if financePage != .search { BottomBar(tab: $tab) { adding = true } }
                }
            }
            .task(id: today) { postMonthlyMovements() }
            .task(id: reminders) {
                do { try await TaskReminder.refresh(reminders) }
                catch { if !Task.isCancelled { reminderFailed = true } }
            }
        }
        .onChange(of: tab) { _, selected in
            financePage = .overview
            if selected != .organization { organization = .section(.tasks) }
        }
        .background(Theme.background.ignoresSafeArea())
        .onChange(of: phase) { _, value in
            if value == .active { postMonthlyMovements() }
        }
        .alert("Movimientos mensuales", isPresented: Binding(
            get: { recurringError != nil }, set: { if !$0 { recurringError = nil } }
        )) {
            Button("Aceptar", role: .cancel) {}
        } message: { Text(recurringError ?? "") }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: completion.changeID)
        .sensoryFeedback(.success, trigger: completion.changeID)
        .onChange(of: editor?.id) { _, id in if id != nil { completion.clear() } }
        .alert("No se pudieron actualizar los recordatorios", isPresented: $reminderFailed) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text("Tus datos siguen guardados. Revisa las notificaciones en Ajustes.")
        }
        .alert("No se pudo guardar el cambio", isPresented: $completion.failed) {
            Button("Aceptar", role: .cancel) {}
        }
        .sheet(isPresented: $adding, onDismiss: {
            editor = pendingEditor
            pendingEditor = nil
        }) {
            AddMenu { choice in
                pendingEditor = choice
                adding = false
            }
        }
        .sheet(isPresented: $settings) {
            NavigationStack {
                Form {
                    Picker("Apariencia", selection: $appearance) {
                        ForEach(["Sistema", "Claro", "Oscuro"], id: \.self) { Text($0) }
                    }
                    PrivacyToggle()
                }
                .navigationTitle("Ajustes")
                .toolbar { Button("Listo") { settings = false } }
            }
        }
        .fullScreenCover(item: $editor) { choice in
            switch choice {
            case .task(let task): TaskEditor(task: task, project: organization.activeProject)
            case .movement(let kind, let entry):
                MovementEditor(kind: kind, entry: entry, business: tab == .finance && business,
                               project: organization.activeProject)
            case .note(let note): NoteEditor(note: note, project: organization.activeProject)
            case .habit(let habit):
                HabitEditor(habit: habit) { organization = .section(.habits) }
            case .project(let project):
                ProjectEditor(project: project) { organization = .section(.projects) }
            case .goal(let goal, let project):
                PersonalGoalEditor(goal: goal, project: project) {
                    organization = project.map(OrganizationPage.project) ?? .section(.goals)
                }
            }
        }
        .environment(completion)
        .font(.callout)
        .buttonStyle(.plain)
        .foregroundStyle(Theme.text)
        .tint(Theme.accent)
        .preferredColorScheme(appearance == "Sistema" ? nil : appearance == "Claro" ? .light : .dark)
    }

    private func postMonthlyMovements() {
        do {
            let complete = try MonthlyRule.postDue(in: context)
            if context.hasChanges { try context.save() }
            if !complete {
                recurringError = "Hay una retirada o un traspaso pendiente por falta de ahorro."
            }
        } catch {
            context.rollback()
            recurringError = "No se pudieron registrar los movimientos mensuales. Vuelve a abrir la app."
        }
    }

    private func header(_ today: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Hoy").pageTitle()
                Spacer()
                Button { settings = true } label: {
                    Image(systemName: "gearshape").font(.title3)
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Ajustes")
                .padding(.trailing, -6)
                .padding(.vertical, -6)
            }
            let date = today.formatted(.dateTime.weekday(.wide).day().month(.wide)
                .locale(Locale(identifier: "es_ES")))
            Text(date.prefix(1).uppercased() + date.dropFirst())
                .foregroundStyle(Theme.secondary)
                .padding(.leading, 4)
        }
        .padding(.bottom, 10)
    }
}

private struct BottomBar: View {
    @Binding var tab: SectionTab
    let add: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(SectionTab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        VStack(spacing: 4) {
                            Image(systemName: item.icon).font(.system(size: 19))
                            if !size.isAccessibilitySize {
                                Text(item.rawValue)
                                    .font(.caption2.weight(.medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                        }
                        .padding(.horizontal, 2)
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: Theme.bar)
                        .foregroundStyle(item == tab ? Theme.accent : Theme.secondary)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(item.rawValue)
                    .accessibilityAddTraits(item == tab ? .isSelected : [])
                }
            }
            .padding(.horizontal, 5)
            .background(Theme.control, in: Capsule())
            Button(action: add) {
                Image(systemName: "plus").font(.title2)
                    .frame(width: Theme.bar, height: Theme.bar)
                    .foregroundStyle(Theme.onAccent)
                    .background(Theme.accent, in: Circle())
            }
            .accessibilityLabel("Añadir")
        }
        .padding(.horizontal, Theme.inset)
        .padding(.vertical, 8)
        .background(Theme.background)
    }
}

private struct PrivacyToggle: View {
    @AppStorage("hideAmounts") private var hidden = false
    var body: some View { Toggle("Ocultar importes", isOn: $hidden) }
}
