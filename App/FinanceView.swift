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

func monthName(_ date: Date) -> String {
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

enum FinancePage: Hashable {
    case overview, search, savings, investments, statistics(MovementKind?)
}

struct FinanceTab: View {
    private let title: String
    private let active: Bool
    private let action: () -> Void

    init(_ title: String, active: Bool, action: @escaping () -> Void) {
        self.title = title
        self.active = active
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(active ? .semibold : .regular))
                .foregroundStyle(active ? Theme.text : Theme.secondary)
                .fixedSize().frame(minHeight: 44)
                .overlay(alignment: .bottom) {
                    if active { Capsule().fill(Theme.accent).frame(height: 2) }
                }
        }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct KindTabs: View {
    let first: String
    @Binding var selected: MovementKind?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            tabs
            ScrollView(.horizontal) { tabs }.scrollIndicators(.hidden)
        }
    }

    private var tabs: some View {
        HStack(spacing: 14) {
            FinanceTab(first, active: selected == nil) { selected = nil }
            ForEach(MovementKind.order, id: \.self) { kind in
                FinanceTab(kind.label, active: selected == kind) { selected = kind }
            }
        }
    }
}

struct FinanceView: View {
    @Binding var business: Bool
    @Binding var editor: Editor?
    @Binding var page: FinancePage
    @Binding var month: Date
    @AppStorage("hideAmounts") private var hidden = false
    @Query(sort: \Movement.date, order: .reverse) private var entries: [Movement]
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let scoped = entries.filter { $0.business == business }
        if page != .overview && page != .search {
            Button { page = .overview } label: {
                Label("Finanzas", systemImage: "chevron.left").foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
        }
        switch page {
        case .overview: overview(scoped)
        case .search:
            MovementSearch(entries: scoped, editor: $editor) { page = .overview }
        case .savings:
            SavingsView(entries: scoped.filter { $0.savingChange != 0 }, business: business, editor: $editor)
        case .investments:
            InvestmentsView(entries: scoped.filter { $0.kind == .investment }, business: business, editor: $editor)
        case .statistics(let kind):
            FinanceStatistics(entries: scoped, month: month, initial: kind)
        }
    }

