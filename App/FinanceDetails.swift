import SwiftData
import SwiftUI

struct CategoryPicker: View {
    let income: Bool
    let backTitle: String
    @Binding var selected: MoneyCategory?
    @Query(sort: \MoneyCategory.position) private var categories: [MoneyCategory]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var adding = false
    @State private var name = ""
    @State private var failed = false

    var body: some View {
        let options = categories.filter { $0.income == income }
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gap) {
                Button { dismiss() } label: {
                    Label(backTitle, systemImage: "chevron.left").foregroundStyle(Theme.accent).frame(minHeight: 44)
                }
                Text("Categoría").pageTitle()
                Panel {
                    ForEach(options) { category in
                        if category != options.first { Divider() }
                        Button {
                            selected = selected == category ? nil : category
                            dismiss()
                        } label: {
                            HStack {
                                Text(category.name)
                                Spacer()
                                if selected == category {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }.panelRow()
                        }.accessibilityAddTraits(selected == category ? .isSelected : [])
                    }
                }
                Button("Nueva categoría") { adding = true }
                    .foregroundStyle(Theme.accent).padding(.leading, Theme.inset).frame(minHeight: 44)
            }.padding(.horizontal, Theme.margin)
        }
        .background(Theme.background.ignoresSafeArea())
        .alert("Nueva categoría", isPresented: $adding) {
            TextField("Nombre", text: $name)
            Button("Cancelar", role: .cancel) {}
            Button("Crear") {
                if let existing = options.first(where: { $0.name.localizedCaseInsensitiveCompare(value) == .orderedSame }) {
                    selected = existing
                } else {
                    let category = MoneyCategory(value, income: income, position: (options.last?.position ?? -1) + 1)
                    context.insert(category)
                    do { try context.save() }
                    catch { context.rollback(); failed = true; return }
                    selected = category
                }
                dismiss()
            }.disabled(value.isEmpty)
        }
        .alert("No se pudo guardar la categoría", isPresented: $failed) { Button("Aceptar") {} }
    }
}

struct SavingsView: View {
    let entries: [Movement]
    let business: Bool
    @Binding var editor: Editor?
    @Query(sort: \SavingsGoal.name) private var goals: [SavingsGoal]
    @State private var editing: SavingsGoal?
    @State private var showForm = false
    @AppStorage("hideAmounts") private var hidden = false

    var body: some View {
        let scoped = goals.filter { $0.business == business }
        Text("Ahorro").pageTitle()
        FinanceTotal(title: "Total ahorrado", amount: MonthlyTotals(entries).savings, color: Theme.saving)
        if !scoped.isEmpty {
            Panel {
                ForEach(scoped) { goal in
                    let saved = entries.filter { $0.goal == goal }.reduce(Int64.zero) { $0 + $1.savingChange }
                    Button {
                        editing = goal
                        showForm = true
                    } label: {
                        VStack(spacing: 10) {
                            LabeledContent(goal.name) {
                                Text(hidden ? "•••• €" : "\(Euros.format(saved)) de \(Euros.format(goal.target))")
                                    .foregroundStyle(Theme.secondary).font(.subheadline).monospacedDigit()
                            }
                            if !hidden {
                                ProgressView(value: Double(min(max(0, saved), goal.target)), total: Double(goal.target))
                                    .tint(Theme.saving)
                            }
                        }.padding(.vertical, 12).panelRow()
                    }
                }
            }
        }
        Button("Añadir objetivo") {
            editing = nil
            showForm = true
        }
        .foregroundStyle(Theme.accent).padding(.leading, Theme.inset).frame(minHeight: 44)
        .fullScreenCover(isPresented: $showForm) {
            GoalEditor(goal: editing, business: business)
        }
        if entries.isEmpty { Text("Sin movimientos de ahorro").foregroundStyle(Theme.secondary) }
        Transactions(items: entries, editor: $editor, savings: true)
    }
}

private struct GoalEditor: View {
    let goal: SavingsGoal?
    let business: Bool
    @Environment(\.modelContext) private var context
    @State private var name: String
    @State private var target: String
    @State private var deadline: Date?
    @Query private var goals: [SavingsGoal]

    init(goal: SavingsGoal?, business: Bool) {
        self.goal = goal
        self.business = business
        _name = State(initialValue: goal?.name ?? "")
        _target = State(initialValue: goal.map { Euros.input($0.target) } ?? "")
        _deadline = State(initialValue: goal?.deadline)
    }

