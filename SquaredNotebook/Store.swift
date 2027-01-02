import Foundation
import Observation
import PencilKit
import UniformTypeIdentifiers

/// Where something is on Google Drive, as both sides last agreed. What differs
/// from it has changed since, here or there.
struct Place: Codable, Hashable {
    var file: String
    var name: String
    var parent: UUID?
}

struct Folder: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var parent: UUID?
    /// What the course's Claude project wrote about it.
    var course: String?
    /// The document with that text on Drive, and its version as both sides last agreed.
    var brief: String?
    var briefVersion: String?
    /// It is at the top of the first page.
    var pinned: Bool?
    var drive: Place?
}

/// A page that came from a PDF: the file beside the notebook, and which of its pages.
struct Print: Codable, Hashable {
    var file: String
    var page: Int
    /// Its height for a width of 1.
    var tall: Double
}

struct Notebook: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var folder: UUID?
    var changed = Date()
    var pages = [UUID()]
    /// The page that was open last.
    var open = 0
    /// When it was opened last.
    var seen: Date?
    /// Pages with a bookmark.
    var marks: [UUID]?
    /// Pages that are printed, by page.
    var prints: [String: Print]?
    /// The templates of pages that aren't squared, and the pictures on pages, by page.
    var sheets: [String: Sheet]?
    /// Pages whose lines are gray and not blue.
    var grays: Set<String>?
    /// Dark pages.
    var darks: Set<String>?
    /// Pages that lie on their long side. One that is printed has the shape of its print.
    var wides: Set<String>?
    /// Its pages follow each other downwards, for writing as for reading. Without it they are side by side.
    var down: Bool?
    /// What is on its cover. Without one, it shows the page that was open last.
    var cover: String?
    var pictures: [String: [Picture]]?
    /// One large page, with shapes, notes and words on it.
    var board: Bool?
    /// A plain white page to sketch on, with tools of its own.
    var canvas: Bool?
    /// Its whiteboard is one without an end.
    var endless: Bool?
    /// It is at the top of the first page.
    var pinned: Bool?
    /// Its name was not chosen by the user: a quick note or a scan.
    var quick: Bool?
    /// It came in with many others from another app. No AI reads it before it is opened: a whole library would cost a lot.
    var moved: Bool?
    var things: [String: [Thing]]?
    var course: String?
    /// When Claude last read its pages for the search.
    var read: Date?
    /// Its PDF on Drive, the file there that it can be brought back from, and what is in it.
    var drive: Place?
    var original: String?
    var saved: Date?
    /// When it was made out of a PDF on Drive. Until something changes, that file is left alone.
    var taken: Date?
    /// Only in the file for iCloud: when each of the user's devices wrote in it last.
    var writers: [String: Date]?

    var stamp: Date { max(changed, read ?? .distantPast) }
    func print(_ page: UUID) -> Print? { prints?[page.uuidString] }
    /// The PDFs that its pages and pictures came from.
    var papers: Set<String> { Set((prints ?? [:]).values.map(\.file) + (pictures ?? [:]).values.joined().map(\.file)) }
    func sheet(_ page: UUID) -> Sheet { isCanvas ? .blank : sheets?[page.uuidString] ?? .squares }
    func wide(_ page: UUID) -> Bool { wides?.contains(page.uuidString) == true && print(page) == nil }
    func pictures(_ page: UUID) -> [Picture] { pictures?[page.uuidString] ?? [] }

    /// One that came damaged has a page all the same, the same one on every device, and no page twice.
    var whole: Notebook {
        let once = pages.once
        guard pages.isEmpty || open < 0 || once.count < pages.count else { return self }
        var new = self
        new.pages = pages.isEmpty ? [id] : once
        new.open = pages.isEmpty ? max(open, 0) : once.firstIndex(of: front) ?? 0
        return new
    }
    /// The page that was open last.
    var front: UUID { pages.isEmpty ? id : pages[min(max(open, 0), pages.count - 1)] }

    /// Pages of a file that lies beside it already.
    mutating func lay(_ new: [(page: UUID, print: Print)], at spot: Int) {
        pages.insert(contentsOf: new.map(\.page), at: spot)
        prints = (prints ?? [:]).merging(new.map { ($0.page.uuidString, $0.print) }) { $1 }
        changed = .now
    }
}

