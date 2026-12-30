import SwiftData
import SwiftUI

struct NotesView: View {
    @Binding var editor: Editor?
    @Query(sort: \Note.updatedAt, order: .reverse) private var notes: [Note]
    @State private var searching = false
    @State private var query = ""
    @State private var opened = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack {
            if opened {
                Button { opened = false } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }.accessibilityLabel("Volver a Notas")
            }
            Text(opened ? "Ideas" : "Notas").pageTitle()
            Spacer()
            Button {
                searching.toggle()
                query = ""
            } label: {
                Image(systemName: searching ? "xmark" : "magnifyingglass")
                    .foregroundStyle(Theme.secondary).frame(width: 44, height: 44)
            }.accessibilityLabel(searching ? "Cerrar búsqueda" : "Buscar")
        }
        if searching {
            TextField("Buscar notas", text: $query)
                .focused($focused)
                .onAppear { focused = true }
                .padding(12)
                .background(Theme.control, in: RoundedRectangle(cornerRadius: 12))
        }
        Panel {
            if opened || searching {
                let matches = notes.filter {
                    query.isEmpty || $0.title.localizedStandardContains(query) || $0.text.localizedStandardContains(query)
                }
                if matches.isEmpty {
                    Text(query.isEmpty ? "Sin notas" : "Sin resultados").foregroundStyle(Theme.secondary).panelRow()
                }
                ForEach(matches) { note in
                    Button { editor = .note(note) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            if !note.title.isEmpty { Text(note.title).fontWeight(.medium) }
                            if !note.text.isEmpty { Text(note.text).foregroundStyle(Theme.secondary) }
                        }.lineLimit(1).padding(.vertical, 8).panelRow()
                    }
                }
            } else {
                Button { opened = true } label: {
                    HStack {
                        Image(systemName: "folder").foregroundStyle(Theme.accent)
                        Text("Ideas")
                        Spacer()
                        Text(notes.count, format: .number).foregroundStyle(Theme.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.secondary)
                    }.panelRow()
                }
            }
        }
    }
}

struct NoteEditor: View {
    let note: Note?
    @Environment(\.modelContext) private var context
    @State private var title: String
    @State private var text: String
    @FocusState private var focused: Bool

    init(note: Note?) {
        self.note = note
        _title = State(initialValue: note?.title ?? "")
        _text = State(initialValue: note?.text ?? "")
    }

    var body: some View {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        EntryForm(title: note == nil ? "Nueva nota" : "Nota",
                  changed: title != (note?.title ?? "") || text != (note?.text ?? ""),
                  valid: !name.isEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  remove: note.map { item in { context.delete(item) } }) {
            let item = note ?? Note()
            item.title = name
            item.text = text
            item.updatedAt = .now
            if note == nil { context.insert(item) }
        } fields: {
            Label("Ideas", systemImage: "folder").foregroundStyle(Theme.accent).panelRow()
            TextField("Título", text: $title).font(.title2.weight(.semibold))
            TextField("Escribe", text: $text, axis: .vertical)
                .focused($focused)
                .onAppear { focused = note == nil }
        }
    }
}
