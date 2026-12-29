import CryptoKit
import PDFKit
import PencilKit
import SwiftUI

/// What was typed from a notebook, and what goes into the PDF with it. It is kept beside the
/// pages, so that a second PDF doesn't cost a second typing.
struct Copy: Codable {
    var name = ""
    var front = true
    var title = ""
    var lines = ""
    var wishes = ""
    /// The typed copy, in LaTeX, and what it was typed from.
    var body = ""
    var from = ""
    var ink = true

    static func file(_ notebook: UUID) -> URL { Disk.folder(notebook).appending(path: "copy.json") }
}

/// Has Claude type the pages in LaTeX, the way the user says, and makes a PDF of it: with a
/// title page before it and the handwriting behind it, if they want. What was typed can be
/// changed by saying what should be different.
struct CopyView: View {
    let id: UUID
    @Environment(Store.self) private var store
    @Environment(Reading.self) private var reading
    @Environment(Cloud.self) private var cloud
    @Environment(\.dismiss) private var dismiss
    @State private var copy = Copy()
    @State private var first = 1
    @State private var last = 1
    @State private var opened = false
    @State private var work: Task<Void, Never>?
    @State private var progress = ""
    @State private var trouble: String?
    @State private var made: Made?
    @State private var shown = false
    @State private var editing = false
    @State private var wish = ""
    @FocusState private var wishing: Bool
    /// The pages have changed since they were typed.
    @State private var outdated = false

    private struct Made {
        let url: URL
        let document: PDFDocument
        /// The typed copy as a LaTeX file.
        let tex: URL
    }

    private var pages: [UUID] {
        let all = store[id]?.pages ?? []
        guard !all.isEmpty else { return [] }
        return Array(all[min(first, all.count) - 1...min(max(first, last), all.count) - 1])
    }

    var body: some View {
        NavigationStack {
            form
                .navigationTitle("Typed, in LaTeX")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { stop() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Type it") { make() }.disabled(work != nil) }
                }
                .safeAreaInset(edge: .bottom) { if work != nil { busy.padding(.bottom, 12) } }
                .navigationDestination(isPresented: $shown) { result }
                .alert("The pages have changed", isPresented: $outdated) {
                    Button("Type them again") { make(again: true) }
                    Button("Keep the typed text") { make(again: false) }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("Or your instructions have, since \(Job.typing.name) typed them. Typing again replaces the typed text and what was changed in it.") }
        }
        .alert("That didn't work", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
            Button("OK") {}
        } message: { Text(trouble ?? "") }
        .interactiveDismissDisabled(work != nil)
        .onAppear(perform: open)
        .onDisappear {
            work?.cancel()
            keep()
        }
    }

    private var form: some View {
        Form {
            Section {
                TextField("Your instructions. Without any, everything is typed as you wrote it.", text: $copy.wishes, axis: .vertical).lineLimit(3...8).accessibilityIdentifier("wishes")
                if let count = store[id]?.pages.count, count > 1 {
                    Stepper("From page \(first)", value: $first, in: 1...last)
                    Stepper("To page \(last)", value: $last, in: first...count)
                }
                if !copy.body.isEmpty { Button("Type it again", systemImage: "arrow.clockwise") { make(again: true) } }
            }
            Section {
                Toggle("Title page", isOn: $copy.front)
                if copy.front {
                    TextField("Title", text: $copy.title).font(.headline).accessibilityIdentifier("title")
                    TextField("Under it: the course, your name, your ID, the date", text: $copy.lines, axis: .vertical).lineLimit(3...8).accessibilityIdentifier("lines")
                }
            }
            Section { Toggle("My handwriting at the end", isOn: $copy.ink) }
            Section("File name") {
                HStack(spacing: 2) {
                    TextField("Name", text: $copy.name).accessibilityIdentifier("file")
                    Text(".pdf").foregroundStyle(.secondary)
                }
            }
        }
        .disabled(work != nil)
    }

