import SwiftData
import SwiftUI

struct MovementEditor: View {
    private struct Draft: Equatable {
        var amount = ""
        var concept = ""
        var date = Date.now
        var withdrawal = false
        var fromSavings = false
        var business: Bool
        var category: MoneyCategory?
        var goal: SavingsGoal?
        var project: Project?
        var monthly = false
        var notes = ""

        init(_ entry: Movement?, business: Bool) {
            self.business = entry?.business ?? business
            guard let entry else { return }
            amount = Euros.input(entry.cents)
            concept = entry.concept
            date = entry.date
            withdrawal = entry.cents < 0
            fromSavings = entry.fromSavings
            category = entry.category
            goal = entry.goal
            project = entry.project
            monthly = entry.rule != nil
            notes = entry.notes
        }
    }

    let kind: MovementKind
    let entry: Movement?
    private let original: Draft
    @State private var draft: Draft
    @State private var more: Bool
    @State private var choosingDay = false
    @State private var day = Date.now
    @State private var choosingCategory = false
    @Environment(\.modelContext) private var context
    @Environment(CompletionStore.self) private var completion
    @AppStorage("hideAmounts") private var hidden = false
    @Query(sort: \Project.name) private var projects: [Project]
    @Query(sort: \SavingsGoal.name) private var goals: [SavingsGoal]
    @Query private var entries: [Movement]
    @FocusState private var focused: Bool
    @ScaledMetric private var amountSize = 42.0

    init(kind: MovementKind, entry: Movement?, business: Bool, project: Project? = nil) {
        self.kind = kind
        self.entry = entry
        var initial = Draft(entry, business: business)
        if entry == nil { initial.project = project }
        original = initial
        _draft = State(initialValue: initial)
        _more = State(initialValue: entry != nil)
    }

    private var destination: Bool { kind == .saving || kind == .investment }
    private var title: String {
        entry != nil || destination ? kind.rawValue : "Nuevo " + kind.rawValue.lowercased()
    }

    private var problem: String? {
        guard let amount = Euros.parse(draft.amount) else {
            return draft.amount.isEmpty ? nil : "Escribe un importe positivo con hasta dos decimales, sin separar los miles."
        }
        let usesSavings = kind == .saving && draft.withdrawal ||
            kind == .investment && !draft.withdrawal && draft.fromSavings
        if usesSavings {
            let limit = Movement.minimumSavings(entries.filter { $0 != entry }, business: draft.business, since: draft.date)
            if amount > limit && entry?.rule == nil {
                return hidden ? "El ahorro es insuficiente." :
                    "Puedes usar hasta \(Euros.format(max(0, limit))) de ahorro en esa fecha."
            }
        }
        return nil
    }

    var body: some View {
        let issue = problem
        let series = entry?.rule != nil
        EntryForm(title: title, changed: draft != original, valid: !draft.amount.isEmpty && issue == nil,
                  remove: entry.map { item in { try item.remove(in: context, following: false) } },
                  onCommit: { completion.taskSaved($0 ? "Movimiento eliminado" : "Movimiento guardado") },
                  saveFollowing: series ? { try save(following: true) } : nil,
                  removeFollowing: series ? { try entry?.remove(in: context, following: true) } : nil) {
            try save(following: false)
        } fields: {
            if destination {
                HStack(spacing: 24) {
                    FinanceTab("Aportar", active: !draft.withdrawal) { draft.withdrawal = false }
                    FinanceTab("Retirar", active: draft.withdrawal) { draft.withdrawal = true }
                }
            }
            amountField
            if let issue { Text(issue).foregroundStyle(Theme.expense) }
            Panel {
                conceptField
                Divider()
                if kind == .expense || kind == .income {
                    Button { choosingCategory = true } label: {
                        LabeledContent("Categoría", value: draft.category?.name ?? "Opcional").panelRow()
                    }
                    Divider()
                } else if kind == .saving {
                    Menu {
                        Button("Ninguno") { draft.goal = nil }
                        ForEach(goals.filter { $0.business == draft.business }) { goal in
                            Button(goal.name) { draft.goal = goal }
                        }
                    } label: {
                        LabeledContent("Objetivo", value: draft.goal?.name ?? "Opcional").panelRow()
                    }
                    Divider()
                } else if !draft.withdrawal {
                    Menu {
                        Button("Cuenta") { draft.fromSavings = false }
                        Button("Ahorro") { draft.fromSavings = true }
                    } label: {
                        LabeledContent("El dinero sale de", value: draft.fromSavings ? "Ahorro" : "Cuenta").panelRow()
                    }
                    Divider()
                }
                dateMenu
            }
            if more {
                extraFields
            } else {
                Button("Más opciones") { focused = false; more = true }
                    .foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
        }
        .onChange(of: draft.business) { _, _ in draft.goal = nil }
        .fullScreenCover(isPresented: $choosingCategory) {
            CategoryPicker(income: kind == .income, backTitle: title, selected: $draft.category)
        }
        .sheet(isPresented: $choosingDay) {
            NavigationStack {
                DatePicker("Fecha", selection: $day, in: ...Date.now, displayedComponents: .date)
                    .datePickerStyle(.wheel).labelsHidden()
                    .navigationTitle("Fecha").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        Button("Listo") {
                            draft.date = day
                            choosingDay = false
                        }
                    }
            }.presentationDetents([.medium, .large])
        }
    }

