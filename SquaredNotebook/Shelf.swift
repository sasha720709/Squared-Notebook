import CryptoKit
import PDFKit
import UIKit

/// Everything else the user has, for the questions: the AI sees a list of it and opens what
/// it needs. So a question costs more only when something was opened for it. What it can do with it is in Hands.swift.
@MainActor
struct Shelf {
    let store: Store
    let cloud: Cloud
    let reading: Reading
    /// The notebook that is open. From outside there may be none.
    let id: UUID?
    let tags: Tags
    /// What it was shown of the open page.
    var sight: Sight?
    /// Where the AI looks over what it has written, if it can.
    var proofs: Proofs?
    /// Where new things go if no notebook is open: the folder on the screen.
    var spot: UUID?
    /// The list says when each thing was changed or came, for “the PDFs from today”.
    var dated = false
    /// Hears what was done, and what is to be opened after the answer.
    var did: @MainActor (Deed) -> Void = { _ in }
    var goes: @MainActor (Goal) -> Void = { _ in }
    /// For what closes the open notebook: it waits until the answer is there.
    var ends: @MainActor (@escaping @MainActor () -> Void) -> Void = { $0() }
    /// Puts everything in order, with what the user wants of it. It goes on by itself, in the bar at the bottom.
    var tidies: (@MainActor (String) -> Void)?

    /// What each tag of the list means. It stays so until the answer is there, whatever is written, moved or made in
    /// the meantime: otherwise something else would be moved.
    @MainActor
    final class Tags {
        /// In the order of the list.
        fileprivate(set) var all: [(tag: String, item: Item, near: Bool)] = []
        private var made = 0
        /// From outside a chat goes on for days: there a tag comes from the thing itself, and never means another one.
        let lasting: Bool
        fileprivate init(lasting: Bool) { self.lasting = lasting }

