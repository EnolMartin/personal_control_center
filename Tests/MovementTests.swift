import Foundation

@main
struct MovementTests {
    static func main() {
        precondition(Euros.parse("100") == 10_000)
        precondition(Euros.parse("0,01") == 1)
        precondition(Euros.parse("12.5") == 1_250)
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
        print("Pruebas de movimientos superadas")
    }
}
