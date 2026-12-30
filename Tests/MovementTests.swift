import Foundation
import SwiftData

@main
struct MovementTests {
    @MainActor static func main() throws {
        precondition(Euros.parse("100") == 10_000)
        precondition(Euros.parse("0,01") == 1)
        precondition(Euros.parse("12.5") == 1_250)
        precondition(Euros.parse("0,00", allowZero: true) == 0)
        precondition(Euros.format(125_050) == "1.250,50 €")
        precondition(Euros.format(-200) == "−2 €")
        for invalid in ["", "0", "-2", "1.000", "1,23.4", "1e2", "99999999999999999999"] {
            precondition(Euros.parse(invalid) == nil)
        }

        let day = Calendar.current.startOfDay(for: .now)
        func entry(_ kind: MovementKind, _ cents: Int64, transfer: Bool = false) -> Movement {
            Movement(kind: kind, cents: cents, concept: "", date: day, business: false, fromSavings: transfer)
        }

        let deposit = entry(.saving, 40_000)
        let month = [entry(.income, 150_000), entry(.expense, 9_100), deposit, entry(.investment, 20_000)]
        let totals = MonthlyTotals(month)
        precondition(totals.balance == 140_900 && totals.savings == 40_000 && totals.investments == 20_000)

        let transfer = entry(.investment, 5_000, transfer: true)
        let moved = MonthlyTotals(month + [transfer])
        precondition(moved.balance == totals.balance && moved.savings == 35_000 && moved.investments == 25_000)
        let withdrawal = entry(.saving, -10_000)
        let result = MonthlyTotals(month + [transfer, withdrawal, entry(.investment, -2_000)])
        precondition(result.income == totals.income && result.savings == 25_000 && result.investments == 23_000)

        deposit.date = day.addingTimeInterval(3600)
        precondition(Movement.canSave([transfer, withdrawal, deposit]))
        precondition(!Movement.canSave([transfer, withdrawal]))
        deposit.cents = 14_999
        precondition(!Movement.canSave([transfer, withdrawal, deposit]))
        deposit.cents = 15_000
        precondition(Movement.canSave([transfer, withdrawal, deposit]))
        deposit.business = true
        precondition(!Movement.canSave([transfer, deposit]))
        deposit.business = false
        deposit.date = day.addingTimeInterval(36 * 3600)
        precondition(!Movement.canSave([transfer, deposit]))
        deposit.date = day.addingTimeInterval(-3600)
        precondition(Movement.canSave([withdrawal, deposit]))
        precondition(MonthlyTotals([withdrawal]).savings == -10_000)
        precondition(Movement.minimumSavings([deposit, withdrawal], business: false, since: day) == 5_000)
        precondition(Movement.minimumSavings([deposit, withdrawal], business: true, since: day) == 0)
        let project = Project(name: "Estudios", color: .green)
        let item = entry(.expense, 4_500)
        item.project = project
        item.category = MoneyCategory("Alimentación", income: false, position: 0)
        item.notes = "Comida del viernes"
        for search in ["estudios", "alimentacion", "viernes", "45,00 €"] {
            precondition(item.matches(search, includeAmounts: true))
        }
        precondition(!item.matches("45", includeAmounts: false))

        let etf = entry(.investment, 100_000)
        etf.concept = "ETF"
        let valuation = InvestmentValue(name: "ETF", business: false, cents: 104_000, date: day)
        precondition(valuation.percentage(for: [etf]) == 0.04)
        let sale = entry(.investment, -10_000)
        sale.concept = "ETF"
        sale.date = day.addingTimeInterval(60)
        precondition(valuation.percentage(for: [etf, sale]) == nil)
        valuation.date = sale.date
        valuation.cents = 94_000
        precondition(valuation.percentage(for: [etf, sale]) == 0.04)
        try checkMonthlyRules()
        print("Pruebas de movimientos superadas")
    }

