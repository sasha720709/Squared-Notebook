import SwiftUI

/// The first page of an iPhone: typed notes and the notebooks from the iPad, what changed last comes first.
struct NotesList<Choices: View>: View {
    let open: (UUID) -> Void
    /// What a long press offers.
    @ViewBuilder let choices: (Item) -> Choices
    @Environment(Store.self) private var store

    private struct Part: Identifiable {
        let name: String
        var books: [Notebook]
        var id: String { name }
    }

    /// The pinned ones, and the others by how long ago they were changed.
    private var parts: [Part] {
        let days = Calendar.current, now = Date.now, today = days.startOfDay(for: now)
        var all: [Part] = []
        func put(_ book: Notebook, _ name: String) { if all.last?.name == name { all[all.count - 1].books.append(book) } else { all.append(Part(name: name, books: [book])) } }
        for book in store.notebooks where book.pinned == true { put(book, String(localized: "Pinned")) }
        let week = days.date(byAdding: .day, value: -7, to: today) ?? today, month = days.date(byAdding: .day, value: -30, to: today) ?? today
        for book in store.notebooks where book.pinned != true {
            let name = if book.changed >= today { String(localized: "Today") }
                else if book.changed >= week { String(localized: "Last 7 days") }
                else if book.changed >= month { String(localized: "Last 30 days") }
                else if days.isDate(book.changed, equalTo: now, toGranularity: .year) { book.changed.formatted(.dateTime.month(.wide)) }
                else { book.changed.formatted(.dateTime.year()) }
            put(book, name)
        }
        return all
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            ForEach(parts) { part in
                VStack(alignment: .leading, spacing: 10) {
                    Text(part.name).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 8).accessibilityAddTraits(.isHeader)
                    LazyVStack(spacing: 0) {
                        ForEach(part.books) { book in
                            Button { open(book.id) } label: { NoteRow(book: book, place: store.pathName(book.folder)) }
                                .buttonStyle(Press())
                                .contextMenu { choices(.notebook(book.id)) }
                            if book.id != part.books.last?.id { Divider().padding(.leading, 16) }
                        }
                    }
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 18))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
            }
        }
        .padding(.horizontal, -8)
    }

    private struct Press: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label.background(Color.primary.opacity(configuration.isPressed ? 0.07 : 0)) }
    }
}

private struct NoteRow: View {
    let book: Notebook
    let place: String
    @State private var picture: UIImage?

    private var when: String {
        let days = Calendar.current, past = days.dateComponents([.day], from: days.startOfDay(for: book.changed), to: days.startOfDay(for: .now)).day ?? 0
        return book.changed.formatted(past <= 0 ? .dateTime.hour().minute() : past < 7 ? .dateTime.weekday(.wide) : .dateTime.day().month(.abbreviated))
    }

    var body: some View {
        let note = book.isNote
        HStack(spacing: 12) {
            if !note { face }
            VStack(alignment: .leading, spacing: 3) {
                Text(book.name).font(.body.weight(.semibold)).lineLimit(1)
                HStack(spacing: 8) {
                    Text(when).layoutPriority(1)
                    Text(note ? book.said : place.isEmpty ? String(localized: "Notebook") : place).foregroundStyle(.secondary)
                }
                .font(.subheadline).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The page of a notebook in small.
    private var face: some View {
        let drawn = picture ?? Covers.ready(book), art = book.isBoard ? nil : CoverArt(book.cover), shape = RoundedRectangle(cornerRadius: 4)
        return Color((art == nil && book.dark(book.front) ? Tint.dark : .blue).ground)
            .overlay { if let art { CoverFace(art: art) } else if let drawn { Image(uiImage: drawn).resizable().aspectRatio(contentMode: .fill) } }
            .frame(width: 32, height: 42).clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5) }
            .accessibilityHidden(true)
            .task(id: [book.changed.description, book.cover ?? ""]) {
                guard CoverArt(book.cover) == nil || book.isBoard else { return }
                if let new = await Covers.draw(book) { picture = new }
            }
    }
}

/// A notebook that was opened on an iPhone: a typed note to write in, anything else to read.
struct BookView: View {
    let id: UUID
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    /// Decided once: a note from which all words were taken is still one while it is open.
    @State private var note: Bool?

    var body: some View {
        if note ?? (Note.offered && Phone.here && store[id]?.isNote == true) {
            NoteView(id: id, folder: nil, path: $path) { note = false }.onAppear { note = true }
        } else {
            NotebookView(id: id, path: $path).onAppear { note = false }
        }
    }
}
