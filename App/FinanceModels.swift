import Foundation
import SwiftData

@Model
final class MoneyCategory {
    var name: String
    var income: Bool
    var position: Int

    init(_ name: String, income: Bool, position: Int) {
        self.name = name
        self.income = income
        self.position = position
    }

    static func seedIfNeeded(in context: ModelContext) throws {
        guard try context.fetchCount(FetchDescriptor<MoneyCategory>()) == 0 else { return }
        let expenses = ["Alimentación", "Transporte", "Gimnasio", "Ropa", "Ocio", "Suscripciones",
                        "Cuidado personal", "Tecnología", "Negocios", "Formación", "Otros"]
        let income = ["Nómina", "Clientes", "Ventas", "Otros"]
        for (isIncome, names) in [(false, expenses), (true, income)] {
            for (index, name) in names.enumerated() {
                context.insert(MoneyCategory(name, income: isIncome, position: index))
            }
        }
        try context.save()
    }
}

@Model
final class SavingsGoal {
    var name: String
    var target: Int64
    var deadline: Date?
    var business: Bool

    init(name: String, target: Int64, business: Bool) {
        self.name = name
        self.target = target
        self.business = business
    }
}

@Model
final class InvestmentValue {
    var name: String
    var business: Bool
    var cents: Int64
    var date: Date

    init(name: String, business: Bool, cents: Int64, date: Date = .now) {
        self.name = name
        self.business = business
        self.cents = cents
        self.date = date
    }

    func percentage(for entries: [Movement]) -> Double? {
        var contributed: Int64 = 0
        var withdrawn: Int64 = 0
        for item in entries where item.business == business && item.kind == .investment && item.concept == name {
            guard item.date <= date else { return nil }
            if item.cents > 0 { contributed += item.cents } else { withdrawn -= item.cents }
        }
        guard contributed > 0 else { return nil }
        return Double(cents + withdrawn - contributed) / Double(contributed)
    }
}

// La serie conserva sus propios datos aunque se borre una sola mensualidad.
@Model
final class MonthlyRule {
    var anchor: Date
    var preferredDay: Int?
    var nextIndex = 1
    var kind: MovementKind
    var cents: Int64
    var concept: String
    var business: Bool
    var fromSavings: Bool
    var category: MoneyCategory?
    var project: Project?
    var goal: SavingsGoal?
    var notes: String
    @Relationship(deleteRule: .nullify, inverse: \Movement.rule)
    var occurrences: [Movement] = []

    init(startingWith item: Movement) {
        anchor = item.date
        kind = item.kind
        cents = item.cents
        concept = item.concept
        business = item.business
        fromSavings = item.fromSavings
        category = item.category
        project = item.project
        goal = item.goal
        notes = item.notes
    }

    @discardableResult
    static func start(_ item: Movement, in context: ModelContext, preferredDay: Int? = nil) -> MonthlyRule {
        let rule = MonthlyRule(startingWith: item)
        rule.preferredDay = preferredDay ?? Calendar.current.component(.day, from: item.date)
        context.insert(rule)
        item.rule = rule
        item.occurrence = item.date
        return rule
    }

    func stop(from item: Movement, in context: ModelContext) {
        let first = item.occurrence ?? item.date
        for other in occurrences {
            other.rule = nil
            let date = other.occurrence ?? other.date
            other.occurrence = nil
            if other != item && date >= first { context.delete(other) }
        }
        context.delete(self)
    }

    private func post(on date: Date, in context: ModelContext) -> Movement {
        let item = Movement(kind: kind, cents: cents, concept: concept, date: date,
                            business: business, fromSavings: fromSavings)
        context.insert(item)
        item.project = project
        item.category = category
        item.goal = goal
        item.notes = notes
        item.rule = self
        item.occurrence = date
        nextIndex += 1
        return item
    }

    // Siempre se calcula desde la fecha original para recuperar el día 31 tras febrero.
    static func postDue(in context: ModelContext, only rule: MonthlyRule? = nil, today: Date = .now,
                        calendar: Calendar = .current) throws -> Bool {
        let rules = try rule.map { [$0] } ?? context.fetch(FetchDescriptor<MonthlyRule>())
        let end = calendar.dateInterval(of: .day, for: today)?.end ?? today
        var due: [(rule: MonthlyRule, day: Date)] = []
        for rule in rules {
            var index = rule.nextIndex
            while var date = calendar.date(byAdding: .month, value: index, to: rule.anchor), date < end {
                if let day = rule.preferredDay, let range = calendar.range(of: .day, in: .month, for: date) {
                    let delta = min(day, range.count) - calendar.component(.day, from: date)
                    date = calendar.date(byAdding: .day, value: delta, to: date) ?? date
                    if date >= end { break }
                }
                due.append((rule, date))
                index += 1
            }
        }
        guard !due.isEmpty else { return true }
        due.sort {
            let a = calendar.startOfDay(for: $0.day)
            let b = calendar.startOfDay(for: $1.day)
            if a != b { return a < b }
            return $0.rule.kind == .saving && $0.rule.cents > 0 && !($1.rule.kind == .saving && $1.rule.cents > 0)
        }
        var entries = try context.fetch(FetchDescriptor<Movement>()).filter { !$0.isDeleted }
        var blocked = Set<PersistentIdentifier>()
        for (rule, date) in due where !blocked.contains(rule.persistentModelID) {
            let withdrawal = rule.kind == .saving && rule.cents < 0
            if withdrawal || rule.fromSavings {
                let limit = Movement.minimumSavings(entries, business: rule.business, since: date)
                if abs(rule.cents) > limit {
                    blocked.insert(rule.persistentModelID)
                    continue
                }
            }
            entries.append(rule.post(on: date, in: context))
        }
        return blocked.isEmpty
    }
}

struct FinancePeriod: Identifiable {
    let id: Date
    let entries: [Movement]
    let totals: MonthlyTotals
    let cumulative: MonthlyTotals

    static func history(_ movements: [Movement], through date: Date, yearly: Bool,
                        calendar: Calendar = .current) -> [Self] {
        let unit: Calendar.Component = yearly ? .year : .month
        func start(_ date: Date) -> Date { calendar.dateInterval(of: unit, for: date)?.start ?? date }
        let groups = Dictionary(grouping: movements) { start($0.date) }
        let end = start(date)
        let dates = yearly ? Set(groups.keys).union([end]).sorted() :
            (-5...0).compactMap { calendar.date(byAdding: .month, value: $0, to: end) }
        guard let first = dates.first else { return [] }
        var running = MonthlyTotals(movements.filter { $0.date < first })
        return dates.map { period in
            let entries = groups[period] ?? []
            let totals = MonthlyTotals(entries)
            running.savings += totals.savings
            running.investments += totals.investments
            running.income += totals.income
            running.expenses += totals.expenses
            return Self(id: period, entries: entries, totals: totals, cumulative: running)
        }
    }
}