        fileprivate static func own(_ item: Item) -> String {
            let sign = switch item { case .folder: "f"; case .notebook: "n"; case .document: "d" }
            return sign + SHA256.hash(data: Data(item.id.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined()
        }

        /// Another thing has taken its place.
        func move(_ old: Item, to new: Item) { for at in all.indices where all[at].item == old { all[at].item = new } }

        /// Something new, or something that isn't in the list.
        func tag(_ item: Item) -> String {
            if let known = all.first(where: { $0.item == item }) { return known.tag }
            made += 1
            let new = lasting ? Self.own(item) : "x\(made)"
            all.append((new, item, false))
            return new
        }
    }

    init(store: Store, cloud: Cloud, reading: Reading, id: UUID?, lasting: Bool = false) {
        (self.store, self.cloud, self.reading, self.id, tags) = (store, cloud, reading, id, Tags(lasting: lasting))
        let folder = id.flatMap { store[$0] }?.folder, books = store.recent.filter { $0.id != id }
        let near = books.filter { $0.folder == folder }, far = books.filter { $0.folder != folder }
        // The numbers go by when something was made, so they stay the same from question to question.
        let number = Dictionary(uniqueKeysWithValues: store.notebooks.map(\.id).enumerated().map { ($1, $0 + 1) })
        // Those of the same folder come first, then the last used.
        if let id { tags.all = [("this", .notebook(id), true)] }
        tags.all += store.foldersTopDown.enumerated().map { ("f\($0 + 1)", .folder($1.id), $1.id == folder) }
        tags.all += near.map { ("n\(number[$0.id] ?? 0)", .notebook($0.id), true) }
        tags.all += store.documents.filter { !$0.brief }.enumerated().map { ("d\($0 + 1)", .document($1.id), $1.folder == folder) }
        tags.all += far.map { ("n\(number[$0.id] ?? 0)", .notebook($0.id), false) }
        if lasting { tags.all = tags.all.map { (Tags.own($0.item), $0.item, $0.near) } }
    }

    nonisolated static let tools: [[String: Any]] = {
        let item: [String: Any] = ["type": "string", "description": "The tag of the notebook or document in the list, such as n3 or d1"]
        return [
            ["name": "read", "description": "Returns the text of pages of one of the user's other notebooks, slides or documents. Handwriting and slides were read automatically, and drawings are only described or missing.",
             "input_schema": ["type": "object", "properties": ["item": item, "from": ["type": "integer", "description": "The first page, counted from 1"], "to": ["type": "integer", "description": "The last page"]], "required": ["item"]]],
            ["name": "look", "description": "Returns a picture of one page. It costs the user more than the text: use it for a drawing, a graph or a table, or where the text is missing or unclear.",
             "input_schema": ["type": "object", "properties": ["item": item, "page": ["type": "integer", "description": "The page, counted from 1"]], "required": ["item", "page"]]],
        ]
    }()

    private enum Thing {
        case notebook(Notebook)
        case document(Document)
        var name: String { switch self { case .notebook(let one): one.name; case .document(let one): one.name } }
    }

    /// What goes along with a question besides the open page: the course first, then the other pages.
    static func along(_ id: UUID, at page: Int, _ store: Store, _ cloud: Cloud, _ reading: Reading) -> (names: [String], texts: [String]) {
        Shelf(store: store, cloud: cloud, reading: reading, id: id).along(at: page)
    }

    func along(at page: Int, for question: String = "") -> (names: [String], texts: [String]) {
        guard let id else { return ([], []) }
        var (names, course) = cloud.knowledge(id)
        var texts = course.isEmpty ? [] : [course]
        if let list {
            names.append(String(localized: "your other notebooks"))
            texts.append(list)
        }
        if let rest = reading.rest(of: id, without: page, for: question) {
            names.append(String(localized: "the rest of this notebook"))
            texts.append(rest)
        }
        if let book = store[id] {
            let said = book.pages.indices.compactMap { at -> String? in
                let said = book.comments(book.pages[at])
                return said.isEmpty ? nil : "# Page \(at + 1) of this notebook\n" + said
            }.joined(separator: "\n\n").prefix(Job.answers.local ? 2000 : 8000)
            // With the last text: of these, only four may be kept ready.
            if !said.isEmpty { texts.append((texts.popLast().map { $0 + "\n\n" } ?? "") + said) }
        }
        return (names, texts)
    }

    /// What there is, with what each page nearby is about.
    var list: String? {
        // The one on this device has no tools: folders and files that it can't open are of no use to it.
        let able = tags.lasting || !Job.answers.model.here, all = tags.all.filter { $0.tag != "this" }
        var lines: [String] = [], room = 16_000, left = 0
        for (tag, item, near) in all {
            guard room > 0 else {
                left += 1
                continue
            }
            var line: String
            switch item {
            case .folder(let id):
                guard able, let folder = store.folder(id) else { continue }
                line = "[\(tag)] folder “\(folder.name)”" + place(folder.parent)
            case .document(let id):
                guard let document = store.document(id), able || !document.isText else { continue }
                line = "[\(tag)] document “\(document.name)”" + place(document.folder)
                if dated, let came = try? cloud.file(document).resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate { line += ", came \(Self.day(came))" }
            case .notebook(let id):
                guard let notebook = store[id] else { continue }
                line = "[\(tag)] notebook “\(notebook.name)”, \(notebook.pages.count) pages" + place(notebook.folder)
                if !notebook.isBoard, !notebook.isCanvas, let cover = CoverArt(notebook.cover) { line += ", cover \(cover.said)" }
                if dated { line += (notebook.quick == true ? ", a quick note" : "") + ", changed \(Self.day(notebook.changed))" }
                let about = notebook.pages.enumerated().compactMap { index, page in
                    (reading.texts[notebook.id]?[page.uuidString]?.about).flatMap { $0.isEmpty ? nil : "\(index + 1) \($0.split(separator: "|")[0].trimmingCharacters(in: .whitespaces))" }
                }
                if !about.isEmpty { line += ": " + about.prefix(near ? 80 : 2).joined(separator: "; ") }
            }
            room -= line.count
            lines.append(line)
        }
        guard !lines.isEmpty else { return nil }
        if left > 0, able { lines.append("And \(left) more, which find looks through too.") }
        if tags.lasting || id == nil { return lines.joined(separator: "\n") }
        return "# What else the user has in the app\nWhen a question is about one of these, or needs what a lecture or a sheet says, open it with the tools, without asking and without announcing it. Say in the answer where it is from, with the page. Otherwise leave them closed.\n" + lines.joined(separator: "\n")
    }

    /// What goes along with a request on the home screen.
    var surroundings: String {
        "Today is \(Self.day(.now)). The user is " + (spot.flatMap { store.folder($0) } == nil ? "on the main page" : "in the folder “\(store.pathName(spot))”")
            + ".\n# Everything in the app\n" + (list ?? "There is nothing in it yet.")
    }

    private static func day(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private func place(_ folder: UUID?) -> String {
        let path = store.pathName(folder)
        return path.isEmpty ? "" : " in “\(path)”"
    }

    /// What a tag means, if that is still there.
    func item(_ tag: Any?) -> Item? {
        let tag = (tag as? String ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        guard let item = tags.all.first(where: { $0.tag == tag })?.item ?? (tag == "this" ? id.map { .notebook($0) } : nil) else { return nil }
        let there = switch item {
        case .folder(let id): store.folder(id) != nil
        case .notebook(let id): store[id] != nil
        case .document(let id): store.document(id) != nil
        }
        return there ? item : nil
    }

    private func thing(_ input: [String: Any]) -> Thing? {
        switch item(input["item"]) {
        case .notebook(let id): store[id].map { .notebook($0) }
        case .document(let id): store.document(id).map { .document($0) }
        default: nil
        }
    }

    /// What is being done, to be shown.
    func title(_ input: [String: Any]) -> String { String(localized: "Reading “\(thing(input)?.name ?? "")”…") }

    func look(_ tool: String, _ input: [String: Any]) async -> [[String: Any]] {
        func say(_ text: String) -> [[String: Any]] { [["type": "text", "text": text]] }
        func number(_ key: String) -> Int? { (input[key] as? NSNumber)?.intValue }
        guard let thing = thing(input) else { return say("There is no item with this tag. Take one from the list.") }
        do {
            switch thing {
            case .notebook(let notebook):
                if tool == "look" {
                    guard let page = number("page"), notebook.pages.indices.contains(page - 1) else { return say("It has pages 1 to \(notebook.pages.count).") }
                    let said = notebook.comments(notebook.pages[page - 1])
                    return (said.isEmpty ? [] : say(said)) + [AI.picture(await Studio.make { Self.picture(notebook, notebook.pages[page - 1]) })]
                }
                return say(await text(notebook, number("from"), number("to")))
            case .document(let document):
                // What was typed here is there as LaTeX, with its formulas.
                if tool == "read", let typed = Typed.of(document.id) { return say(String(typed.body.prefix(60_000))) }
                let file = try cloud.file(document)
                if document.isText { return say(String(String(decoding: try await Studio.ask { Result { try Data(contentsOf: file, options: .mappedIfSafe) } }.get().prefix(400_000), as: UTF8.self).prefix(60_000))) }
                let jupyter = file.pathExtension.lowercased() == "ipynb" ? await Typeset.jupyter(file)?.dataRepresentation() : nil
                let pdf = if let jupyter { jupyter } else { try await Papers.read(file).pdf }
                guard let pages = PDFDocument(data: pdf), pages.pageCount > 0 else { return say("It can't be opened.") }
                if tool == "look" {
                    guard let page = number("page"), let one = pages.page(at: page - 1) else { return say("It has pages 1 to \(pages.pageCount).") }
                    // All pages of a document may be asked for in one go, while somebody is writing.
                    return [AI.picture(await Studio.ask {
                        withExtendedLifetime(pages) {
                            let box = one.bounds(for: .cropBox), scale = 1500 / max(box.width, box.height, 1)
                            let picture = one.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .cropBox)
                            return Desk.render(picture.size) { _ in picture.draw(at: .zero) }
                        }
                    })]
                }
                let from = number("from"), to = number("to")
                return say(await Studio.ask { withExtendedLifetime(pages) { Self.gather(pages.pageCount, from, to) { pages.page(at: $0)?.string } } })
            }
        } catch { return say("It can't be opened: " + error.localizedDescription) }
    }

    private func text(_ notebook: Notebook, _ from: Int?, _ to: Int?) async -> String {
        // Slides that have only just come in are read first.
        if Reading.on, !Phone.here, notebook.pages.contains(where: { reading.texts[notebook.id]?[$0.uuidString] == nil }) {
            Task { await reading.read(notebook.id) }
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(0.5))
                if Task.isCancelled || !reading.busy { break }
            }
        }
        let known = reading.texts[notebook.id] ?? [:]
        return await Studio.ask {
            var papers: [String: PDFDocument] = [:]
            return Self.gather(notebook.pages.count, from, to, more: { notebook.comments(notebook.pages[$0]) }) { index in
                let page = notebook.pages[index]
                if let text = known[page.uuidString]?.text, !text.isEmpty { return text }
                guard let print = notebook.print(page) else { return nil }
                if papers[print.file] == nil { papers[print.file] = PDFDocument(url: Papers.file(notebook.id, print.file)) }
                return papers[print.file]?.page(at: print.page)?.string
            }
        }
    }