/// Any other file: a PDF, a picture, a Google Doc.
struct Document: Codable, Identifiable, Hashable {
    /// "new-…". One without that is still only on Google Drive, from older builds: see Leaving.swift.
    var id: String
    var name: String
    var type: String
    var folder: UUID?
    var version = ""
    var size: Int?
    var place: Place?
    /// The course brief that the app itself keeps there.
    var brief = false

    var waiting: Bool { id.hasPrefix("new-") }
    /// Whether its words can go along with a question.
    var isText: Bool {
        type == "application/vnd.google-apps.document" || type.hasPrefix("text/") || type == "application/json" || name.hasSuffix(".md") || name.hasSuffix(".tex")
    }
}

/// A notebook in the bin.
struct Thrown: Codable, Identifiable, Hashable {
    var notebook: Notebook
    var from: String
    var date = Date()
    var id: UUID { notebook.id }
}

/// Another file in the bin.
struct ThrownFile: Codable, Identifiable, Hashable {
    var document: Document
    var from: String
    var date = Date()
    var id: String { document.id }
}

/// Everything lives in Documents. Notebooks/<notebook>/ holds notebook.json, chat.json,
/// pages.json and one PencilKit file for each page; library.json holds the folders.
enum Disk {
    static let root = URL.documentsDirectory.appending(path: "Notebooks")
    static let bin = URL.documentsDirectory.appending(path: "Bin")
    static let outbox = URL.documentsDirectory.appending(path: "Outbox")
    static let library = URL.documentsDirectory.appending(path: "library.json")
    static let queue = DispatchQueue(label: "disk")

    /// Beside the others, or, once it was deleted, in the bin, where its pages can still be looked at.
    static func folder(_ notebook: UUID) -> URL {
        let place = root.appending(path: notebook.uuidString), gone = bin.appending(path: notebook.uuidString)
        return !FileManager.default.fileExists(atPath: place.path) && FileManager.default.fileExists(atPath: gone.path) ? gone : place
    }
    static func ink(_ notebook: UUID, _ page: UUID) -> URL {
        folder(notebook).appending(path: page.uuidString + ".ink")
    }

    static func drawing(_ notebook: UUID, _ page: UUID) -> PKDrawing {
        let url = ink(notebook, page)
        guard let data = try? Data(contentsOf: url) else { return PKDrawing() }
        // PencilKit also takes what isn't ink at all, for an empty page.
        if let drawing = try? PKDrawing(data: data), !drawing.strokes.isEmpty || data.prefix(3) == PKDrawing().dataRepresentation().prefix(3) { return drawing }
        // Never write over ink that this version can't read.
        try? FileManager.default.moveItem(at: url, to: url.appendingPathExtension("unreadable"))
        return PKDrawing()
    }

    /// A list of folders that can't be read is kept beside the new one, and not written over.
    static func setAside() {
        guard FileManager.default.fileExists(atPath: library.path) else { return }
        try? FileManager.default.moveItem(at: library, to: library.deletingLastPathComponent().appending(path: "library-\(Int(Date.now.timeIntervalSince1970)).unreadable"))
    }

    static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// What was deleted goes into the bin. The same one from an earlier time makes room there: otherwise it would stay where it is,
    /// and be back at the next start.
    static func throwAway(_ place: URL, _ name: String) {
        guard FileManager.default.fileExists(atPath: place.path) else { return }
        try? FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: bin.appending(path: name))
        try? FileManager.default.moveItem(at: place, to: bin.appending(path: name))
    }

    static func save(_ notebook: Notebook) {
        queue.async {
            guard let data = try? JSONEncoder().encode(notebook) else { return }
            try? write(data, to: folder(notebook.id).appending(path: "notebook.json"))
        }
    }
}

extension Array {
    /// Everything only once. Lists with something in them twice close the app.
    func once<ID: Hashable>(by id: (Element) -> ID) -> [Element] {
        var seen: Set<ID> = []
        return filter { seen.insert(id($0)).inserted }
    }
}

extension Array where Element: Hashable {
    var once: [Element] { once(by: \.self) }
}

