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
        return fromSavings ? -cents : 0
    }

    static func canSave(_ entries: [Movement]) -> Bool {
        let calendar = Calendar.current
        let scopes = Dictionary(grouping: entries.filter { $0.savingChange != 0 }, by: \.business)
        for movements in scopes.values {
            var changes: [Date: Int64] = [:]
            for item in movements {
                changes[calendar.startOfDay(for: item.date), default: 0] += item.savingChange
            }
            var savings: Int64 = 0
            for (_, change) in changes.sorted(by: { $0.key < $1.key }) {
                savings += change
                if savings < 0 { return false }
            }
        }
        return true
    }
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
    static func parse(_ input: String) -> Int64? {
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
        return result > 0 ? result : nil
    }

    static func format(_ cents: Int64) -> String {
        let amount = Decimal(cents) / 100
        return amount.formatted(.currency(code: "EUR")
            .precision(.fractionLength(cents.isMultiple(of: 100) ? 0 : 2))
            .locale(Locale(identifier: "es_ES")))
    }
}
