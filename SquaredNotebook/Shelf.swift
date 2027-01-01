import PDFKit
import UIKit

/// Everything else the user has, for the questions: the AI sees a list of it and opens what
/// it needs. So a question costs more only when something was opened for it.
@MainActor
struct Shelf {
    let store: Store
    let cloud: Cloud
    let reading: Reading
    /// The notebook that is open.
    let id: UUID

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

    /// The things in the same folder come first, then the last used.
    private var things: [(tag: String, thing: Thing, near: Bool)] {
        let folder = store[id]?.folder, books = store.recent.filter { $0.id != id }
        let papers = store.documents.filter { !$0.brief && !$0.isText && ($0.type == "application/pdf" || Papers.slides(URL(filePath: $0.name))) }
        let near = books.filter { $0.folder == folder }, far = books.filter { $0.folder != folder }
        // The numbers go by when something was made, so they stay the same from question to question.
        let number = Dictionary(uniqueKeysWithValues: store.notebooks.map(\.id).enumerated().map { ($1, $0 + 1) })
        return near.map { ("n\(number[$0.id] ?? 0)", .notebook($0), true) } + papers.enumerated().map { ("d\($0 + 1)", .document($1), $1.folder == folder) } + far.map { ("n\(number[$0.id] ?? 0)", .notebook($0), false) }
    }

    /// What goes along with a question besides the open page: the course first, then the other pages.
    static func along(_ id: UUID, at page: Int, for question: String = "", _ store: Store, _ cloud: Cloud, _ reading: Reading) -> (names: [String], texts: [String]) {
        var (names, course) = cloud.knowledge(id)
        var texts = course.isEmpty ? [] : [course]
        if let list = Shelf(store: store, cloud: cloud, reading: reading, id: id).list {
            names.append(String(localized: "your other notebooks"))
            texts.append(list)
        }
        if let rest = reading.rest(of: id, without: page, for: question) {
            names.append(String(localized: "the rest of this notebook"))
            texts.append(rest)
        }
        return (names, texts)
    }

    /// What there is, with what each page nearby is about.
    var list: String? {
        var lines: [String] = [], room = 16_000
        for (tag, thing, near) in things {
            guard room > 0 else { break }
            var line: String
            switch thing {
            case .document(let document): line = "[\(tag)] document “\(document.name)”" + place(document.folder)
            case .notebook(let notebook):
                line = "[\(tag)] notebook “\(notebook.name)”, \(notebook.pages.count) pages" + place(notebook.folder)
                let about = notebook.pages.enumerated().compactMap { index, page in
                    (reading.texts[notebook.id]?[page.uuidString]?.about).flatMap { $0.isEmpty ? nil : "\(index + 1) \($0.split(separator: "|")[0].trimmingCharacters(in: .whitespaces))" }
                }
                if !about.isEmpty { line += ": " + about.prefix(near ? 80 : 2).joined(separator: "; ") }
            }
            room -= line.count
            lines.append(line)
        }
        guard !lines.isEmpty else { return nil }
        return "# What else the user has in the app\nWhen a question is about one of these, or needs what a lecture or a sheet says, open it with the tools, without asking and without announcing it. Say in the answer where it is from, with the page. Otherwise leave them closed.\n" + lines.joined(separator: "\n")
    }

    private func place(_ folder: UUID?) -> String {
        let path = store.pathName(folder)
        return path.isEmpty ? "" : " in “\(path)”"
    }

    private func thing(_ input: [String: Any]) -> Thing? {
        let tag = (input["item"] as? String ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        if tag == "this" { return store[id].map { .notebook($0) } }
        return things.first { $0.tag == tag }?.thing
    }

    /// What is being done, to be shown.
    func title(_ input: [String: Any]) -> String { String(localized: "Reading “\(thing(input)?.name ?? "")”…") }

    func look(_ tool: String, _ input: [String: Any]) async -> [[String: Any]] {
        func say(_ text: String) -> [[String: Any]] { [["type": "text", "text": text]] }
        // Nobody has a million pages, and with the largest number there is, one more would close the app.
        func number(_ key: String) -> Int? { (input[key] as? NSNumber).map { max(-1_000_000, min($0.intValue, 1_000_000)) } }
        guard let thing = thing(input) else { return say("There is no item with this tag. Take one from the list.") }
        do {
            switch thing {
            case .notebook(let notebook):
                if tool == "look" {
                    guard let page = number("page"), notebook.pages.indices.contains(page - 1) else { return say("It has pages 1 to \(notebook.pages.count).") }
                    return [AI.picture(await Studio.make { Self.picture(notebook, notebook.pages[page - 1]) })]
                }
                return say(await text(notebook, number("from"), number("to")))
            case .document(let document):
                let file = try cloud.file(document), pdf = try await Papers.read(file).pdf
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
            return Self.gather(notebook.pages.count, from, to) { index in
                let page = notebook.pages[index]
                if let text = known[page.uuidString]?.text, !text.isEmpty { return text }
                guard let print = notebook.print(page) else { return nil }
                if papers[print.file] == nil { papers[print.file] = PDFDocument(url: Papers.file(notebook.id, print.file)) }
                return papers[print.file]?.page(at: print.page)?.string
            }
        }
    }

    /// The pages asked for, as far as there is room. Many pages take a moment, and somebody may be writing.
    nonisolated private static func gather(_ count: Int, _ from: Int?, _ to: Int?, _ text: (Int) -> String?) -> String {
        guard count > 0 else { return "It has no pages." }
        let first = min(max(from ?? 1, 1), count), last = min(max(to ?? count, first), count)
        var parts: [String] = [], room = 60_000
        for page in first...last {
            let text = (text(page - 1) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.count < room else {
                parts.append("There was no room for pages \(page) to \(last). Read them separately if you need them.")
                break
            }
            room -= text.count
            parts.append("## Page \(page) of \(count)\n" + (text.isEmpty ? "(No text. Look at the picture if it may matter.)" : text))
        }
        return parts.joined(separator: "\n\n")
    }

    nonisolated private static func picture(_ notebook: Notebook, _ page: UUID) -> Data {
        let whole = notebook.area(page), scale = min(1.6, 2300 / max(whole.width, whole.height)), size = CGSize(width: whole.width * scale, height: whole.height * scale)
        let picture = Export.picture(notebook, page, scale: scale)
        return Desk.render(size) { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