    private var busy: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(progress).font(.callout)
        }
        .padding(.horizontal, 20).padding(.vertical, 13)
        .modifier(Glass(shape: Capsule()))
    }

    /// The finished PDF, and a line to say what should be different.
    @ViewBuilder private var result: some View {
        if let made {
            Sheets(document: made.document)
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .bottom) {
                    Group {
                        if work != nil { busy } else { changing }
                    }
                    .padding(14)
                }
                .navigationTitle(made.url.lastPathComponent)
                .navigationBarTitleDisplayMode(.inline)
                .navigationBarBackButtonHidden(work != nil)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button("Edit the LaTeX", systemImage: "pencil") { editing = true }
                        Menu {
                            ShareLink(item: made.url) { Label("PDF", systemImage: "doc.richtext") }
                            ShareLink(item: made.tex) { Label("LaTeX", systemImage: "function") }
                        } label: { Label("Share", systemImage: "square.and.arrow.up") }
                        Button("Save") { save(made.url) }
                    }
                }
                .disabled(work != nil)
                .sheet(isPresented: $editing, onDismiss: { make(again: false) }) { TexView(text: $copy.body) }
        }
    }

    private var changing: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("What should be different?", text: $wish, axis: .vertical).lineLimit(1...5)
                .focused($wishing)
                .padding(.leading, 16).padding(.vertical, 12)
                .contentShape(Rectangle())
                .onTapGesture { wishing = true }
                .accessibilityIdentifier("wish")
            Button("Change it", systemImage: "arrow.up.circle.fill", action: change)
                .labelStyle(.iconOnly).font(.system(size: 34)).padding(5)
                .disabled(wish.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .frame(maxWidth: 520)
        .modifier(Glass(shape: RoundedRectangle(cornerRadius: 23, style: .continuous)))
    }

    // MARK: What is remembered

    private var habit: String { "front." + (store[id]?.folder?.uuidString ?? "") }

    private func open() {
        guard !opened, let notebook = store[id] else { return }
        opened = true
        last = notebook.pages.count
        if let data = Disk.queue.sync(execute: { try? Data(contentsOf: Copy.file(id)) }), let old = try? JSONDecoder().decode(Copy.self, from: data) {
            copy = old
        } else {
            copy.name = notebook.name + " typed"
            copy.title = notebook.name
            copy.lines = UserDefaults.standard.string(forKey: habit) ?? UserDefaults.standard.string(forKey: "front") ?? store.path(notebook.folder).last?.name ?? ""
        }
    }

    private func keep() {
        guard opened, let data = try? JSONEncoder().encode(copy) else { return }
        let file = Copy.file(id)
        Disk.queue.async { try? Disk.write(data, to: file) }
    }

    private func stop() {
        if let work {
            work.cancel()
            self.work = nil
        } else {
            dismiss()
        }
    }

    // MARK: Doing it

    private func run(_ doing: @escaping @MainActor () async throws -> Void) {
        work = Task {
            do { try await doing() } catch { if !Task.isCancelled { trouble = error.localizedDescription } }
            if !Task.isCancelled { work = nil }
        }
    }

    /// The pages, and what helps to read them: the course, its instructions, and the terms on the pages.
    private func typist(_ notebook: Notebook) -> Typist {
        var hints = store.path(notebook.folder).map(\.name) + [notebook.name]
        hints += (reading.texts[id] ?? [:]).values.map(\.about).filter { !$0.isEmpty }.sorted()
        hints += store.path(notebook.folder).compactMap(\.course).map { String($0.prefix(4000)) }
        return Typist(notebook: notebook, pages: pages, wishes: copy.wishes, hints: hints.joined(separator: "\n")) { progress = $0 }
    }

    private func make(again: Bool? = nil) {
        guard let notebook = store[id], work == nil else { return }
        run {
            let mark = await Self.mark(notebook, pages) + copy.wishes, changed = copy.from != mark
            if changed, !copy.body.isEmpty, again == nil {
                outdated = true
                return
            }
            if copy.body.isEmpty || again == true {
                let body = try await typist(notebook).type()
                guard !body.isEmpty else { throw Trouble(text: "There is nothing to type on these pages.") }
                (copy.body, copy.from) = (body, mark)
                keep()
            }
            try await compose(notebook)
        }
    }

    private func change() {
        guard let notebook = store[id], work == nil else { return }
        let asked = wish.trimmingCharacters(in: .whitespacesAndNewlines)
        run {
            copy.body = try await typist(notebook).change(copy.body, asked)
            wish = ""
            keep()
            try await compose(notebook)
        }
    }

    /// Puts the PDF together.
    private func compose(_ notebook: Notebook) async throws {
        progress = String(localized: "Making the PDF")
        let setter = Typeset(), whole = PDFDocument()
        defer { setter.close() }
        func add(_ part: PDFDocument?) { for page in 0..<(part?.pageCount ?? 0) { if let page = part?.page(at: page) { whole.insert(page, at: whole.pageCount) } } }
        if copy.front {
            add(try await setter.title(copy.title, copy.lines))
            UserDefaults.standard.set(copy.lines, forKey: habit)
            UserDefaults.standard.set(copy.lines, forKey: "front")
        }
        add(try await setter.body(copy.body))
        if copy.ink {
            var part = notebook
            part.pages = pages
            add(PDFDocument(data: await Studio.make { [part] in Export.pdf(part) }))
        }
        try Task.checkCancellation()
        let name = Self.fileName(copy.name)
        whole.documentAttributes = [PDFDocumentAttribute.titleAttribute: name]
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name + ".pdf")
        guard let data = whole.dataRepresentation() else { throw Trouble(text: "It couldn't be put together. Try again.") }
        try Disk.write(data, to: url)
        let tex = url.deletingPathExtension().appendingPathExtension("tex")
        try Disk.write(Data(await setter.file(copy.front ? copy.title : "", copy.lines, copy.body).utf8), to: tex)
        made = Made(url: url, document: PDFDocument(url: url) ?? whole, tex: tex)
        shown = true
    }

    /// Into the notebook's folder, instead of one with the same name that is there already.
    private func save(_ url: URL) {
        let folder = store[id]?.folder
        if Cloud.reads {
            progress = String(localized: "Saving it on Drive")
            return run {
                try await cloud.send(url, into: folder)
                dismiss()
            }
        }
        for old in store.documents(in: folder) where old.name == url.lastPathComponent { store.delete(.document(old.id)) }
        do {
            try store.take([url], into: folder)
            dismiss()
        } catch {
            trouble = error.localizedDescription
        }
    }

    private static func fileName(_ name: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        let clean = name.components(separatedBy: bad).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        let bare = clean.lowercased().hasSuffix(".pdf") ? String(clean.dropLast(4)) : clean
        return bare.isEmpty ? String(localized: "Notes") : String(bare.prefix(120))
    }

    /// Changes when one of the pages does.
    private static func mark(_ notebook: Notebook, _ pages: [UUID]) async -> String {
        await Task.detached {
            var sum = Insecure.MD5()
            for page in pages {
                if let print = notebook.print(page) { sum.update(data: Data("\(print.file) \(print.page)".utf8)) }
                sum.update(data: Disk.queue.sync { try? Data(contentsOf: Disk.ink(notebook.id, page)) } ?? Data())
            }
            return sum.finalize().map { String(format: "%02x", $0) }.joined()
        }.value
    }
}

/// The typed copy's LaTeX, to put something right by hand.
private struct TexView: View {
    @Binding var text: String
    @State private var draft = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TextEditor(text: $draft)
                .font(.system(.callout, design: .monospaced))
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .padding(.horizontal, 12)
                .navigationTitle("Typed text")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            text = draft
                            dismiss()
                        }
                    }
                }
        }
        .onAppear { draft = text }
    }
}