    var body: some View {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cents = Euros.parse(target)
        let duplicate = goals.contains {
            $0 != goal && $0.business == business && $0.name.localizedCaseInsensitiveCompare(value) == .orderedSame
        }
        let changed = name != (goal?.name ?? "") || cents != goal?.target || deadline != goal?.deadline
        EntryForm(title: "Objetivo", changed: changed, valid: !duplicate && !value.isEmpty && cents != nil,
                  remove: goal.map { item in { context.delete(item) } }) {
            guard let cents else { throw EntryError(message: "Revisa el importe.") }
            let item = goal ?? SavingsGoal(name: value, target: cents, business: business)
            item.name = value
            item.target = cents
            item.deadline = deadline
            if goal == nil { context.insert(item) }
        } fields: {
            TextField("Nombre", text: $name).font(.title2.weight(.semibold))
            if duplicate { Text("Ya hay un objetivo con ese nombre.").foregroundStyle(Theme.expense) }
            Panel {
                LabeledContent("Objetivo") {
                    TextField("0", text: $target).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    Text("€")
                }.panelRow()
                Divider()
                Toggle("Fecha límite", isOn: Binding(get: { deadline != nil }, set: { deadline = $0 ? .now : nil }))
                    .panelRow()
                if let binding = Binding($deadline) {
                    DatePicker("Fecha", selection: binding, displayedComponents: .date).panelRow()
                }
            }
            if !target.isEmpty && cents == nil { Text("Revisa el importe.").foregroundStyle(Theme.expense) }
        }
    }
}

struct InvestmentsView: View {
    let entries: [Movement]
    let business: Bool
    @Binding var editor: Editor?
    @Query private var values: [InvestmentValue]
    @Environment(\.modelContext) private var context
    @AppStorage("hideAmounts") private var hidden = false
    @State private var name = ""
    @State private var amount = ""
    @State private var updating = false
    @State private var failed = false

    var body: some View {
        let groups = Dictionary(grouping: entries, by: \.concept)
        Text("Inversión").pageTitle()
        FinanceTotal(title: "Capital aportado", amount: MonthlyTotals(entries).investments, color: Theme.investment)
        if groups.isEmpty {
            Text("Sin inversiones").foregroundStyle(Theme.secondary)
        } else {
            Panel {
                ForEach(groups.keys.sorted(), id: \.self) { key in
                    investment(key, items: groups[key] ?? [])
                }
            }
        }
        Transactions(items: entries, editor: $editor)
            .alert(name.isEmpty ? "Inversión" : name, isPresented: $updating) {
                TextField("Valor actual en euros", text: $amount).keyboardType(.decimalPad)
                Button("Cancelar", role: .cancel) {}
                Button("Guardar") { save() }.disabled(!amount.isEmpty && Euros.parse(amount, allowZero: true) == nil)
            } message: { Text("Valor actual en euros. Déjalo vacío para quitarlo.") }
            .alert("No se pudo guardar el valor", isPresented: $failed) { Button("Aceptar") {} }
    }

    private func valuation(_ key: String) -> InvestmentValue? {
        values.first { $0.business == business && $0.name == key }
    }

    private func investment(_ key: String, items: [Movement]) -> some View {
        let current = valuation(key)
        let rate = current?.percentage(for: items)
        return Button {
            name = key
            amount = current.map { Euros.input($0.cents) } ?? ""
            updating = true
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(key.isEmpty ? "Inversión" : key)
                    if !hidden {
                        if let current, rate != nil {
                            Text("Valor actual \(Euros.format(current.cents))").foregroundStyle(Theme.secondary).font(.footnote)
                        } else {
                            Text(current == nil ? "Añadir valor actual" : "Actualizar valor")
                                .font(.footnote).foregroundStyle(Theme.secondary)
                        }
                    }
                }
                Spacer()
                if !hidden, let rate {
                    Text(rate, format: .percent.precision(.fractionLength(1)).sign(strategy: .always()))
                        .foregroundStyle(rate < 0 ? Theme.expense : Theme.income).monospacedDigit()
                }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.secondary)
            }.padding(.vertical, 6).panelRow()
        }
    }

    private func save() {
        let current = valuation(name)
        if amount.isEmpty {
            if let current { context.delete(current) }
        } else if let cents = Euros.parse(amount, allowZero: true) {
            let item = current ?? InvestmentValue(name: name, business: business, cents: cents)
            item.date = .now
            item.cents = cents
            if current == nil { context.insert(item) }
        }
        do { try context.save() } catch { context.rollback(); failed = true }
    }
}

private struct FinanceTotal: View {
    let title: String
    let amount: Int64
    let color: Color
    @AppStorage("hideAmounts") private var hidden = false

    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).foregroundStyle(Theme.secondary).font(.subheadline)
                Text(hidden ? "•••• €" : Euros.format(amount))
                    .font(.title.weight(.semibold).monospacedDigit()).foregroundStyle(color)
            }.padding(.vertical, 12)
        }
    }
}