    @MainActor private static func checkMonthlyRules() throws {
        let store = try ModelContainer(for: Movement.self, MonthlyRule.self, MoneyCategory.self, SavingsGoal.self,
                                       Project.self, DailyTask.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = store.mainContext
        let calendar = Calendar.current
        func date(_ month: Int, _ day: Int, year: Int = 2027) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day))!
        }
        func post(_ date: Date) throws -> [Movement] {
            let complete = try MonthlyRule.postDue(in: context, today: date)
            precondition(complete)
            try context.save()
            return try context.fetch(FetchDescriptor<Movement>()).sorted { $0.date < $1.date }
        }
        try MoneyCategory.seedIfNeeded(in: context)
        try MoneyCategory.seedIfNeeded(in: context)
        let categoryCount = try context.fetchCount(FetchDescriptor<MoneyCategory>())
        precondition(categoryCount == 15)
        let start = Movement(kind: .saving, cents: 20_000, concept: "Viaje", date: date(1, 31), business: false)
        context.insert(start)
        MonthlyRule.start(start, in: context)
        let before = try post(date(2, 27))
        precondition(before.count == 1)
        let february = try post(date(2, 28))
        precondition(february.count == 2 && february.last?.date == date(2, 28))
        context.delete(february[1])
        try context.save()
        let march = try post(date(3, 31))
        precondition(march.count == 2 && march[1].date == date(3, 31))
        march[1].cents = 30_000
        let previous = Movement(kind: .saving, cents: 10_000, concept: "", date: date(6, 1, year: 2026), business: false)
        context.insert(previous)
        let april = try post(date(4, 30))
        let repeated = try post(date(4, 30))
        precondition(repeated.count == 4 && april.last?.cents == 20_000)
        let periods = FinancePeriod.history(april, through: date(4, 30), yearly: false)
        precondition(periods.count == 6 && periods.last?.cumulative.savings == 80_000)
        let years = FinancePeriod.history(april, through: date(4, 30), yearly: true)
        precondition(years.count == 2 && years.last?.totals.savings == 70_000)
        let current = march[1]
        current.rule?.stop(from: current, in: context)
        context.delete(current)
        let stopped = try post(date(6, 30))
        precondition(stopped.count == 2 && start.rule == nil)
        let draw = Movement(kind: .saving, cents: -20_000, concept: "", date: date(5, 1), business: false)
        context.insert(draw)
        MonthlyRule.start(draw, in: context)
        let posted = try MonthlyRule.postDue(in: context, today: date(6, 1))
        precondition(!posted && draw.rule?.nextIndex == 1)

        let bill = Movement(kind: .expense, cents: 100, concept: "Cuota", date: date(1, 31), business: false)
        context.insert(bill)
        let rule = MonthlyRule.start(bill, in: context)
        let postedBills = try MonthlyRule.postDue(in: context, only: rule, today: date(3, 31))
        precondition(postedBills)
        try context.save()
        let middle = rule.occurrences.first { $0.date == date(2, 28) }!
        let anchor = rule.preferredDay
        rule.stop(from: middle, in: context)
        middle.cents = 200
        let updated = MonthlyRule.start(middle, in: context, preferredDay: anchor)
        let edited = try MonthlyRule.postDue(in: context, only: updated, today: date(3, 31))
        try context.save()
        let bills = try context.fetch(FetchDescriptor<Movement>()).filter { $0.concept == "Cuota" }
        precondition(edited && bills.count == 3 && bill.cents == 100)
        precondition(bills.contains { $0.date == date(3, 31) && $0.cents == 200 })
        let funding = Movement(kind: .saving, cents: 10_000, concept: "", date: date(6, 1), business: false)
        context.insert(funding)
        let resumed = try MonthlyRule.postDue(in: context, today: date(6, 1))
        precondition(resumed && draw.rule?.nextIndex == 2)
        try context.save()
        do {
            try funding.remove(in: context, following: false)
            preconditionFailure("La retirada se quedaría sin fondos")
        } catch is InsufficientSavings {
            context.rollback()
        }
        let restored = try context.fetch(FetchDescriptor<Movement>())
        precondition(restored.contains(funding) && Movement.canSave(restored))
    }
}