/// The folders, notebooks and documents.
@MainActor @Observable
final class Store {
    private(set) var notebooks: [Notebook] = [] { didSet { sortBoards() } }
    /// Those that are whiteboards. This hardly ever changes, and the notebooks do all the time.
    private(set) var boards: Set<UUID> = []
    private(set) var canvases: Set<UUID> = []
    private(set) var folders: [Folder] = [] {
        didSet {
            if folders.count < oldValue.count { tell("Folders/", Set(oldValue.map(\.id.uuidString)).subtracting(folders.map(\.id.uuidString))) }
            findRings()
        }
    }
    /// Two devices can put two folders into each other at the same time. One of them then lies at the top, on every device the
    /// same one: otherwise nobody would see them again, nor what is in them.
    private(set) var ringed: Set<UUID> = []
    private(set) var documents: [Document] = [] {
        didSet { if !oldValue.isEmpty { tell("Files/", Set(oldValue.filter(\.waiting).map(\.id)).subtracting(documents.map(\.id))) } }
    }
    private(set) var bin: [Thrown] = []
    private(set) var thrownFiles: [ThrownFile] = []
    /// What was deleted here and may still be on Drive, so that it isn't brought back from there: files, and notebooks.
    private(set) var goneFiles: [String] = []
    private(set) var goneBooks: [UUID] = []
    /// Notebooks that are open right now, in any window.
    var inUse: Set<UUID> { writing.union(Desk.opened.compactMap(\.notebook)) }
    /// Typed notes that are open. They have no desk.
    @ObservationIgnored var writing: Set<UUID> = []
    /// Called after every change that iCloud has to hear about.
    @ObservationIgnored var changed: () -> Void = {}
    /// Called with what is no longer here: deleted, or, for a file, because a notebook has it now.
    @ObservationIgnored var removed: ([String]) -> Void = { _ in }
    private func tell(_ kind: String, _ ids: Set<String>) { if !ids.isEmpty { removed(ids.map { kind + $0 }) } }
    /// When something was written last in a notebook that is open. The list hears of it later.
    @ObservationIgnored private var touched: [UUID: Date] = [:]

    private struct Saved: Codable {
        var folders: [Folder]
        var documents: [Document]
        var bin: [Thrown]
        /// Not there in what older builds have written.
        var thrownFiles: [ThrownFile]?
        var goneFiles: [String]
        var goneBooks: [UUID]
    }