    /// The pages asked for, as far as there is room. Many pages take a moment, and somebody may be writing.
    nonisolated static func gather(_ count: Int, _ from: Int?, _ to: Int?, more: (Int) -> String = { _ in "" }, _ text: (Int) -> String?) -> String {
        guard count > 0 else { return "It has no pages." }
        let first = min(max(from ?? 1, 1), count), last = min(max(to ?? count, first), count)
        var parts: [String] = [], room = 60_000
        for page in first...last {
            let text = (text(page - 1) ?? "").trimmingCharacters(in: .whitespacesAndNewlines), more = more(page - 1)
            guard text.count + more.count < room else {
                parts.append("There was no room for pages \(page) to \(last). Read them separately if you need them.")
                break
            }
            room -= text.count + more.count
            parts.append("## Page \(page) of \(count)\n" + (text.isEmpty ? "(No text. Look at the picture if it may matter.)" : text) + (more.isEmpty ? "" : "\n\n" + more))
        }
        return parts.joined(separator: "\n\n")
    }

    nonisolated private static func picture(_ notebook: Notebook, _ page: UUID) -> Data {
        let whole = notebook.area(page), scale = min(1.6, 2300 / max(whole.width, whole.height)), size = CGSize(width: whole.width * scale, height: whole.height * scale)
        let picture = Export.picture(notebook, page, scale: scale)
        return Desk.render(size) { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
