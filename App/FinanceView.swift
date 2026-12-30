import SwiftData
import SwiftUI

extension MovementKind {
    var color: Color {
        switch self {
        case .income: Theme.income
        case .expense: Theme.expense
        case .saving: Theme.saving
        case .investment: Theme.investment
        }
    }

    var label: String {
        switch self {
        case .income: "Ingresos"
        case .expense: "Gastos"
        default: rawValue
        }
    }

    func total(_ amounts: MonthlyTotals) -> Int64 {
        switch self {
        case .income: amounts.income
        case .expense: amounts.expenses
        case .saving: amounts.savings
        case .investment: amounts.investments
        }
    }

    static let order: [Self] = [.income, .expense, .saving, .investment]
}

private func monthName(_ date: Date) -> String {
    date.formatted(.dateTime.month(.wide).locale(Locale(identifier: "es_ES")))
}

struct FinanceSummary: View {
    @AppStorage("hideAmounts") private var hidden = false
    @Query private var entries: [Movement]
    let today: Date

    init(today: Date) {
        self.today = today
        let interval = Calendar.current.dateInterval(of: .month, for: today)
        let first = interval?.start ?? today
        let end = interval?.end ?? today
        _entries = Query(filter: #Predicate<Movement> {
            !$0.business && $0.date >= first && $0.date < end
        })
    }

    var body: some View {
        let month = monthName(today)
        Panel {
            HStack {
                Text("Finanzas").fontWeight(.semibold)
                Spacer()
                if !entries.isEmpty { Text(month.capitalized) }
            }
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
            .padding(.top, 12)
            .padding(.bottom, 8)
            if entries.isEmpty {
                Text("Sin transacciones en \(month)").foregroundStyle(Theme.secondary)
                    .padding(.bottom, 12)
            } else {
                let amounts = MonthlyTotals(entries)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        ForEach(MovementKind.order, id: \.self) { kind in
                            if kind != .income { Spacer(minLength: 10) }
                            total(kind, amounts).fixedSize()
                        }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), alignment: .leading)]) {
                        ForEach(MovementKind.order, id: \.self) { total($0, amounts) }
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .contentShape(Rectangle())
    }

    private func total(_ kind: MovementKind, _ amounts: MonthlyTotals) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(kind.label).font(.footnote).foregroundStyle(Theme.secondary)
            Text(hidden ? "•••• €" : Euros.format(kind.total(amounts)))
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(kind.color)
        }
    }
}

struct FinanceView: View {
    @Binding var business: Bool
    @Binding var editor: Editor?
    @AppStorage("hideAmounts") private var hidden = false
    @Query(sort: \Movement.date, order: .reverse) private var entries: [Movement]
    @State private var month = Date.now

    var body: some View {
        let items = entries.filter {
            $0.business == business && Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month)
        }
        let amounts = MonthlyTotals(items)
        HStack {
            Picker("Ámbito", selection: $business) {
                Text("Personal").tag(false)
                Text("Negocios").tag(true)
            }.pickerStyle(.segmented)
            Menu {
                Button("Mes anterior") { move(-1) }
                Button("Mes actual") { month = .now }
                Button("Mes siguiente") { move(1) }
            } label: {
                HStack(spacing: 5) {
                    Text(month, format: .dateTime.month(.abbreviated).year())
                    Image(systemName: "chevron.down").font(.caption)
                }
                .foregroundStyle(Theme.secondary)
                .frame(minHeight: 44)
            }
        }
        Panel {
            ForEach(MovementKind.order, id: \.self) { kind in
                LabeledContent(kind.label) {
                    Text(hidden ? "•••• €" : Euros.format(kind.total(amounts)))
                        .foregroundStyle(kind.color).monospacedDigit()
                }
                .frame(minHeight: 44)
            }
        }
        Text("Transacciones").font(.headline).padding(.leading, 4)
        if items.isEmpty {
            Text("Sin transacciones en \(monthName(month))").foregroundStyle(Theme.secondary)
        }
        let groups = Dictionary(grouping: items) { Calendar.current.startOfDay(for: $0.date) }
        ForEach(groups.keys.sorted(by: >), id: \.self) { date in
            Text(date, format: .dateTime.day().month(.wide)).foregroundStyle(Theme.secondary)
            ForEach(groups[date] ?? []) { entry in
                Button { editor = .movement(entry.kind, entry) } label: {
                    LabeledContent(entry.concept.isEmpty ? entry.kind.rawValue : entry.concept) {
                        Text(formatted(entry)).foregroundStyle(entry.kind.color).monospacedDigit()
                    }.panelRow()
                }
            }
        }
    }

    private func move(_ offset: Int) {
        month = Calendar.current.date(byAdding: .month, value: offset, to: month) ?? month
    }

    private func formatted(_ entry: Movement) -> String {
        if hidden { return "•••• €" }
        let sign = entry.kind == .expense ? "−" : entry.kind == .income ? "+" : ""
        return sign + Euros.format(entry.cents)
    }
}