    init() {
        let found = (try? FileManager.default.contentsOfDirectory(at: Disk.root, includingPropertiesForKeys: nil)) ?? []
        notebooks = found.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: "notebook.json")) else { return nil }
            return (try? JSONDecoder().decode(Notebook.self, from: data))?.whole
        }.once(by: \.id)
        sort()
        sortBoards()
        guard let data = try? Data(contentsOf: Disk.library), let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            Disk.setAside()
            return
        }
        (folders, documents, bin) = (saved.folders.once(by: \.id), saved.documents.once(by: \.id), saved.bin.once(by: \.id))
        findRings()
        (thrownFiles, goneFiles, goneBooks) = ((saved.thrownFiles ?? []).once(by: \.id), saved.goneFiles, saved.goneBooks)
        let since = Date.now.addingTimeInterval(-30 * 86_400), old = thrownFiles.filter { $0.date < since }.map(\.id)
        for name in bin.filter({ $0.date < since }).map(\.id.uuidString) + old {
            Disk.queue.async { try? FileManager.default.removeItem(at: Disk.bin.appending(path: name)) }
        }
        old.forEach(Typed.forget)
        bin.removeAll { $0.date < since }
        thrownFiles.removeAll { $0.date < since }
    }

    private func sort() { notebooks.sort { $0.changed > $1.changed } }

    private func findRings() {
        let above = Dictionary(folders.map { ($0.id, $0.parent) }) { $1 }
        var new: Set<UUID> = [], seen: Set<UUID> = []
        for folder in folders {
            var way: [UUID] = [], next: UUID? = folder.id
            while let id = next, seen.insert(id).inserted {
                way.append(id)
                next = above[id] ?? nil
            }
            // The way up has come back to itself.
            if let next, let start = way.firstIndex(of: next), let top = way[start...].min(by: { $0.uuidString < $1.uuidString }) { new.insert(top) }
        }
        if new != ringed { ringed = new }
    }

    private func sortBoards() {
        let new = Set(notebooks.lazy.filter(\.isBoard).map(\.id))
        if new != boards { boards = new }
        let plain = Set(notebooks.lazy.filter(\.isCanvas).map(\.id))
        if plain != canvases { canvases = plain }
    }

    private func keep(quietly: Bool = false) {
        let saved = Saved(folders: folders, documents: documents, bin: bin, thrownFiles: thrownFiles, goneFiles: goneFiles, goneBooks: goneBooks)
        if let data = try? JSONEncoder().encode(saved) { Disk.queue.async { try? Disk.write(data, to: Disk.library) } }
        if !quietly { changed() }
    }

    // MARK: Looking

    subscript(id: UUID) -> Notebook? { notebooks.first { $0.id == id } }
    func folder(_ id: UUID?) -> Folder? { id.flatMap { id in folders.first { $0.id == id } } }
    func document(_ id: String) -> Document? { documents.first { $0.id == id } }

    /// What lies in a folder that is no more lies at the top.
    private func home(_ id: UUID?) -> UUID? { folder(id)?.id }
    private func home(of folder: Folder) -> UUID? { ringed.contains(folder.id) ? nil : home(folder.parent) }

    func folders(in parent: UUID?) -> [Folder] {
        folders.filter { home(of: $0) == parent }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    func notebooks(in parent: UUID?) -> [Notebook] { notebooks.filter { home($0.folder) == parent } }
    /// The last opened first.
    var recent: [Notebook] { notebooks.sorted { ($0.seen ?? $0.changed) > ($1.seen ?? $1.changed) } }
    func documents(in parent: UUID?) -> [Document] {
        documents.filter { home($0.folder) == parent }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// From the top down to the folder itself.
    func path(_ id: UUID?) -> [Folder] {
        var path: [Folder] = [], next = id
        while let folder = folder(next), !path.contains(where: { $0.id == folder.id }) {
            path.insert(folder, at: 0)
            next = home(of: folder)
        }
        return path
    }

    func pathName(_ id: UUID?) -> String { path(id).map(\.name).joined(separator: " › ") }

    /// The folder and every folder in it.
    func inside(_ id: UUID) -> Set<UUID> {
        var all: Set<UUID> = [id], more = [id]
        while let next = more.popLast() {
            for folder in folders where folder.parent == next && !ringed.contains(folder.id) && all.insert(folder.id).inserted { more.append(folder.id) }
        }
        return all
    }

    /// Parents before their children.
    var foldersTopDown: [Folder] {
        folders.map { ($0, path($0.id).count) }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    // MARK: Notebooks

    /// What isn't said about its pages is as it was in the last one.
    func add(_ name: String, in folder: UUID?, board: Bool = false, cover: String? = nil, id: UUID = UUID(), wide: Bool? = nil, down: Bool? = nil, sheet: Sheet? = nil, tint: Tint? = nil) -> Notebook {
        var notebook = Notebook(id: id, name: name, folder: folder)
        if board { (notebook.board, notebook.endless) = (true, true) } else {
            let page = notebook.pages[0].uuidString, sheet = sheet ?? Sheet.usual
            if sheet != .squares { notebook.sheets = [page: sheet] }
            notebook.lay(tint ?? Tint.usual, on: page)
            if wide ?? Usual.wide { notebook.wides = [page] }
            if down ?? Usual.down { notebook.down = true }
            notebook.cover = cover
        }
        adopt(notebook)
        changed()
        return notebook
    }

    /// A canvas to sketch on right away. A name can wait.
    func sketch(in folder: UUID?, id: UUID = UUID(), wide: Bool? = nil) -> Notebook {
        let names = Set(notebooks.map(\.name))
        let first = String(localized: "Canvas")
        var name = first, number = 1
        while names.contains(name) { number += 1; name = first + " \(number)" }
        var notebook = Notebook(id: id, name: name, folder: folder)
        notebook.canvas = true
        if wide ?? Kit.lies { notebook.wides = [notebook.pages[0].uuidString] }
        adopt(notebook)
        changed()
        return notebook
    }

    /// A note to write on right away. Its name is the time until it gets a better one.
    func quick(in folder: UUID?, cover: String? = nil) -> Notebook {
        let new = add(String(localized: "Note \(Date.now.formatted(.dateTime.day().month().hour().minute()))"), in: folder, cover: cover)
        update(new.id, quietly: true) { $0.quick = true }
        return new
    }

    /// Moves what is on one of the first, small whiteboards to the middle of an endless one.
    func widen(_ id: UUID) {
        guard let book = self[id], book.isBoard, book.endless != true else { return }
        let by = Board.shift, move = CGAffineTransform(translationX: by.x, y: by.y)
        do {
            try Disk.queue.sync {
                for page in book.pages {
                    let ink = Disk.drawing(id, page)
                    if !ink.strokes.isEmpty { try Disk.write(ink.transformed(using: move).dataRepresentation(), to: Disk.ink(id, page)) }
                }
            }
        } catch { return }
        update(id) {
            $0.pictures = $0.pictures?.mapValues { $0.map { var new = $0; new.box = new.box.applying(move); return new } }
            $0.things = $0.things?.mapValues { $0.map { var new = $0; new.box = new.box.applying(move); return new } }
            $0.endless = true
            $0.changed = .now
        }
    }

    /// Makes a notebook out of a PDF, slides or a picture, to write on its pages.
    func importPages(_ url: URL, in folder: UUID?, named: String? = nil) async throws -> Notebook {
        var notebook = Notebook(name: named ?? url.deletingPathExtension().lastPathComponent, folder: folder)
        let new = try await Papers.take(url, into: notebook.id)
        notebook.pages = new.map(\.page)
        notebook.prints = Dictionary(uniqueKeysWithValues: new.map { ($0.page.uuidString, $0.print) })
        adopt(notebook)
        changed()
        return notebook
    }

    /// Lays the pages of a PDF or of slides into a notebook that is there: behind the page that was open last, or behind
    /// this one. Returns the last of them, and nothing if the notebook is gone.
    func addPages(_ url: URL, to id: UUID, behind last: UUID? = nil) async throws -> UUID? {
        guard self[id] != nil else { return nil }
        let new = try await Papers.take(url, into: id)
        // It may be open, also since a moment ago. Then its desk has to know.
        if let desk = Desk.opened.last(where: { $0.notebook == id && !$0.reading }) { return desk.add(new, behind: last) }
        guard let book = self[id] else { return nil }
        let spot = min((last.flatMap { book.pages.firstIndex(of: $0) } ?? book.open) + 1, book.pages.count)
        update(id) {
            $0.lay(new, at: spot)
            if last == nil { $0.open = spot }
        }
        return new.last?.page
    }

    /// A notebook that was made out of the very same file.
    func twin(of url: URL) async -> Notebook? {
        guard Papers.fits(url) else { return nil }
        let all = notebooks.map { ($0.id, $0.papers) }
        // A large file takes a while to read, and one in iCloud has to come first.
        let found = await Task.detached(priority: .userInitiated) { () -> UUID? in
            guard let (data, name) = try? Papers.look(url) else { return nil }
            return all.first { id, papers in
                papers.contains { paper in
                    if paper == name { return true }
                    let file = Papers.file(id, paper)
                    return (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize == data.count && (try? Data(contentsOf: file, options: .mappedIfSafe)) == data
                }
            }?.0
        }.value
        return found.flatMap { self[$0] }
    }

    /// Makes a notebook out of a PDF that lies on Drive. What is written goes into that same file.
    func write(on document: Document, at file: URL) async throws -> Notebook {
        var notebook = try await importPages(file, in: document.folder)
        notebook.name = (document.name as NSString).deletingPathExtension
        if !document.waiting { (notebook.drive, notebook.taken) = (Place(file: document.id, name: notebook.name, parent: document.folder), notebook.changed) }
        adopt(notebook)
        documents.removeAll { $0.id == document.id }
        if document.waiting { Disk.queue.async { try? FileManager.default.removeItem(at: Disk.outbox.appending(path: document.id)) } }
        keep()
        return notebook
    }

    /// Takes in a notebook whose files are already in place, or replaces it.
    func adopt(_ notebook: Notebook) {
        let notebook = notebook.whole
        notebooks.removeAll { $0.id == notebook.id }
        notebooks.append(notebook)
        sort()
        Disk.save(notebook)
    }

    func update(_ id: UUID, quietly: Bool = false, _ change: (inout Notebook) -> Void) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        let old = notebooks[index]
        var new = old
        if let date = touched.removeValue(forKey: id) { new.changed = max(new.changed, date) }
        let last = new.changed
        change(&new)
        if new.changed < last { new.changed = Self.later(new.changed, than: last) }
        guard new != old else { return }
        notebooks[index] = new
        if new.changed != old.changed { sort() }
        Disk.save(new)
        if !quietly { changed() }
    }

    /// Something was written in it. Its file says so at once. The list would be sorted and drawn again after every
    /// word, with its cover, while the pen goes on: it hears of it once the notebook rests.
    func touch(_ id: UUID) {
        guard var book = self[id] else { return }
        book.changed = Self.later(.now, than: max(book.changed, touched[id] ?? .distantPast))
        touched[id] = book.changed
        Disk.save(book)
    }

    /// Whatever is written comes after what was there, also when the clock of the device was set back in the meantime:
    /// by their dates, iCloud sees which version came out of which. No two devices end up with the same date.
    private static func later(_ date: Date, than last: Date) -> Date { date > last ? date : last + .random(in: 0.001...1) }

    func settle() {
        for id in touched.keys { update(id) { _ in } }
        touched = [:]
    }

    // MARK: Folders

    @discardableResult func addFolder(_ name: String, in parent: UUID?, id: UUID = UUID()) -> Folder {
        let folder = Folder(id: id, name: name, parent: parent)
        folders.append(folder)
        keep()
        return folder
    }

    func adopt(_ folder: Folder) {
        if let index = folders.firstIndex(where: { $0.id == folder.id }) { folders[index] = folder } else { folders.append(folder) }
        keep(quietly: true)
    }

    func update(folder id: UUID, quietly: Bool = false, _ change: (inout Folder) -> Void) {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
        let old = folders[index]
        var new = old
        change(&new)
        // A folder can't lie in itself.
        if let parent = new.parent, inside(id).contains(parent) { new.parent = old.parent == parent ? nil : old.parent }
        guard new != old else { return }
        folders[index] = new
        keep(quietly: quietly)
    }

    /// Takes a folder off the list; what was in it moves to the top.
    func forget(folder id: UUID) {
        folders.removeAll { $0.id == id }
        keep(quietly: true)
    }

    func hasNotebooks(in folder: UUID) -> Bool {
        let all = inside(folder)
        return notebooks.contains { $0.folder.map(all.contains) ?? false }
    }

    // MARK: Documents

    /// Copies files in.
    func take(_ urls: [URL], into folder: UUID?) throws {
        for url in urls { _ = try bring(url, into: folder) }
        keep()
    }

    /// The same for one that may be large, or still has to come from iCloud: nothing waits for it.
    func fetch(_ url: URL, into folder: UUID?) async throws {
        let id = "new-" + UUID().uuidString
        try await Task.detached(priority: .userInitiated) { try Self.copy(url, to: id) }.value
        enter(url, id, folder)
        keep()
    }

    /// Copies one file in, and says which one it is now.
    func put(_ url: URL, into folder: UUID?, id: UUID = UUID()) throws -> String {
        let id = try bring(url, into: folder, id)
        keep()
        return id
    }

    private func bring(_ url: URL, into folder: UUID?, _ new: UUID = UUID()) throws -> String {
        let id = "new-" + new.uuidString
        try Self.copy(url, to: id)
        enter(url, id, folder)
        return id
    }

    nonisolated private static func copy(_ url: URL, to id: String) throws {
        let open = url.startAccessingSecurityScopedResource(), spot = Disk.outbox.appending(path: id)
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: spot, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: url, to: spot.appending(path: url.lastPathComponent))
    }

    private func enter(_ url: URL, _ id: String, _ folder: UUID?) {
        let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        documents.append(Document(id: id, name: url.lastPathComponent, type: type, folder: folder))
    }

    func update(document id: String, _ change: (inout Document) -> Void) {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return }
        change(&documents[index])
        keep()
    }

    /// Takes in a file that is in place already.
    func adopt(_ document: Document) {
        // The entry for the same file while it was only on Drive.
        let old = document.id.dropFirst(4)
        if document.waiting, documents.contains(where: { $0.id == old }) { documents.removeAll { $0.id == old } }
        if let index = documents.firstIndex(where: { $0.id == document.id }) { documents[index] = document } else { documents.append(document) }
        // Another device has taken it out of the bin.
        if thrownFiles.contains(where: { $0.id == document.id }) {
            thrownFiles.removeAll { $0.id == document.id }
            Disk.queue.async { try? FileManager.default.removeItem(at: Disk.bin.appending(path: document.id)) }
        }
        keep()
    }

    func setDocuments(_ new: [Document]) {
        guard new != documents else { return }
        documents = new
        keep(quietly: true)
    }

    // MARK: Any of them

    func rename(_ item: Item, to name: String) {
        switch item {
        case .folder(let id): update(folder: id) { $0.name = name }
        case .notebook(let id): update(id) { ($0.name, $0.quick) = (name, nil) }
        case .document(let id): update(document: id) { document in
            // The ending says what kind of file it is.
            let ending = (document.name as NSString).pathExtension
            document.name = ending.isEmpty || name.lowercased().hasSuffix("." + ending.lowercased()) ? name : name + "." + ending
        }
        }
    }

    func move(_ item: Item, to folder: UUID?) {
        switch item {
        case .folder(let id):
            // Where they lie now is where they are shown.
            for ring in ringed { update(folder: ring) { $0.parent = nil } }
            guard id != folder, folder.map({ !inside(id).contains($0) }) ?? true else { return }
            update(folder: id) { $0.parent = folder }
        case .notebook(let id): update(id) { ($0.folder, $0.quick) = (folder, nil) }
        case .document(let id): update(document: id) { $0.folder = folder }
        }
    }

    func name(_ item: Item) -> String {
        switch item {
        case .folder(let id): folder(id)?.name ?? ""
        case .notebook(let id): self[id]?.name ?? ""
        case .document(let id): document(id)?.name ?? ""
        }
    }

    func parent(_ item: Item) -> UUID? {
        switch item {
        case .folder(let id): folder(id).flatMap(home(of:))
        case .notebook(let id): home(self[id]?.folder)
        case .document(let id): home(document(id)?.folder)
        }
    }

    /// Notebooks and files go to the bin for 30 days. Nothing if it isn't there any more.
    @discardableResult func delete(_ item: Item) -> Gone? {
        let gone: Gone
        switch item {
        case .notebook(let id):
            guard self[id] != nil else { return nil }
            gone = Gone(name: name(item), books: [id])
            throwAway(id)
        case .document(let id):
            guard document(id) != nil else { return nil }
            gone = Gone(name: name(item), files: [id])
            throwAway(document: id)
        case .folder(let id):
            guard folder(id) != nil else { return nil }
            let all = inside(id)
            gone = Gone(name: name(item), books: notebooks.filter { $0.folder.map(all.contains) ?? false }.map(\.id),
                        files: documents.filter { $0.folder.map(all.contains) ?? false }.map(\.id), folders: folders.filter { all.contains($0.id) })
            for book in gone.books { throwAway(book) }
            for file in gone.files { throwAway(document: file) }
            goneFiles += folders.filter { all.contains($0.id) }.compactMap { $0.drive?.file }
            folders.removeAll { all.contains($0.id) }
        }
        keep()
        return gone
    }

    /// What was just deleted, as long as it can be taken back.
    struct Gone: Equatable {
        var name: String
        var books: [UUID] = []
        var files: [String] = []
        var folders: [Folder] = []
    }

    func takeBack(_ gone: Gone) {
        for var folder in gone.folders where self.folder(folder.id) == nil {
            // Its folder on Drive is on the way to the bin there: it gets a new one.
            (folder.drive, folder.brief, folder.briefVersion) = (nil, nil, nil)
            folders.append(folder)
        }
        for book in gone.books { putBack(book) }
        for file in gone.files { putBack(document: file) }
        keep()
    }

    // MARK: Pinned

    func pinned(_ item: Item) -> Bool {
        switch item {
        case .folder(let id): folder(id)?.pinned == true
        case .notebook(let id): self[id]?.pinned == true
        case .document: false
        }
    }

    func pin(_ item: Item, _ on: Bool) {
        switch item {
        case .folder(let id): update(folder: id, quietly: true) { $0.pinned = on ? true : nil }
        case .notebook(let id): update(id, quietly: true) { $0.pinned = on ? true : nil }
        case .document: break
        }
    }

    /// Another file takes its place: this one isn't kept.
    func replaced(document id: String) {
        documents.removeAll { $0.id == id }
        Typed.forget(id)
        if id.hasPrefix("new-") {
            Disk.queue.async { try? FileManager.default.removeItem(at: Disk.outbox.appending(path: id)) }
        } else {
            goneFiles.append(id)
        }
        keep()
    }

    private func throwAway(document id: String) {
        guard let document = document(id) else { return }
        documents.removeAll { $0.id == id }
        thrownFiles.removeAll { $0.id == id }
        thrownFiles.insert(ThrownFile(document: document, from: pathName(document.folder)), at: 0)
        guard document.waiting else { return goneFiles.append(id) }
        Disk.queue.async { Disk.throwAway(Disk.outbox.appending(path: id), id) }
    }

    /// The same for a file.
    func putBack(document id: String) {
        guard let thrown = thrownFiles.first(where: { $0.id == id }) else { return }
        thrownFiles.removeAll { $0.id == id }
        goneFiles.removeAll { $0 == id }
        if thrown.document.waiting {
            Disk.queue.sync {
                try? FileManager.default.createDirectory(at: Disk.outbox, withIntermediateDirectories: true)
                try? FileManager.default.moveItem(at: Disk.bin.appending(path: id), to: Disk.outbox.appending(path: id))
            }
        }
        adopt(thrown.document)
    }

    private func throwAway(_ id: UUID) {
        // It may be open in another window.
        for desk in Desk.opened where desk.notebook == id { desk.leave() }
        guard let notebook = self[id] else { return }
        notebooks.removeAll { $0.id == id }
        tell("Notebooks/", [id.uuidString])
        bin.removeAll { $0.id == id }
        bin.insert(Thrown(notebook: notebook, from: pathName(notebook.folder)), at: 0)
        if notebook.drive != nil || notebook.original != nil { goneBooks.append(id) }
        Disk.queue.async { Disk.throwAway(Disk.root.appending(path: id.uuidString), id.uuidString) }
    }

    /// Takes a notebook out of the bin again, into its folder if that is still there.
    func putBack(_ id: UUID) {
        guard let thrown = bin.first(where: { $0.id == id }) else { return }
        bin.removeAll { $0.id == id }
        goneBooks.removeAll { $0 == id }
        var notebook = thrown.notebook
        (notebook.drive, notebook.original, notebook.saved) = (nil, nil, nil)
        Disk.queue.sync {
            try? FileManager.default.createDirectory(at: Disk.root, withIntermediateDirectories: true)
            try? FileManager.default.moveItem(at: Disk.bin.appending(path: id.uuidString), to: Disk.root.appending(path: id.uuidString))
        }
        adopt(notebook)
        keep()
    }
}

/// Something in the library that can be renamed, moved or deleted.
enum Item: Hashable, Identifiable {
    case folder(UUID), notebook(UUID), document(String)

    var id: String {
        switch self {
        case .folder(let id): "folder:" + id.uuidString
        case .notebook(let id): "notebook:" + id.uuidString
        case .document(let id): "document:" + id
        }
    }

    /// What a dragged item carries.
    init?(_ tag: String) {
        let parts = tag.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        switch (parts[0], UUID(uuidString: parts[1])) {
        case ("folder", let id?): self = .folder(id)
        case ("notebook", let id?): self = .notebook(id)
        case ("document", _): self = .document(parts[1])
        default: return nil
        }
    }
}
