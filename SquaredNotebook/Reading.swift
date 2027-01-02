import CryptoKit
import Foundation
import Observation
import PDFKit
import PencilKit

/// What a handwritten page says, so that it can be found and taken along with questions.
struct PageText: Codable, Hashable {
    /// The ink it was read from.
    var ink: String
    /// What it is about, in a few words, and the key terms in English.
    var about: String
    var text: String
    /// All that the handwriting could say, as it is read on the device: only to be searched.
    var found: String?
    /// There is nothing to read on it, and it was seen with all its ink.
    var bare: Bool?

    /// An AI saw nothing on it. Until build 242 its picture could have been without the ink, see `Nib`.
    var doubtful: Bool { bare == nil && text.isEmpty && !about.isEmpty && !ink.hasPrefix("own ") }
    var searched: String { about + "\n" + text + "\n" + (found ?? "") }
}

/// Reads the pages that have changed after a notebook is closed: the device itself what it can, and then
/// the AI that was chosen for it, which also understands formulas and drawings.
@MainActor @Observable
final class Reading {
    /// By notebook and page.
    private(set) var texts: [UUID: [String: PageText]] = [:]
    private(set) var busy = false
    @ObservationIgnored private let store: Store
    @ObservationIgnored private var queue: [UUID] = []
    /// A quick note that waits for its name. What is being read makes way for it after the page it is at.
    @ObservationIgnored private var hurry: UUID?
    /// Before what was read is here, every page would seem new.
    @ObservationIgnored private var loading: Task<Void, Never>?

    static var on: Bool { UserDefaults.standard.object(forKey: "reading") as? Bool ?? true }

    init(_ store: Store) {
        self.store = store
        load()
    }

