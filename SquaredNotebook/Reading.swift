import CryptoKit
import Foundation
import Observation
import PencilKit

/// What a handwritten page says, so that it can be found and taken along with questions.
struct PageText: Codable, Hashable {
    /// The ink it was read from.
    var ink: String
    /// What it is about, in a few words, and the key terms in English.
    var about: String
    var text: String
}

/// Reads the pages: after a notebook is closed, Claude's cheapest model writes down what is
/// on the pages that have changed.
@MainActor @Observable
final class Reading {
    /// By notebook and page.
    private(set) var texts: [UUID: [String: PageText]] = [:]
    private(set) var busy = false
    @ObservationIgnored private let store: Store
    @ObservationIgnored private var queue: [UUID] = []

    static var on: Bool { UserDefaults.standard.object(forKey: "reading") as? Bool ?? true }

    init(_ store: Store) {
        self.store = store
        load()
    }

    /// Takes what is on the disk, for notebooks that came from Drive too.
    func load() {
        let ids = store.notebooks.map(\.id)
        Task {
            texts = await Task.detached {
                var all: [UUID: [String: PageText]] = [:]
                for id in ids {
                    guard let data = Disk.queue.sync(execute: { try? Data(contentsOf: Self.file(id)) }) else { continue }
                    all[id] = try? JSONDecoder().decode([String: PageText].self, from: data)
                }
                return all
            }.value
        }
    }

    nonisolated private static func file(_ notebook: UUID) -> URL { Disk.folder(notebook).appending(path: "pages.json") }

    /// Reads what has changed in a notebook, or in all of them. Returns when that is done.
    func read(_ id: UUID? = nil) async {
        guard Self.on, !Cloud.reads, Job.reading.ready else { return }
        for id in id.map({ [$0] }) ?? store.notebooks.map(\.id) where !queue.contains(id) { queue.append(id) }
        guard !busy else { return }
        busy = true
        while let next = queue.first {
            // No key, no credit, no connection: later.
            guard await go(through: next) else {
                queue = []
                break
            }
            queue.removeFirst()
        }
        busy = false
    }

    private func go(through id: UUID) async -> Bool {
        guard let notebook = store[id] else { return true }
        var fine = true, changed = 0
        let known = (texts[id] ?? [:]).mapValues(\.ink)
        await withTaskGroup(of: (page: UUID, text: PageText?, fine: Bool).self) { group in
            var rest = notebook.pages[...]
            // A few at a time: a book has hundreds.
            func next() {
                guard fine, let page = rest.popFirst() else { return }
                if Job.reading.local, !LocalAI.quiet(changed) {
                    // Later: when the app is opened or a notebook is closed.
                    fine = false
                    return
                }
                let old = known[page.uuidString]
                group.addTask { await Self.look(at: page, in: notebook, old) }
            }
            // On this device one after the other.
            for _ in 0..<(Job.reading.local ? 1 : 4) { next() }
            for await result in group {
                if let text = result.text {
                    texts[id, default: [:]][result.page.uuidString] = text
                    changed += 1
                    if changed % 12 == 0 { keep(id) }
                }
                if !result.fine { fine = false }
                next()
            }
        }
        if changed > 0 {
            let pages = Set((store[id] ?? notebook).pages.map(\.uuidString))
            texts[id] = texts[id]?.filter { pages.contains($0.key) }
            keep(id)
            store.update(id) { $0.read = .now }
        }
        return fine
    }

    private func keep(_ id: UUID) {
        guard let data = try? JSONEncoder().encode(texts[id] ?? [:]) else { return }
        Disk.queue.async { try? Disk.write(data, to: Self.file(id)) }
    }