    @ViewBuilder private func overview(_ scoped: [Movement]) -> some View {
        let items = scoped.filter { Calendar.current.isDate($0.date, equalTo: month, toGranularity: .month) }
        let amounts = MonthlyTotals(items)
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        VStack(alignment: .leading, spacing: 4) {
            layout {
                Text("Finanzas").pageTitle()
                if !size.isAccessibilitySize { Spacer() }
                Button("Estadísticas") { page = .statistics(nil) }
                    .fontWeight(.medium).foregroundStyle(Theme.accent).frame(minHeight: 44)
            }
            layout {
                HStack(spacing: 20) {
                    FinanceTab("Personal", active: !business) { business = false }
                    FinanceTab("Negocios", active: business) { business = true }
                }
                if !size.isAccessibilitySize { Spacer() }
                monthMenu(scoped)
            }.padding(.horizontal, 4)
        }
        Panel {
            ForEach(MovementKind.order, id: \.self) { kind in
                Button {
                    switch kind {
                    case .income, .expense: page = .statistics(kind)
                    case .saving: page = .savings
                    case .investment: page = .investments
                    }
                } label: {
                    LabeledContent(kind.label) {
                        Text(hidden ? "•••• €" : Euros.format(kind.total(amounts)))
                            .foregroundStyle(kind.color).fontWeight(.semibold).monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.secondary)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
            }
        }
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Transacciones").font(.headline)
                Spacer()
                Button { page = .search } label: {
                    Image(systemName: "magnifyingglass").font(.title3).foregroundStyle(Theme.secondary)
                        .frame(width: 44, height: 44)
                }.accessibilityLabel("Buscar transacciones")
            }.padding(.leading, 4)
            if items.isEmpty {
                Text("Sin transacciones en \(monthName(month))").foregroundStyle(Theme.secondary)
                    .padding(.leading, 4)
            }
        }
        Transactions(items: items, editor: $editor)
    }

    private func monthMenu(_ scoped: [Movement]) -> some View {
        let calendar = Calendar.current
        let thisYear = calendar.component(.year, from: .now)
        let chosen = calendar.component(.year, from: month)
        let years = Set(scoped.map { calendar.component(.year, from: $0.date) })
            .union([thisYear - 1, thisYear, thisYear + 1, chosen])
        return Menu {
            Button("Mes actual") { month = .now }
            ForEach(years.sorted(by: >), id: \.self) { year in
                Menu(String(year)) {
                    ForEach(1...12, id: \.self) { number in
                        if let date = calendar.date(from: DateComponents(year: year, month: number, day: 1)) {
                            Button(monthName(date).capitalized) { month = date }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(monthName(month).capitalized + (chosen == thisYear ? "" : " \(chosen)"))
                Image(systemName: "chevron.down").font(.caption)
            }.foregroundStyle(Theme.secondary).frame(minHeight: 44)
        }
    }
}

struct Transactions: View {
    let items: [Movement]
    @Binding var editor: Editor?
    var savings = false
    @Environment(\.modelContext) private var context
    @Environment(CompletionStore.self) private var completion
    @State private var removing: Movement?
    @State private var error: String?
    @AppStorage("hideAmounts") private var hidden = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let groups = Dictionary(grouping: items) { Calendar.current.startOfDay(for: $0.date) }
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(groups.keys.sorted(by: >), id: \.self) { date in
                Text(dayLabel(date)).font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.secondary).padding(.bottom, 2).accessibilityAddTraits(.isHeader)
                let group = groups[date] ?? []
                ForEach(group) { item in
                    if item != group.first { Divider() }
                    Button { editor = .movement(item.kind, item) } label: {
                        row(item)
                    }
                    .accessibilityAction(named: "Eliminar") { removing = item }
                    .simultaneousGesture(DragGesture(minimumDistance: 28).onEnded { value in
                        let distance = -value.translation.width
                        if distance > 60 && distance > abs(value.translation.height) * 2 { removing = item }
                    })
                }
                Spacer().frame(height: 8)
            }
        }.padding(.horizontal, 4)
        .confirmationDialog("¿Eliminar el movimiento?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), titleVisibility: .visible, presenting: removing) { item in
            if item.rule != nil {
                Button("Solo este", role: .destructive) { delete(item, following: false) }
                Button("Este y los siguientes", role: .destructive) { delete(item, following: true) }
            } else {
                Button("Eliminar", role: .destructive) { delete(item, following: false) }
            }
        }
        .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("Aceptar", role: .cancel) {}
        }
    }

    private func delete(_ item: Movement, following: Bool) {
        do {
            try item.remove(in: context, following: following)
            try context.save()
            completion.taskSaved("Movimiento eliminado")
        } catch {
            context.rollback()
            self.error = (error as? InsufficientSavings)?.errorDescription ?? "No se pudo eliminar el movimiento."
        }
    }

    private func dayLabel(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Hoy" }
        if Calendar.current.isDateInYesterday(date) { return "Ayer" }
        let format = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "es_ES"))
        let label = date.formatted(Calendar.current.isDate(date, equalTo: .now, toGranularity: .year) ? format : format.year())
        return label.prefix(1).uppercased() + label.dropFirst()
    }

    private func row(_ item: Movement) -> some View {
        let secondary = savings ? (item.fromSavings ? "Traspaso a inversión" : item.goal?.name) :
            (item.business ? item.project?.name : item.category?.name)
        let amount = savings ? item.savingChange : item.cents
        let sign = item.kind == .expense ? "−" : item.kind == .income ? "+" : ""
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                if let secondary, secondary != item.name {
                    Text(secondary).font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
            if !size.isAccessibilitySize { Spacer(minLength: 4) }
            Text(hidden ? "•••• €" : sign + Euros.format(amount))
                .foregroundStyle(savings ? Theme.saving : item.kind.color).monospacedDigit()
        }
        .padding(.vertical, 4).panelRow()
        .accessibilityElement(children: .combine)
    }
}

private struct MovementSearch: View {
    let entries: [Movement]
    @Binding var editor: Editor?
    let cancel: () -> Void
    @State private var query = ""
    @State private var kind: MovementKind?
    @FocusState private var focused: Bool
    @AppStorage("hideAmounts") private var hidden = false

    var body: some View {
        let matches = entries.filter {
            (kind == nil || kind == $0.kind) && $0.matches(query, includeAmounts: !hidden)
        }
        HStack {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
                TextField("Buscar", text: $query).focused($focused)
                    .onAppear { focused = true }.submitLabel(.search)
            }
            .padding(10).background(Theme.control, in: RoundedRectangle(cornerRadius: 12))
            Button("Cancelar", action: cancel).foregroundStyle(Theme.accent).frame(minHeight: 44)
        }
        KindTabs(first: "Todo", selected: $kind)
        if matches.isEmpty { Text("Sin resultados").foregroundStyle(Theme.secondary) }
        Transactions(items: matches, editor: $editor)
    }
}