    /// Takes what is on the disk, for notebooks that came from iCloud too.
    func load() {
        let ids = store.notebooks.map(\.id)
        loading = Task {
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

    /// Until what was read before is here.
    func loaded() async { await loading?.value }

    nonisolated private static func file(_ notebook: UUID) -> URL { Disk.folder(notebook).appending(path: "pages.json") }

    /// Reads what has changed in a notebook, or in all of them. Returns when that is done.
    func read(_ id: UUID? = nil) async {
        add(id)
        await run()
    }

    /// Whether it is still to be read, or is being read.
    func waits(_ id: UUID) -> Bool { queue.contains(id) }

    /// Puts it in line, without reading yet.
    func add(_ id: UUID? = nil) {
        guard !Phone.here else { return }
        if let id {
            if store[id]?.quick == true { hurry = id }
            // The one that was just closed comes next, before the rest of the library.
            if queue.first != id || !busy {
                queue.removeAll { $0 == id }
                queue.insert(id, at: busy ? min(1, queue.count) : 0)
            }
        } else { for id in store.notebooks.map(\.id) where !queue.contains(id) { queue.append(id) } }
    }

    func run() async {
        guard !Phone.here, !busy else { return }
        busy = true
        await loading?.value
        while var next = queue.first {
            if let first = hurry {
                hurry = nil
                if first != next, let at = queue.firstIndex(of: first) {
                    queue.insert(queue.remove(at: at), at: 0)
                    next = first
                }
            }
            // No key, no credit, no connection: later.
            guard await go(through: next) else {
                queue = []
                break
            }
            // Another one is in a hurry: this one goes on after it.
            if let first = hurry, first != next { continue }
            queue.removeAll { $0 == next }
        }
        (busy, hurry) = (false, nil)
        // What was read and written since goes along.
        Vault.shared.later()
    }

    private func go(through id: UUID) async -> Bool {
        guard let notebook = store[id] else { return true }
        var fine = true, changed = 0
        // Without an AI the words are still found.
        let smart = Self.on && Job.reading.ready && (notebook.moved != true || notebook.seen != nil) && !Guide.fresh(notebook)
        let known = (texts[id] ?? [:]).mapValues { smart && $0.doubtful ? "" : $0.ink }
        await withTaskGroup(of: (page: UUID, text: PageText?, fine: Bool).self) { group in
            var rest = notebook.pages[...], aside = false
            // A few at a time: a book has hundreds.
            func next() {
                guard fine, !aside, let page = rest.popFirst() else { return }
                if smart, Job.reading.local, !LocalAI.quiet(changed, note: notebook.quick == true) {
                    // Later: when the app is opened or a notebook is closed.
                    fine = false
                    return
                }
                let old = known[page.uuidString]
                group.addTask { await Self.look(at: page, in: notebook, old, smart) }
            }
            // On this device one after the other.
            for _ in 0..<(smart && Job.reading.local ? 1 : 4) { next() }
            for await result in group {
                if var text = result.text {
                    if text.text.isEmpty { text.bare = true }
                    texts[id, default: [:]][result.page.uuidString] = text
                    changed += 1
                    if changed % 12 == 0 { keep(id) }
                }
                if !result.fine { fine = false }
                // A quick note is waiting: this one goes on after it.
                if let hurry, hurry != id { aside = true }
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
    nonisolated private static func look(at page: UUID, in notebook: Notebook, _ old: String?, _ smart: Bool) async -> (page: UUID, text: PageText?, fine: Bool) {
        let new = await Studio.make { () -> (mark: String, picture: Data?, ink: PKDrawing?, print: String?)? in
            let data = Disk.queue.sync { try? Data(contentsOf: Disk.ink(notebook.id, page)) }, print = notebook.print(page), pictures = notebook.pictures(page), things = notebook.things(page).filter { $0.comment == nil }
            let bare = data.flatMap { try? PKDrawing(data: $0) }?.strokes.isEmpty ?? true
            guard data != nil || print != nil || !pictures.isEmpty || !things.isEmpty else { return nil }
            let ink = bare && print != nil ? "print 3" : Insecure.MD5.hash(data: data ?? Data()).map { String(format: "%02x", $0) }.joined()
            let mark = ([ink] + pictures.map { "\($0.file.dropFirst(6).prefix(8)) \($0.box.integral)" } + (things.isEmpty ? [] : ["\(things.map(\.words).joined(separator: "|").hashed) \(things.count)"])).joined(separator: " ")
            // What an AI has read is better than what is read here.
            guard old != mark, smart || old != own + mark else { return nil }
            let empty = bare && print == nil && pictures.isEmpty && things.isEmpty
            let words = things.map(\.words).filter { !$0.isEmpty }
            let printed = print.flatMap { print in PDFDocument(url: Papers.file(notebook.id, print.file))?.page(print.page)?.string }
            return (mark, empty || !smart ? nil : picture(notebook, page), empty ? nil : data.flatMap { try? PKDrawing(data: $0) }, empty ? nil : (words + [printed ?? ""]).joined(separator: "\n"))
        }
        guard let new else { return (page, nil, true) }
        if let picture = new.picture, let text = try? await Qwen.$behind.withValue(true, operation: { try await AI.patiently { try await words(picture, new.mark) } }) { return (page, text, true) }
        // No AI, or it can't be reached.
        let fine = new.picture == nil
        guard fine || old != own + new.mark else { return (page, nil, false) }
        var read: (text: String, all: String)?
        if let ink = new.ink { read = await Handwriting.shared.read(ink) }
        let text = [read?.text ?? "", new.print ?? ""].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let first = text.split(whereSeparator: \.isNewline).first.map { String($0.prefix(70)) } ?? ""
        return (page, PageText(ink: (smart && fine ? "" : own) + new.mark, about: first, text: text, found: read?.all), fine)
    }

    /// Before the mark of a page that no AI has read yet, with the languages it was read in.
    nonisolated private static var own: String { "own " + Handwriting.languages.sorted().joined(separator: ",") + " " }

    /// The first page of a note that has something on it, for whoever names it.
    nonisolated static func first(_ notebook: Notebook) async -> Data? {
        await Studio.make {
            for page in notebook.pages {
                let more = notebook.print(page) != nil || !notebook.pictures(page).isEmpty || notebook.things(page).contains { $0.comment == nil }
                if more || !Disk.queue.sync(execute: { Disk.drawing(notebook.id, page) }).strokes.isEmpty { return picture(notebook, page) }
            }
            return nil
        }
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

    /// The other pages of a notebook, to go along with a question: those beside the open one, and those that
    /// the index finds for it. Of the rest only what they are about, so that a question stays cheap.
    func rest(of id: UUID, without page: Int, for question: String) -> String? {
        guard let notebook = store[id], let texts = texts[id] else { return nil }
        let all = notebook.pages.enumerated().compactMap { index, key in texts[key.uuidString].flatMap { $0.text.isEmpty ? nil : (index: index, text: $0) } }
        let others = all.filter { $0.index != page }, open = all.first { $0.index == page }?.text.text ?? ""
        guard !others.isEmpty else { return nil }
        let asked = WordIndex.rank(others.map(\.text.searched), question), near = WordIndex.rank(others.map(\.text.searched), String(open.prefix(1500)))
        let order = others.indices.sorted { one, two in
            func points(_ at: Int) -> Double { asked[at] * 3 + near[at] + (abs(others[at].index - page) == 1 ? 1000 : 0) }
            return points(one) > points(two)
        }
        var taken: Set<Int> = [], room = Job.answers.local ? 5000 : 9000
        for at in order where others[at].text.text.count < room {
            taken.insert(at)
            room -= others[at].text.text.count
        }
        var parts = ["# Other pages of this notebook, “\(notebook.name)”, read from the handwriting automatically"]
        parts += others.indices.filter(taken.contains).map { "## Page \(others[$0].index + 1)\n" + others[$0].text.text }
        let left = others.indices.filter { !taken.contains($0) }.map { "\(others[$0].index + 1) \(others[$0].text.about.split(separator: "|").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "")" }
        if !left.isEmpty {
            parts.append((Job.answers.local ? "Its pages that are not here: " : "Its pages that are not here. If one of them matters, open it with the tools; the tag of this notebook is “this”: ") + String(left.joined(separator: "; ").prefix(5000)))
        }
        return parts.joined(separator: "\n\n")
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
    var book: UUID? {
        switch kind {
        case .notebook(let id), .page(let id, _): id
        default: nil
        }
    }
}

@MainActor
struct Finder {
    let store: Store
    let reading: Reading

    /// Everything there is, the last used first, and with a page what it says.
    private var everything: [(tag: String, hit: Hit, text: String, more: String)] {
        var all: [(tag: String, hit: Hit, text: String, more: String)] = []
        for notebook in store.recent {
            let path = store.pathName(notebook.folder)
            all.append(("n\(all.count + 1)", Hit(kind: .notebook(notebook.id), title: notebook.name, detail: path), "", ""))
            // The words of a note needn't be read by an AI first.
            if notebook.isNote {
                all[all.count - 1].hit = Hit(kind: .notebook(notebook.id), title: notebook.name, detail: path.isEmpty ? String(notebook.said.prefix(90)) : path)
                all[all.count - 1].text = notebook.typed
                if reading.texts[notebook.id] == nil { continue }
            }
            for (index, page) in notebook.pages.enumerated() {
                let text = reading.texts[notebook.id]?[page.uuidString], said = notebook.things(page).filter { $0.comment != nil }.map(\.words).joined(separator: "\n")
                let about = text.flatMap { $0.about.isEmpty ? nil : $0.about } ?? String(said.prefix(70))
                guard !about.isEmpty else { continue }
                all.append(("p\(all.count + 1)", Hit(kind: .page(notebook.id, index), title: String(localized: "\(notebook.name), page \(index + 1)"), detail: about), (text?.text ?? "") + (said.isEmpty ? "" : "\n" + said), text?.found ?? ""))
            }
        }
        for document in store.documents { all.append(("d\(all.count + 1)", Hit(kind: .document(document.id), title: document.name, detail: store.pathName(document.folder)), "", "")) }
        for folder in store.foldersTopDown {
            let count = store.folders(in: folder.id).count + store.notebooks(in: folder.id).count + store.documents(in: folder.id).count
            all.append(("f\(all.count + 1)", Hit(kind: .folder(folder.id), title: folder.name, detail: store.pathName(folder.parent)), count == 0 ? "(empty)" : "", ""))
        }
        return all
    }

    /// What has the words in its name, and then the pages that say them: without an AI, and beside what moves on the screen.
    func named(_ request: String) async -> [Hit] {
        let words = request.split(whereSeparator: \.isWhitespace).map(String.init), all = everything
        let points = await Self.points(all, request)
        let named = all.indices.filter { at in
            // Half a word is enough in the name, and in a note that was typed.
            let typed = if case .notebook = all[at].hit.kind { all[at].text } else { "" }
            return words.allSatisfy { (all[at].hit.title + " " + all[at].hit.detail + " " + typed).localizedStandardContains($0) }
        }
        let said = all.indices.filter { points[$0] > 0 && !named.contains($0) }.sorted { points[$0] > points[$1] }
        return (named + said).prefix(40).map { all[$0].hit }
    }

    private static func points(_ all: [(tag: String, hit: Hit, text: String, more: String)], _ request: String) async -> [Double] {
        let texts = all.map { [$0.hit.title, $0.hit.detail, $0.text, $0.more] }
        return await Task.detached(priority: .userInitiated) { WordIndex.rank(texts.map { $0.joined(separator: "\n") }, request) }.value
    }

    /// Asks Claude in plain words. Returns what it found, and what to open right away if one thing is clearly meant.
    func ask(_ request: String) async throws -> (open: Hit?, found: [Hit]) {
        let all = everything
        // The index says which pages may be meant: those go along with what they say, of the others only what
        // they are about. If it finds none, all go along, until it is too much to read at once.
        let points = await Self.points(all, request)
        let best = Set(all.indices.filter { points[$0] > 0 }.sorted { points[$0] > points[$1] }.prefix(25))
        var room = Job.finding.local ? 12_000 : 150_000
        let list = all.indices.map { at in
            let (tag, hit, text, _) = all[at]
            let kind = switch hit.kind {
            case .folder: "folder"
            case .notebook: "notebook"
            case .page: "page"
            case .document: "document"
            }
            let line = "[\(tag)] \(kind) “\(hit.title)”" + (hit.detail.isEmpty ? "" : ": \(hit.detail)")
            guard !text.isEmpty, room > 0, best.isEmpty || best.contains(at) || text == "(empty)" else { return line }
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
