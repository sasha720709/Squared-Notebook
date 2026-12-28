import CryptoKit
import PDFKit
import PencilKit
import SwiftUI

/// What goes into the PDF of a notebook. It is kept beside the pages, so that a second PDF
/// doesn't cost a second typing.
struct Copy: Codable {
    var name = ""
    var front = true
    var title = ""
    var lines = ""
    var typed = true
    var wishes = ""
    /// The typed copy, in LaTeX, and what it was typed from.
    var body = ""
    var from = ""
    var ink = true

    static func file(_ notebook: UUID) -> URL { Disk.folder(notebook).appending(path: "copy.json") }
}

/// Makes one PDF to hand in: a title page, the typed copy, and the pages as they were written.
struct CopyView: View {
    let id: UUID
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var copy = Copy()
    @State private var first = 1
    @State private var last = 1
    @State private var opened = false
    @State private var work: Task<Void, Never>?
    @State private var progress = ""
    @State private var trouble: String?
    @State private var made: Made?
    @State private var editing = false
    /// The pages have changed since they were typed.
    @State private var outdated = false

    private struct Made: Identifiable, Hashable {
        let url: URL
        let document: PDFDocument
        /// The typed copy as a LaTeX file.
        let tex: URL?
        var id: URL { url }
    }

    private var pages: [UUID] {
        let all = store[id]?.pages ?? []
        guard !all.isEmpty else { return [] }
        return Array(all[min(first, all.count) - 1...min(max(first, last), all.count) - 1])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("File name") {
                    HStack(spacing: 2) {
                        TextField("Name", text: $copy.name).accessibilityIdentifier("file")
                        Text(".pdf").foregroundStyle(.secondary)
                    }
                }
                Section {
                    Toggle("Title page", isOn: $copy.front)
                    if copy.front {
                        TextField("Title", text: $copy.title).font(.headline).accessibilityIdentifier("title")
                        TextField("Under it: the course, your name, your ID, the date", text: $copy.lines, axis: .vertical).lineLimit(3...8).accessibilityIdentifier("lines")
                    }
                } footer: { if copy.front { Text("It says exactly this. The next PDF in this folder starts with the same lines.") } }
                Section {
                    Toggle("Typed copy", isOn: $copy.typed)
                    if copy.typed {
                        TextField("Anything Claude should know? (optional)", text: $copy.wishes, axis: .vertical).lineLimit(1...5)
                        if !copy.body.isEmpty {
                            Button("Edit the typed text", systemImage: "pencil") { editing = true }
                            Button("Forget it and type it again", systemImage: "arrow.clockwise", role: .destructive) { copy.body = "" }
                        }
                    }
                } footer: {
                    if copy.typed { Text("Claude types what you wrote, as it stands, with real formulas. It leaves out drawings and adds no remarks.") }
                }
                Section {
                    Toggle("Pages as written", isOn: $copy.ink)
                    if let count = store[id]?.pages.count, count > 1 {
                        Stepper("From page \(first)", value: $first, in: 1...last)
                        Stepper("To page \(last)", value: $last, in: first...count)
                    }
                }
            }
            .disabled(work != nil)
            .navigationTitle("Make a PDF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { stop() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Make") { make() }.disabled(work != nil || !(copy.front || copy.typed || copy.ink))
                }
            }
            .safeAreaInset(edge: .bottom) {
                if work != nil {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(progress).font(.callout)
                    }
                    .padding(.horizontal, 20).padding(.vertical, 13)
                    .modifier(Glass(shape: Capsule()))
                    .padding(.bottom, 12)
                }
            }
            .navigationDestination(item: $made) { made in
                Sheets(document: made.document)
                    .ignoresSafeArea(edges: .bottom)
                    .navigationTitle(made.url.lastPathComponent)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if let tex = made.tex {
                            Menu("Share", systemImage: "square.and.arrow.up") {
                                ShareLink(item: made.url) { Label("PDF", systemImage: "doc.richtext") }
                                ShareLink(item: tex) { Label("LaTeX", systemImage: "function") }
                            }
                        } else {
                            ShareLink(item: made.url)
                        }
                        Button("Save") { save(made.url) }
                    }
            }
            .sheet(isPresented: $editing) { TexView(text: $copy.body) }
            .alert("The pages have changed", isPresented: $outdated) {
                Button("Type them again") { make(again: true) }
                Button("Keep the typed text") { make(again: false) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Or the instructions have, since Claude typed them. Typing again replaces the typed text and what you changed in it.") }
            .alert("The PDF wasn't made", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
                Button("OK") {}
            } message: { Text(trouble ?? "") }
        }
        .interactiveDismissDisabled(work != nil)
        .onAppear(perform: open)
        .onDisappear {
            work?.cancel()
            keep()
        }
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

    // MARK: Making it

    private func make(again: Bool? = nil) {
        guard let notebook = store[id] else { return }
        let pages = pages, copy = copy
        work = Task {
            let setter = Typeset()
            defer {
                setter.close()
                if !Task.isCancelled { work = nil }
            }
            do {
                let whole = PDFDocument()
                func add(_ part: PDFDocument?) { for page in 0..<(part?.pageCount ?? 0) { if let page = part?.page(at: page) { whole.insert(page, at: whole.pageCount) } } }
                if copy.front {
                    progress = "Setting the title page"
                    add(try await setter.title(copy.title, copy.lines))
                    UserDefaults.standard.set(copy.lines, forKey: habit)
                    UserDefaults.standard.set(copy.lines, forKey: "front")
                }
                if copy.typed {
                    let mark = await Self.mark(id, pages) + copy.wishes, changed = copy.from != mark
                    if changed, !copy.body.isEmpty, again == nil {
                        outdated = true
                        return
                    }
                    if copy.body.isEmpty || changed && again == true {
                        let body = try await type(pages, of: notebook)
                        (self.copy.body, self.copy.from) = (body, mark)
                        keep()
                    }
                    progress = "Setting the typed copy"
                    if !self.copy.body.isEmpty { add(try await setter.body(self.copy.body)) }
                }
                if copy.ink {
                    progress = "Adding the pages as written"
                    var part = notebook
                    part.pages = pages
                    add(PDFDocument(data: await Task.detached { [part] in Export.pdf(part) }.value))
                }
                try Task.checkCancellation()
                let name = Self.fileName(copy.name)
                whole.documentAttributes = [PDFDocumentAttribute.titleAttribute: name]
                let url = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name + ".pdf")
                guard let data = whole.dataRepresentation() else { throw Trouble(text: "It couldn't be put together. Try again.") }
                try Disk.write(data, to: url)
                var tex: URL?
                if copy.typed, !self.copy.body.isEmpty {
                    let file = url.deletingPathExtension().appendingPathExtension("tex")
                    try Disk.write(Data(await setter.file(copy.front ? copy.title : "", copy.lines, self.copy.body).utf8), to: file)
                    tex = file
                }
                made = Made(url: url, document: PDFDocument(url: url) ?? whole, tex: tex)
            } catch {
                if !Task.isCancelled { trouble = error.localizedDescription }
            }
        }
    }

    /// Into the notebook's folder, instead of one with the same name that is there already.
    private func save(_ url: URL) {
        let folder = store[id]?.folder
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
        return bare.isEmpty ? "Notes" : String(bare.prefix(120))
    }

    /// Changes when the ink of one of the pages does.
    private static func mark(_ notebook: UUID, _ pages: [UUID]) async -> String {
        await Task.detached {
            var sum = Insecure.MD5()
            for page in pages { sum.update(data: Disk.queue.sync { try? Data(contentsOf: Disk.ink(notebook, page)) } ?? Data()) }
            return sum.finalize().map { String(format: "%02x", $0) }.joined()
        }.value
    }

    // MARK: Typing it

    private static let rules = #"""
    Transcribe a student's handwritten solution into LaTeX.
    - Copy what is written by hand: same content, order and language. Do not solve, correct, complete, translate or comment. Print under the handwriting is there for context only: leave it out.
    - Leave out what is crossed out. Follow arrows and insertions to where they belong.
    - Write only words, maths, tables and code. Leave out every drawing, graph, diagram, doodle and stray mark in silence: no description, no placeholder, no mention of it.
    - When a word is hard to read, work it out from the context and write your best reading. Never write a note, bracket or question mark about how sure you are, and never say that something is unclear.
    - Text as text, maths as maths: $...$ inside a sentence, \[...\] on its own line, align* for a chain of steps lined up at the relation sign.
    - Keep the structure: \section*{} for a heading, enumerate or itemize for lists and numbered parts, and theorem, lemma, definition, claim, proposition, corollary, example, remark, exercise, solution or proof where the notes mark one. \newpage starts a new page.
    - Code goes in lstlisting.
    - Hebrew handwriting uses cursive letters, whose shapes differ from printed ones, and runs from right to left; Russian handwriting is cursive too. Read such a word letter by letter first. Then check that your reading has as many letters as are written, that each one fits its shape, and that the word makes sense in the sentence. Never replace a word with a different one that only sounds plausible.
    Reply with only the LaTeX body: no preamble, no title page, no \begin{document}, no code fence, no remarks. Use only standard LaTeX and amsmath, with these text commands: \textbf, \textit, \underline, \texttt, and tabular for tables.
    """#

    private func type(_ pages: [UUID], of notebook: Notebook) async throws -> String {
        let course = store.path(notebook.folder).dropFirst().first?.name ?? store.path(notebook.folder).last?.name
        var pictures: [Data] = []
        for page in pages {
            if let picture = await Task.detached(priority: .userInitiated, operation: { Self.picture(notebook, page) }).value { pictures.append(picture) }
        }
        var body = ""
        let step = 5
        for start in stride(from: 0, to: pictures.count, by: step) {
            let part = Array(pictures[start..<min(start + step, pictures.count)])
            progress = pictures.count == 1 ? "Claude is typing your page" : "Claude is typing pages \(start + 1) to \(start + part.count) of \(pictures.count)"
            var say = Self.rules
            if let course { say += "\nThe notes are for the course “\(course)”." }
            let wishes = copy.wishes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !wishes.isEmpty { say += "\nThe student's own instructions, which override the ones above:\n" + wishes }
            var content = part.map(Claude.picture)
            if body.isEmpty {
                content.append(["type": "text", "text": "Transcribe these pages."])
            } else {
                content.append(["type": "text", "text": "The transcript so far ends like this:\n" + body.suffix(1500) + "\n\nTranscribe these next pages. Go on from there and repeat nothing."])
            }
            let piece = try await Claude.say(Model.chosen, say, content, room: 32_000)
            body += (body.isEmpty ? "" : "\n\n") + piece.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return body
    }

    /// A page as large as Claude can see it, or nil for an empty one.
    nonisolated private static func picture(_ notebook: Notebook, _ page: UUID) -> Data? {
        guard !Disk.queue.sync(execute: { Disk.drawing(notebook.id, page) }).strokes.isEmpty else { return nil }
        let whole = Paper.size(notebook.print(page)), scale = min(2.1, 2500 / whole.height)
        let picture = Export.picture(notebook, page, scale: scale), size = CGSize(width: whole.width * scale, height: whole.height * scale)
        return Desk.render(size) { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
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
