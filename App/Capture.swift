import SwiftUI
import SwiftData

struct AddMenu: View {
    let choose: (Editor) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gap) {
                Text("Añadir").font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader).padding(.leading, 4)
                Panel {
                    option(.movement(.expense, nil), "arrow.up", Theme.expense)
                    Divider()
                    option(.movement(.income, nil), "arrow.down", Theme.income)
                    Divider()
                    option(.movement(.saving, nil), "banknote", Theme.saving)
                    Divider()
                    option(.movement(.investment, nil), "chart.line.uptrend.xyaxis", Theme.investment)
                }
                Panel {
                    option(.task(nil), "checkmark.circle", Theme.accent)
                    Divider()
                    option(.note(nil), "doc.text", Theme.accent)
                }
            }
            .padding(Theme.margin)
        }
        .presentationDetents(size.isAccessibilitySize ? [.large] : [.height(420), .large])
        .presentationBackground(Theme.background)
    }

    private func option(_ editor: Editor, _ symbol: String, _ color: Color) -> some View {
        Button { choose(editor) } label: {
            Label {
                Text(editor.id).fontWeight(.medium)
            } icon: {
                Image(systemName: symbol).foregroundStyle(color)
            }.panelRow()
        }
    }
}

struct EntryForm<Fields: View>: View {
    let title: String
    let changed: Bool
    var valid = true
    var remove: (() throws -> Void)?
    var onCommit: ((_ deleted: Bool) -> Void)?
    var saveFollowing: (() throws -> Void)?
    var removeFollowing: (() throws -> Void)?
    let save: () throws -> Void
    @ViewBuilder var fields: () -> Fields

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var discard = false
    @State private var deleting = false
    @State private var choosingScope = false
    @State private var error: String?

    var body: some View {
        VStack {
            HStack {
                Button("Cancelar") {
                    if changed { discard = true } else { dismiss() }
                }
                .foregroundStyle(Theme.accent)
                .confirmationDialog("¿Descartar cambios?", isPresented: $discard, titleVisibility: .visible) {
                    Button("Descartar", role: .destructive) { dismiss() }
                }
                Spacer()
                Text(title).font(.headline).multilineTextAlignment(.center)
                Spacer()
                Text("Cancelar").hidden().accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            ScrollView {
                VStack(spacing: Theme.gap) {
                    fields()
                    if let remove {
                        Button("Eliminar", role: .destructive) { deleting = true }
                            .foregroundStyle(Theme.expense)
                            .frame(minHeight: 44)
                            .confirmationDialog("¿Eliminar este elemento?", isPresented: $deleting, titleVisibility: .visible) {
                                if let removeFollowing {
                                    Button("Solo este", role: .destructive) { commit(remove, deleted: true) }
                                    Button("Este y los siguientes", role: .destructive) { commit(removeFollowing, deleted: true) }
                                } else {
                                    Button("Eliminar", role: .destructive) { commit(remove, deleted: true) }
                                }
                            }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            Button {
                if saveFollowing != nil { choosingScope = true } else { commit(save) }
            } label: {
                Text("Guardar").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.row)
                    .foregroundStyle(Theme.onAccent)
                    .background(Theme.accent, in: Capsule())
            }
            .disabled(!valid)
            .opacity(valid ? 1 : 0.55)
            .confirmationDialog("¿Qué movimientos quieres cambiar?", isPresented: $choosingScope, titleVisibility: .visible) {
                Button("Solo este") { commit(save) }
                if let saveFollowing { Button("Este y los siguientes") { commit(saveFollowing) } }
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, Theme.gap)
        .background(Theme.background.ignoresSafeArea())
        .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("Aceptar", role: .cancel) {}
        }
    }

    private func commit(_ action: () throws -> Void, deleted: Bool = false) {
        do {
            try action()
            try context.save()
            onCommit?(deleted)
            dismiss()
        } catch {
            context.rollback()
            self.error = (error as? EntryError)?.message ?? (error as? InsufficientSavings)?.errorDescription
                ?? "No se pudo guardar el cambio. Inténtalo de nuevo."
        }
    }
}

struct EntryError: Error {
    let message: String
}
