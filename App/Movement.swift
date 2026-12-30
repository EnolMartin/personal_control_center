import Foundation
import SwiftData

enum MovementKind: String, Codable, CaseIterable {
    case expense = "Gasto"
    case income = "Ingreso"
    case saving = "Ahorro"
    case investment = "Inversión"
}

@Model
final class Movement {
    var kind: MovementKind
    var cents: Int64
    var concept: String
    var date: Date
    var business: Bool
    var fromSavings: Bool
    var category: MoneyCategory?
    var project: Project?
    var goal: SavingsGoal?
    var notes = ""
    var rule: MonthlyRule?
    var occurrence: Date?

    init(kind: MovementKind, cents: Int64, concept: String, date: Date,
         business: Bool, fromSavings: Bool = false) {
        self.kind = kind
        self.cents = cents
        self.concept = concept
        self.date = date
        self.business = business
        self.fromSavings = fromSavings
    }

    var savingChange: Int64 {
        if kind == .saving { return cents }
        return kind == .investment && fromSavings ? -cents : 0
    }

    var name: String {
        if !concept.isEmpty { return concept }
        if fromSavings { return "De ahorro a inversión" }
        if cents < 0 { return kind == .saving ? "Retirada de ahorro" : "Retirada de inversión" }
        return category?.name ?? kind.rawValue
    }

    func matches(_ text: String, includeAmounts: Bool) -> Bool {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return true }
        let fields = [name, category?.name, project?.name, notes, goal?.name]
        if fields.compactMap({ $0 }).contains(where: { $0.localizedStandardContains(query) }) { return true }
        guard includeAmounts else { return false }
        let amount = query.filter { !$0.isWhitespace && !"−-+€".contains($0) }
        return Euros.parse(amount) == abs(cents) || (!amount.isEmpty && Euros.format(abs(cents)).contains(amount))
    }

    static func canSave(_ entries: [Movement]) -> Bool {
        [false, true].allSatisfy { scope in
            minimumSavings(entries, business: scope, since: .distantPast) >= 0
        }
    }

    func remove(in context: ModelContext, following: Bool) throws {
        if following { rule?.stop(from: self, in: context) }
        context.delete(self)
        try Self.validateSavings(in: context)
    }

    static func validateSavings(in context: ModelContext) throws {
        let movements = try context.fetch(FetchDescriptor<Movement>()).filter { !$0.isDeleted }
        if !canSave(movements) { throw InsufficientSavings() }
    }

    static func minimumSavings(_ entries: [Movement], business: Bool, since date: Date) -> Int64 {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        var changes: [Date: Int64] = [start: 0]
        for item in entries where item.business == business && item.savingChange != 0 {
            let day = max(start, calendar.startOfDay(for: item.date))
            changes[day, default: 0] += item.savingChange
        }
        var savings: Int64 = 0
        var minimum = Int64.max
        for (_, change) in changes.sorted(by: { $0.key < $1.key }) {
            savings += change
            minimum = min(minimum, savings)
        }
        return minimum
    }
}

struct InsufficientSavings: LocalizedError {
    var errorDescription: String? { "Este cambio dejaría el ahorro en negativo. Revisa la fecha y el importe." }
}

struct MonthlyTotals {
    var income: Int64 = 0
    var expenses: Int64 = 0
    var savings: Int64 = 0
    var investments: Int64 = 0
    var balance: Int64 { income - expenses }

    init(_ entries: [Movement]) {
        for entry in entries {
            switch entry.kind {
            case .income: income += entry.cents
            case .expense: expenses += entry.cents
            case .saving: savings += entry.cents
            case .investment:
                investments += entry.cents
                savings += entry.savingChange
            }
        }
    }
}

enum Euros {
    static func parse(_ input: String, allowZero: Bool = false) -> Int64? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let whole = Int64(parts[0]), whole < 1_000_000_000 else { return nil }
        var result = whole * 100
        if parts.count == 2 {
            guard parts[1].count <= 2, let fraction = Int64(parts[1]) else { return nil }
            result += parts[1].count == 1 ? fraction * 10 : fraction
        }
        return result > 0 || allowZero ? result : nil
    }

    static func input(_ cents: Int64) -> String {
        (Decimal(abs(cents)) / 100).description.replacingOccurrences(of: ".", with: ",")
    }

    static func format(_ cents: Int64) -> String {
        let whole = (cents.magnitude / 100).formatted(.number.locale(Locale(identifier: "de_DE")))
        let fraction = cents.magnitude % 100
        let decimals = fraction == 0 ? "" : String(format: ",%02d", Int(fraction))
        return (cents < 0 ? "−" : "") + whole + decimals + " €"
    }
}
