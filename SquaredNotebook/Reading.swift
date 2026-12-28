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
        guard Self.on, !Cloud.reads, Key.saved != nil else { return }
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
        var changed = false, fine = true
        for page in notebook.pages {
            let old = texts[id]?[page.uuidString]
            let work = Task.detached(priority: .utility) { () -> (PageText, Data?)? in
                let data = Disk.queue.sync { try? Data(contentsOf: Disk.ink(id, page)) }, print = notebook.print(page)
                let drawing = data.flatMap { try? PKDrawing(data: $0) }
                if drawing?.strokes.isEmpty ?? true, let print {
                    // Only printed: the PDF knows its words.
                    guard old?.ink != "print" else { return nil }
                    let words = Papers.words(id, print).trimmingCharacters(in: .whitespacesAndNewlines)
                    let first = words.split(whereSeparator: \.isNewline).prefix(2).joined(separator: ", ")
                    return (PageText(ink: "print", about: String(first.prefix(120)), text: String(words.prefix(6000))), nil)
                }
                guard let data, let drawing else { return nil }
                let mark = Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
                guard old?.ink != mark else { return nil }
                return (PageText(ink: mark, about: "", text: ""), drawing.strokes.isEmpty ? nil : Self.picture(notebook, page))
            }
            guard let (plain, picture) = await work.value else { continue }
            do {
                texts[id, default: [:]][page.uuidString] = try await picture.asyncMap { try await Self.words($0, plain.ink) } ?? plain
                changed = true
            } catch {
                fine = false
                break
            }
        }
        if changed {
            let kept = texts[id]?.filter { page, _ in notebook.pages.contains { $0.uuidString == page } } ?? [:]
            texts[id] = kept
            if let data = try? JSONEncoder().encode(kept) { Disk.queue.async { try? Disk.write(data, to: Self.file(id)) } }
            store.update(id) { $0.read = .now }
        }
        return fine
    }

    nonisolated private static func picture(_ notebook: Notebook, _ page: UUID) -> Data {
        let whole = Paper.size(notebook.print(page)), scale = min(1.5, 2200 / whole.height)
        let picture = Export.picture(notebook, page, scale: scale), size = CGSize(width: whole.width * scale, height: whole.height * scale)
        return Desk.render(size) { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
    }

    nonisolated private static func words(_ picture: Data, _ mark: String) async throws -> PageText {
        let answer = try await Claude.say(.haiku, """
        You write down what is on a photo of one handwritten notebook page, so that the page can be found later. Answer in this form and with nothing else.
        First line: what the page is about, in 3 to 12 words, in the language of the page, then " | " and up to ten key terms in English, including the usual abbreviations (for example: BFS, breadth-first search, queue, shortest path).
        Then the text of the page, line by line from top to bottom, with formulas in $...$. Leave out drawings and any word that can't be read. Don't explain, translate or comment.
        The handwriting can be English, Hebrew or Russian. Hebrew is written in cursive letters, from right to left.
        """, [Claude.picture(picture)], effort: "low", room: 6000)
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

private extension Optional {
    func asyncMap<Result>(_ change: (Wrapped) async throws -> Result) async throws -> Result? {
        guard let self else { return nil }
        return try await change(self)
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

    /// Everything there is, with what each page is about.
    var everything: [Hit] {
        var all: [Hit] = store.foldersTopDown.map { Hit(kind: .folder($0.id), title: $0.name, detail: store.pathName($0.parent)) }
        for notebook in store.notebooks {
            let path = store.pathName(notebook.folder)
            all.append(Hit(kind: .notebook(notebook.id), title: notebook.name, detail: path))
            for (index, page) in notebook.pages.enumerated() {
                guard let text = reading.texts[notebook.id]?[page.uuidString], !text.about.isEmpty else { continue }
                all.append(Hit(kind: .page(notebook.id, index), title: "\(notebook.name), page \(index + 1)", detail: text.about))
            }
        }
        return all + store.documents.map { Hit(kind: .document($0.id), title: $0.name, detail: store.pathName($0.folder)) }
    }

    /// What has all the words in it, while they are being typed.
    func quick(_ request: String) -> [Hit] {
        let words = request.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        func fits(_ text: String) -> Bool { words.allSatisfy { text.localizedStandardContains($0) } }
        let named = everything.filter { hit in
            if case .page(let notebook, let index) = hit.kind {
                let page = store[notebook].map { $0.pages[index].uuidString }
                return fits(hit.detail + "\n" + (page.flatMap { reading.texts[notebook]?[$0]?.text } ?? ""))
            }
            return fits(hit.title)
        }
        return Array(named.prefix(40))
    }

    /// Asks Claude in plain words. Returns what it found, and what to open right away if one thing is clearly meant.
    func ask(_ request: String) async throws -> (open: Hit?, found: [Hit]) {
        let all = Array(everything.prefix(4000))
        let list = all.enumerated().map { number, hit in
            let kind = switch hit.kind {
            case .folder: "folder"
            case .notebook: "notebook"
            case .page: "page"
            case .document: "document"
            }
            return "\(number + 1). \(kind): \(hit.title)" + (hit.detail.isEmpty ? "" : " (\(hit.detail))")
        }.joined(separator: "\n")
        let answer = try await Claude.say(.haiku, """
        You find things in the user's notebooks. The list below is everything there is: folders, notebooks, handwritten pages with what each is about, and documents.
        The user says in their own words, in any language, what they are looking for. It may be dictated and misheard (“the context on BFS” can mean the content, the page about BFS).
        Answer with JSON alone: {"open": number or null, "found": [numbers, the best first, at most 8]}. Set "open" when one entry is clearly what they mean; for a topic that is usually the page that explains it, not a notebook. If nothing fits, answer {"open": null, "found": []}.

        """ + list, [["type": "text", "text": request]], effort: "low", room: 3000)
        struct Reply: Decodable {
            let open: Int?
            let found: [Int]?
        }
        guard let start = answer.firstIndex(of: "{"), let end = answer.lastIndex(of: "}"), start < end,
              let reply = try? JSONDecoder().decode(Reply.self, from: Data(answer[start...end].utf8))
        else { throw Trouble(text: "That didn't work. Try saying it differently.") }
        func hit(_ number: Int) -> Hit? { all.indices.contains(number - 1) ? all[number - 1] : nil }
        let open = reply.open.flatMap(hit)
        var found = (reply.found ?? []).compactMap(hit)
        if let open, !found.contains(open) { found.insert(open, at: 0) }
        return (open, found)
    }
}
