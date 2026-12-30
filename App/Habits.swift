import SwiftData
import SwiftUI

@Observable
final class CompletionStore {
    private(set) var message: String?
    private(set) var changeID = UUID()
    private var revert: (() -> Void)?
    var failed = false
    var canUndo: Bool { revert != nil }

    func taskSaved(_ message: String) {
        clear()
        self.message = message
        changeID = UUID()
    }

    func change(_ item: any PersistentModel, message: String, undoable: Bool, toggle: @escaping () -> Void) {
        guard let context = item.modelContext else { return }
        toggle()
        do {
            try context.save()
            clear()
            changeID = UUID()
            if undoable {
                self.message = message
                revert = { [weak self] in
                    self?.change(item, message: message, undoable: false, toggle: toggle)
                }
            }
        } catch {
            context.rollback()
            failed = true
        }
    }

    func undo() { revert?() }

    func clear() {
        message = nil
        revert = nil
    }
}

struct HabitList: View {
    let today: Date
    let summary: Bool
    @Binding var editor: Editor?
    @Environment(CompletionStore.self) private var completion
    @Query(sort: \Habit.createdAt) private var habits: [Habit]

    var body: some View {
        let key = Habit.key(today)
        let visible = habits.filter { !summary || !$0.days.contains(key) }
        Panel(title: "Hábitos") {
            if visible.isEmpty {
                EmptyRows(done: !habits.isEmpty, message: "Sin hábitos")
            }
            ForEach(visible) { habit in
                let done = habit.days.contains(key)
                HStack(spacing: 0) {
                    CheckButton(title: habit.name, done: done) {
                        completion.change(habit, message: "Hábito completado", undoable: !done) {
                            if habit.days.contains(key) {
                                habit.days.removeAll { $0 == key }
                            } else {
                                habit.days.append(key)
                            }
                        }
                    }
                    Button { editor = .habit(habit) } label: {
                        Text(habit.name).panelRow()
                    }
                }
            }
        }
    }
}

struct HabitEditor: View {
    let habit: Habit?
    @Environment(\.modelContext) private var context
    @State private var name: String

    init(habit: Habit?) {
        self.habit = habit
        _name = State(initialValue: habit?.name ?? "")
    }

    var body: some View {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        EntryForm(title: habit == nil ? "Nuevo hábito" : "Hábito",
                  changed: name != (habit?.name ?? ""), valid: !value.isEmpty,
                  remove: habit.map { item in { context.delete(item) } }) {
            if let habit { habit.name = value } else { context.insert(Habit(name: value)) }
        } fields: {
            TextField("Nombre", text: $name)
                .font(.title2.weight(.semibold))
                .padding(.vertical, Theme.gap)
            Panel { LabeledContent("Frecuencia", value: "Todos los días").panelRow() }
        }
    }
}
