import Charts
import SwiftUI

struct FinanceStatistics: View {
    let entries: [Movement]
    let month: Date
    @State private var kind: MovementKind?
    @State private var yearly = false
    @State private var selection: Date
    @AppStorage("hideAmounts") private var hidden = false
    @Environment(\.dynamicTypeSize) private var size

    init(entries: [Movement], month: Date, initial: MovementKind?) {
        self.entries = entries
        self.month = month
        _kind = State(initialValue: initial)
        _selection = State(initialValue: month)
    }

    var body: some View {
        let periods = FinancePeriod.history(entries, through: month, yearly: yearly)
        let chosen = periods.first { Calendar.current.isDate($0.id, equalTo: selection, toGranularity: yearly ? .year : .month) }
        Text("Estadísticas").pageTitle()
        KindTabs(first: "Balance", selected: $kind)
        HStack(spacing: 20) {
            FinanceTab("Mes", active: !yearly) { yearly = false; selection = month }
            FinanceTab("Año", active: yearly) { yearly = true; selection = month }
        }
        if hidden {
            Text("Importes ocultos").foregroundStyle(Theme.secondary)
        } else if let current = chosen ?? periods.last {
            let name = yearly ? label(current.id) : monthName(current.id)
            let total = kind?.total(current.totals) ?? current.totals.balance
            let color = kind?.color ?? (total >= 0 ? Theme.income : Theme.expense)
            let breakdown = kind == .expense || kind == .income
            if breakdown { bars(periods, current: current) }
            Menu {
                ForEach(periods) { period in
                    Button(yearly ? label(period.id) : monthName(period.id).capitalized) { selection = period.id }
                }
            } label: {
                LabeledContent("\(kind?.label ?? "Balance") de \(name)") {
                    Text((kind == nil && total > 0 ? "+" : "") + Euros.format(total))
                        .monospacedDigit().foregroundStyle(color).fontWeight(.semibold)
                }.frame(minHeight: 44)
            }.accessibilityHint("Elegir periodo")
            if !breakdown { bars(periods, current: current) }
            if let kind {
                if kind == .expense || kind == .income {
                    categories(current, kind: kind)
                } else {
                    accumulated(periods, current: current, kind: kind, name: name)
                }
            } else {
                HStack(spacing: 20) {
                    legend(.income)
                    legend(.expense)
                }
            }
        }
    }

    private func label(_ date: Date) -> String {
        if yearly { return String(Calendar.current.component(.year, from: date)) }
        return String(monthName(date).prefix(3))
    }

    private func legend(_ item: MovementKind) -> some View {
        HStack(spacing: 6) {
            Circle().fill(item.color).frame(width: 8, height: 8)
            Text(item.label).foregroundStyle(Theme.secondary).font(.subheadline)
        }
    }

    private func selectedPeriod(_ periods: [FinancePeriod], current: FinancePeriod) -> Binding<String?> {
        Binding(get: { label(current.id) }, set: { value in
            if let period = periods.first(where: { label($0.id) == value }) { selection = period.id }
        })
    }

    private func bars(_ periods: [FinancePeriod], current: FinancePeriod) -> some View {
        let kinds: [MovementKind] = kind.map { [$0] } ?? [.income, .expense]
        return Chart {
            RuleMark(y: .value("Base", 0)).foregroundStyle(Theme.line)
            ForEach(periods) { period in
                ForEach(kinds, id: \.self) { item in
                    let cents = item.total(period.totals)
                    BarMark(x: .value("Periodo", label(period.id)), y: .value(item.label, Double(cents) / 100),
                            width: .ratio(0.65))
                        .position(by: .value("Tipo", item.label))
                        .cornerRadius(4)
                        .foregroundStyle(item.color.opacity(period.id == current.id ? 1 : 0.46))
                        .annotation(position: cents < 0 ? .bottom : .top) {
                            if kind != nil && !size.isAccessibilitySize && periods.count <= 6 {
                                Text(Euros.format(cents)).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                                    .foregroundStyle(period.id == current.id ? Theme.text : Theme.secondary)
                            }
                        }
                        .accessibilityLabel("\(item.label), \(label(period.id))")
                        .accessibilityValue(Euros.format(cents))
                }
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: periods.map { label($0.id) }) { value in
                AxisValueLabel {
                    if let text = value.as(String.self) {
                        Text(text).font(.footnote).foregroundStyle(text == label(current.id) ? Theme.text : Theme.secondary)
                    }
                }
            }
        }
        .chartXSelection(value: selectedPeriod(periods, current: current))
        .frame(height: 172)
        .padding(.vertical, 12)
    }

    @ViewBuilder private func categories(_ period: FinancePeriod, kind: MovementKind) -> some View {
        let groups = Dictionary(grouping: period.entries.filter { $0.kind == kind }) { $0.category?.name ?? "Sin categoría" }
        let amounts = groups.mapValues { $0.reduce(Int64.zero) { $0 + $1.cents } }
        let maximum = amounts.values.max() ?? 1
        if groups.isEmpty { Text("Sin movimientos").foregroundStyle(Theme.secondary) }
        ForEach(amounts.keys.sorted { (amounts[$0] ?? 0) > (amounts[$1] ?? 0) }, id: \.self) { name in
            let amount = amounts[name] ?? 0
            VStack(spacing: 8) {
                LabeledContent(name) { Text(Euros.format(amount)).monospacedDigit() }
                ProgressView(value: Double(amount), total: Double(maximum)).tint(kind.color)
            }
        }
    }

    @ViewBuilder private func accumulated(_ periods: [FinancePeriod], current: FinancePeriod,
                                          kind: MovementKind, name: String) -> some View {
        Text("Acumulado").font(.headline)
        LabeledContent(name.capitalized) {
            Text(Euros.format(kind.total(current.cumulative)))
                .fontWeight(.semibold).foregroundStyle(kind.color).monospacedDigit()
        }
        Chart(periods) { period in
            let value = Double(kind.total(period.cumulative)) / 100
            let x = PlottableValue.value("Periodo", label(period.id))
            let y = PlottableValue.value("Acumulado", value)
            AreaMark(x: x, y: y).foregroundStyle(kind.color.opacity(0.1))
            LineMark(x: x, y: y).foregroundStyle(kind.color)
            if current.id == period.id { PointMark(x: x, y: y).foregroundStyle(kind.color) }
        }
        .chartYAxis(.hidden)
        .chartXAxis { AxisMarks { _ in AxisValueLabel() } }
        .chartXSelection(value: selectedPeriod(periods, current: current))
        .frame(height: 135)
    }
}