    private var amountField: some View {
        HStack(spacing: 7) {
            Text(draft.amount.isEmpty ? "0" : draft.amount)
                .lineLimit(1).hidden()
                .overlay {
                    TextField("Importe", text: $draft.amount, prompt: Text("0").foregroundStyle(Theme.text))
                        .keyboardType(.decimalPad).focused($focused)
                        .accessibilityLabel("Importe en euros")
                        .multilineTextAlignment(.center)
                }
            Text("€").accessibilityHidden(true)
        }
        .font(.system(size: amountSize, weight: .semibold).monospacedDigit())
        .foregroundStyle(draft.amount.isEmpty ? Theme.text : kind.color)
        .minimumScaleFactor(0.5)
        .padding(.vertical, destination ? 4 : Theme.gap)
        .frame(maxWidth: .infinity, minHeight: 50)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .onAppear { focused = entry == nil }
    }

    private var conceptField: some View {
        let names = Set(entries.filter { $0.kind == .investment && $0.business == draft.business && !$0.concept.isEmpty }
            .map(\.concept))
        return LabeledContent(kind == .investment ? "Nombre" : "Concepto") {
            TextField("Opcional", text: $draft.concept).multilineTextAlignment(.trailing)
            if kind == .investment && !names.isEmpty {
                Menu {
                    ForEach(names.sorted(), id: \.self) { name in Button(name) { draft.concept = name } }
                } label: {
                    Image(systemName: "chevron.down").frame(width: 44, height: 44)
                }.accessibilityLabel("Elegir inversión")
            }
        }.panelRow()
    }

    private var dateMenu: some View {
        let calendar = Calendar.current
        let label = calendar.isDateInToday(draft.date) ? "Hoy" : calendar.isDateInYesterday(draft.date) ?
            "Ayer" : draft.date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_ES")))
        return Menu {
            Button("Hoy") { draft.date = .now }
            Button("Ayer") { draft.date = calendar.date(byAdding: .day, value: -1, to: .now) ?? .now }
            Button("Elegir fecha") {
                day = min(draft.date, .now)
                choosingDay = true
            }
        } label: { LabeledContent("Fecha", value: label).panelRow() }
    }

    private var extraFields: some View {
        Panel {
            Menu {
                Button("Personal") { draft.business = false }
                Button("Negocios") { draft.business = true }
            } label: { LabeledContent("Ámbito", value: draft.business ? "Negocios" : "Personal").panelRow() }
            Divider()
            Menu {
                Button("Ninguno") { draft.project = nil }
                ForEach(projects.filter { !$0.archived }) { project in Button(project.name) { draft.project = project } }
            } label: { LabeledContent("Proyecto", value: draft.project?.name ?? "Ninguno").panelRow() }
            Divider()
            Menu {
                Button("Nunca") { draft.monthly = false }
                Button("Cada mes") { draft.monthly = true }
            } label: { LabeledContent("Se repite", value: draft.monthly ? "Cada mes" : "Nunca").panelRow() }
            Divider()
            LabeledContent("Notas") {
                TextField("Opcional", text: $draft.notes, axis: .vertical).multilineTextAlignment(.trailing)
            }.panelRow()
        }
    }

    private func save(following: Bool) throws {
        guard let amount = Euros.parse(draft.amount) else { throw EntryError(message: "Revisa el importe.") }
        let item = entry ?? Movement(kind: kind, cents: amount, concept: "", date: draft.date, business: draft.business)
        let preferredDay = draft.date == original.date ? item.rule?.preferredDay : nil
        if following { item.rule?.stop(from: item, in: context) }
        if entry == nil { context.insert(item) }
        item.cents = draft.withdrawal ? -amount : amount
        item.date = draft.date
        item.business = draft.business
        item.concept = draft.concept.trimmingCharacters(in: .whitespacesAndNewlines)
        item.fromSavings = kind == .investment && draft.fromSavings && !draft.withdrawal
        item.notes = draft.notes
        item.project = draft.project
        item.goal = draft.goal
        item.category = draft.category
        if draft.monthly && item.rule == nil {
            let rule = MonthlyRule.start(item, in: context, preferredDay: preferredDay)
            guard try MonthlyRule.postDue(in: context, only: rule) else {
                throw EntryError(message: "El ahorro no cubre todas las mensualidades. Revisa la fecha y el importe.")
            }
        }
        try Movement.validateSavings(in: context)
    }
}