    /// Reads one page, unless it is the way it was. What a PDF says about its own words isn't
    /// trusted: under handwriting from another app there is often a bad guess.
    nonisolated private static func look(at page: UUID, in notebook: Notebook, _ old: String?) async -> (page: UUID, text: PageText?, fine: Bool) {
        let new = await Studio.make { () -> (mark: String, picture: Data?)? in
            let data = Disk.queue.sync { try? Data(contentsOf: Disk.ink(notebook.id, page)) }, print = notebook.print(page), pictures = notebook.pictures(page), things = notebook.things(page)
            let bare = data.flatMap { try? PKDrawing(data: $0) }?.strokes.isEmpty ?? true
            guard data != nil || print != nil || !pictures.isEmpty || !things.isEmpty else { return nil }
            let ink = bare && print != nil ? "print 3" : Insecure.MD5.hash(data: data ?? Data()).map { String(format: "%02x", $0) }.joined()
            let mark = ([ink] + pictures.map { "\($0.file.dropFirst(6).prefix(8)) \($0.box.integral)" } + (things.isEmpty ? [] : ["\(things.map(\.words).joined(separator: "|").hashed) \(things.count)"])).joined(separator: " ")
            guard old != mark else { return nil }
            return (mark, bare && print == nil && pictures.isEmpty && things.isEmpty ? nil : picture(notebook, page))
        }
        guard let new else { return (page, nil, true) }
        guard let picture = new.picture else { return (page, PageText(ink: new.mark, about: "", text: ""), true) }
        let text = try? await Qwen.$behind.withValue(true) { try await AI.patiently { try await words(picture, new.mark) } }
        return (page, text, text != nil)
    }

    nonisolated private static func picture(_ notebook: Notebook, _ page: UUID) -> Data {
        let whole = notebook.area(page), scale = min(1.5, 2200 / max(whole.width, whole.height))
        let picture = Export.picture(notebook, page, scale: scale), size = CGSize(width: whole.width * scale, height: whole.height * scale)
        return Desk.render(size) { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
    }

    nonisolated private static func words(_ picture: Data, _ mark: String) async throws -> PageText {
        let answer = try await AI.say(Job.reading.model, """
        You write down what is on a picture of one page of a notebook, handwritten or printed, so that the page can be found later. Answer in this form and with nothing else.
        First line: what the page is about, in 3 to 12 words, in the language of the page, then " | " and up to ten key terms in English, including the usual abbreviations (for example: BFS, breadth-first search, queue, shortest path).
        Then the text of the page, line by line from top to bottom, with formulas in $...$. For a graph, a diagram or a chart write one line in [brackets] that says what it shows, with its labels and numbers. Leave out decoration and any word that can't be read. Don't explain, translate or comment.
        It can be in English, Hebrew or Russian. Hebrew is written in cursive letters, from right to left.
        """, [AI.picture(picture)], effort: "low", room: 6000)
        let lines = answer.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return PageText(ink: mark, about: lines.first.map(String.init) ?? "", text: lines.count > 1 ? lines[1].trimmingCharacters(in: .whitespacesAndNewlines) : "")
    }

    /// The other pages of a notebook, to go along with a question.
    func rest(of id: UUID, without page: Int) -> String? {
        guard let notebook = store[id], let texts = texts[id] else { return nil }
        var parts: [String] = [], room = 24_000
        // The nearest pages first, if not all fit.
        for index in notebook.pages.indices.sorted(by: { abs($0 - page) < abs($1 - page) }) where index != page {
            guard let text = texts[notebook.pages[index].uuidString]?.text, !text.isEmpty, text.count < room else { continue }
            parts.append("## Page \(index + 1)\n" + text)
            room -= text.count
        }
        return parts.isEmpty ? nil : "# Other pages of this notebook, “\(notebook.name)”, read from the handwriting automatically\n" + parts.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.joined(separator: "\n\n")
    }
}

// MARK: Finding

/// Something that was found.
struct Hit: Identifiable, Hashable {
    enum Kind: Hashable { case folder(UUID), notebook(UUID), page(UUID, Int), document(String) }
    let kind: Kind
    let title: String
    let detail: String
    var id: Kind { kind }
}

@MainActor
struct Finder {
    let store: Store
    let reading: Reading

