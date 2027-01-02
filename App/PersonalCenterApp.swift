import SwiftData
import SwiftUI

@main
struct PersonalCenterApp: App {
    @State private var container: ModelContainer?
    @State private var failed = false

    var body: some Scene {
        WindowGroup {
            Group {
                if let container {
                    ContentView()
                        .modelContainer(container)
                } else if failed {
                    ContentUnavailableView {
                        Label("No se pudo abrir la agenda", systemImage: "calendar")
                    } actions: {
                        Button("Reintentar", action: openAgenda)
                    }
                } else {
                    ProgressView().task { openAgenda() }
                }
            }
            .environment(\.locale, Locale(identifier: "es_ES"))
        }
    }

    private func openAgenda() {
        do {
            let store = try ModelContainer(for: DailyTask.self, Project.self, Habit.self, Movement.self, Note.self,
                                           MoneyCategory.self, SavingsGoal.self, InvestmentValue.self, MonthlyRule.self,
                                           PersonalGoal.self, SmokeFreePeriod.self)
            try MoneyCategory.seedIfNeeded(in: store.mainContext)
            container = store
        } catch {
            failed = true
        }
    }
}
