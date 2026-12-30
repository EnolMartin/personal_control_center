import SwiftData
import SwiftUI

struct MovementEditor: View {
    private struct Draft: Equatable {
        var amount: String
        var concept: String
        var date: Date
        var withdrawal: Bool
        var fromSavings: Bool
        var business: Bool
    }

    let kind: MovementKind
    let entry: Movement?
    private let original: Draft
    @State private var draft: Draft
    @Environment(\.modelContext) private var context
    @FocusState private var focused: Bool
    @ScaledMetric private var amountSize = 42.0

    init(kind: MovementKind, entry: Movement?, business: Bool) {
        self.kind = kind
        self.entry = entry
        let amount = entry.map { (Decimal(abs($0.cents)) / 100).description.replacingOccurrences(of: ".", with: ",") }
        let initial = Draft(amount: amount ?? "", concept: entry?.concept ?? "", date: entry?.date ?? .now,
                            withdrawal: (entry?.cents ?? 0) < 0, fromSavings: entry?.fromSavings ?? false,
                            business: entry?.business ?? business)
        original = initial
        _draft = State(initialValue: initial)
    }

    var body: some View {
        let cents = Euros.parse(draft.amount)
        let isDestination = kind == .saving || kind == .investment
        let title = entry != nil || isDestination ? kind.rawValue : "Nuevo " + kind.rawValue.lowercased()
        EntryForm(title: title, changed: draft != original, valid: cents != nil,
                  remove: entry.map { item in { try commit(removing: item) } }) {
            try commit()
        } fields: {
            if isDestination {
                Picker("Operación", selection: $draft.withdrawal) {
                    Text("Aportar").tag(false)
                    Text("Retirar").tag(true)
                }.pickerStyle(.segmented)
            }
            HStack(spacing: 6) {
                TextField("0", text: $draft.amount)
                    .accessibilityLabel("Importe en euros")
                    .keyboardType(.decimalPad)
                    .focused($focused)
                    .multilineTextAlignment(.trailing)
                Text("€")
            }
            .font(.system(size: amountSize, weight: .semibold).monospacedDigit())
            .foregroundStyle(kind.color)
            .minimumScaleFactor(0.5)
            .padding(.vertical, Theme.gap)
            .onAppear { focused = entry == nil }
            if !draft.amount.isEmpty && cents == nil {
                Text("Introduce un importe positivo con hasta dos decimales, sin puntos de miles.")
                    .foregroundStyle(Theme.expense)
            }
            Panel {
                TextField("Concepto", text: $draft.concept).panelRow()
                Divider()
                DatePicker("Fecha", selection: $draft.date, displayedComponents: .date).panelRow()
                if kind == .investment && !draft.withdrawal {
                    Divider()
                    Picker("El dinero sale de", selection: $draft.fromSavings) {
                        Text("Cuenta").tag(false)
                        Text("Ahorro").tag(true)
                    }.pickerStyle(.menu).panelRow()
                }
                Divider()
                Picker("Ámbito", selection: $draft.business) {
                    Text("Personal").tag(false)
                    Text("Negocios").tag(true)
                }.pickerStyle(.segmented).panelRow()
            }
        }
    }

    private func commit(removing: Movement? = nil) throws {
        if let removing {
            context.delete(removing)
        } else {
            guard let amount = Euros.parse(draft.amount) else { throw EntryError(message: "Revisa el importe.") }
            let item = entry ?? Movement(kind: kind, cents: amount, concept: "", date: draft.date, business: draft.business)
            item.cents = draft.withdrawal ? -amount : amount
            item.date = draft.date
            item.business = draft.business
            item.concept = draft.concept.trimmingCharacters(in: .whitespacesAndNewlines)
            item.fromSavings = kind == .investment && draft.fromSavings && !draft.withdrawal
            if entry == nil { context.insert(item) }
        }
        let entries = try context.fetch(FetchDescriptor<Movement>()).filter { !$0.isDeleted }
        guard Movement.canSave(entries) else {
            throw EntryError(message: "Este cambio dejaría el ahorro en negativo. Revisa la fecha y el importe.")
        }
    }
}