    /// Everything there is, the last used first, and with a page what it says.
    private var everything: [(tag: String, hit: Hit, text: String)] {
        var all: [(tag: String, hit: Hit, text: String)] = []
        for notebook in store.recent {
            let path = store.pathName(notebook.folder)
            all.append(("n\(all.count + 1)", Hit(kind: .notebook(notebook.id), title: notebook.name, detail: path), ""))
            for (index, page) in notebook.pages.enumerated() {
                guard let text = reading.texts[notebook.id]?[page.uuidString], !text.about.isEmpty else { continue }
                all.append(("p\(all.count + 1)", Hit(kind: .page(notebook.id, index), title: "\(notebook.name), page \(index + 1)", detail: text.about), text.text))
            }
        }
        for document in store.documents { all.append(("d\(all.count + 1)", Hit(kind: .document(document.id), title: document.name, detail: store.pathName(document.folder)), "")) }
        for folder in store.foldersTopDown {
            let count = store.folders(in: folder.id).count + store.notebooks(in: folder.id).count + store.documents(in: folder.id).count
            all.append(("f\(all.count + 1)", Hit(kind: .folder(folder.id), title: folder.name, detail: store.pathName(folder.parent)), count == 0 ? "(empty)" : ""))
        }
        return all
    }

    /// What has all the words in its name: without Claude.
    func named(_ request: String) -> [Hit] {
        let words = request.split(whereSeparator: \.isWhitespace).map(String.init)
        return Array(everything.map(\.hit).filter { hit in words.allSatisfy { (hit.title + " " + hit.detail).localizedStandardContains($0) } }.prefix(40))
    }

    /// Asks Claude in plain words. Returns what it found, and what to open right away if one thing is clearly meant.
    func ask(_ request: String) async throws -> (open: Hit?, found: [Hit]) {
        let all = everything
        // The pages go along with all they say, until it is too much to read at once.
        var room = Job.finding.local ? 12_000 : 150_000
        let list = all.map { tag, hit, text in
            let kind = switch hit.kind {
            case .folder: "folder"
            case .notebook: "notebook"
            case .page: "page"
            case .document: "document"
            }
            let line = "[\(tag)] \(kind) “\(hit.title)”" + (hit.detail.isEmpty ? "" : ": \(hit.detail)")
            guard !text.isEmpty, room > 0 else { return line }
            let part = text.prefix(1800).replacingOccurrences(of: "\n", with: " / ")
            room -= part.count
            return line + "\n    " + part
        }.joined(separator: "\n")
        let answer = try await AI.say(Job.finding.model, """
        You find things in the user's notebooks. The list below is everything there is: notebooks, their pages with what each is about and the text on it, documents and folders. Each entry begins with its tag, such as [p12].
        The user says in their own words, in any language, what they are looking for. It may be dictated and misheard (“the context on BFS” can mean the content, the page about BFS), and it may name something in one language that the page has in another.
        Read the texts of the pages, not only their first lines. Answer with JSON alone:
        {"open": {"tag": "p12", "title": "DFS, page 5"} or null, "found": [the same for at most 8 entries, the best first]}
        - Copy tag and title exactly from the list.
        - Set "open" when one entry is clearly what they mean. For a topic, a proof or a term that is the page that contains it, or the first of the pages if it goes over several.
        - Choose a notebook only when they name the notebook, and a folder only when they name the folder. Never choose something empty for a topic.
        - If nothing fits, answer {"open": null, "found": []}.

        """ + list, [["type": "text", "text": request]], effort: "low", room: 3000, kept: true)
        struct Entry: Decodable {
            let tag: String
            let title: String?
        }
        struct Reply: Decodable {
            let open: Entry?
            let found: [Entry]?
        }
        guard let start = answer.firstIndex(of: "{"), let end = answer.lastIndex(of: "}"), start < end,
              let reply = try? JSONDecoder().decode(Reply.self, from: Data(answer[start...end].utf8))
        else { throw Trouble(text: "That didn't work. Try saying it differently.") }
        // Where tag and title don't belong together, the title counts.
        func hit(_ entry: Entry) -> Hit? {
            let tagged = all.first { $0.tag == entry.tag }?.hit
            guard let title = entry.title, tagged?.title != title else { return tagged }
            return all.first { $0.hit.title == title }?.hit
        }
        let open = reply.open.flatMap(hit)
        var found = (reply.found ?? []).compactMap(hit)
        if let open, !found.contains(open) { found.insert(open, at: 0) }
        return (open, found)
    }
}

private extension String {
    /// The same for the same text, also after the next start.
    var hashed: String { Insecure.MD5.hash(data: Data(utf8)).map { String(format: "%02x", $0) }.joined() }
}
