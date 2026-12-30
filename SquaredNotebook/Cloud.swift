import CryptoKit
import Foundation
import Observation
import UIKit

/// Everything in the folder “Squared” on Drive.
private struct Tree {
    let root: String
    /// Parents before what is in them.
    private(set) var files: [DriveFile] = []
    private var spots: [String: Int] = [:]

    init(_ root: String) async throws {
        self.root = root
        var level = [root]
        while !level.isEmpty {
            var next: [String] = []
            for start in stride(from: 0, to: level.count, by: 40) {
                let some = level[start..<min(start + 40, level.count)].map { "'\($0)' in parents" }
                for file in try await Drive.list("(" + some.joined(separator: " or ") + ")") where spots[file.id] == nil {
                    set(file)
                    if file.isFolder { next.append(file.id) }
                }
            }
            level = next
        }
    }

    subscript(id: String?) -> DriveFile? { id.flatMap { spots[$0] }.map { files[$0] } }

    mutating func set(_ file: DriveFile) {
        if let spot = spots[file.id] {
            files[spot] = file
        } else {
            spots[file.id] = files.count
            files.append(file)
        }
    }

    mutating func remove(_ id: String) {
        guard spots[id] != nil else { return }
        files.removeAll { $0.id == id }
        spots = Dictionary(uniqueKeysWithValues: files.enumerated().map { ($1.id, $0) })
    }

    func paper(_ name: String, _ book: UUID) -> DriveFile? { files.first { $0.kind == "paper" && $0.book == book && $0.appProperties?["paper"] == name } }
    func first(_ kind: String, _ book: UUID) -> DriveFile? { files.first { $0.kind == kind && $0.book == book } }
    /// The folder with the originals is the app's own business.
    var originals: DriveFile? { files.first { $0.kind == "originals" } }
    var folders: [DriveFile] { files.filter { $0.isFolder && $0.kind != "originals" } }
}

/// Keeps the library and the folder “Squared” on Google Drive the same. The iPad writes:
/// folders, a PDF of every notebook, and the original it can be brought back from. What is
/// added, renamed or moved on Drive itself comes back. The iPhone only reads.
@MainActor @Observable
final class Cloud {
    static let reads = UIDevice.current.userInterfaceIdiom == .phone && Google.ready

    private(set) var signedIn = Google.signedIn
    private(set) var busy = false
    private(set) var trouble: String?
    private(set) var last = UserDefaults.standard.object(forKey: "drive.last") as? Date
    /// The words of the text documents, by document and version.
    private(set) var words: [String: String] = [:]

    /// Called when notebooks have come from Drive.
    @ObservationIgnored var fetched: () -> Void = {}
    /// Called when the notebooks are to be compared, with or without Drive: iCloud does it then too.
    @ObservationIgnored var also: () -> Void = {}
    @ObservationIgnored private let store: Store
    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private var soon: Task<Void, Never>?
    @ObservationIgnored private var again = false
    @ObservationIgnored private var tree: Tree!
    @ObservationIgnored private var problem: Error?

    init(_ store: Store) {
        self.store = store
        store.changed = { [weak self] in self?.later() }
    }

    // MARK: When

    func signedInNow() {
        signedIn = Google.signedIn
        trouble = nil
        sync()
    }

    func signOut() {
        soon?.cancel()
        run?.cancel()
        signedIn = false
        (trouble, last) = (nil, nil)
        UserDefaults.standard.removeObject(forKey: "drive.root")
        UserDefaults.standard.removeObject(forKey: "drive.last")
        store.forgetDrive()
        Task { await Google.shared.signOut() }
    }

    /// Once nothing has changed for a moment.
    func later() {
        guard signedIn, !Self.reads else { return }
        soon?.cancel()
        let overdue = last.map { $0.timeIntervalSinceNow < -300 } ?? true
        soon = Task {
            try? await Task.sleep(for: .seconds(overdue ? 5 : 20))
            if !Task.isCancelled { sync() }
        }
    }

    @discardableResult func sync() -> Task<Void, Never>? {
        soon?.cancel()
        also()
        guard signedIn else { return nil }
        if let run {
            again = true
            return run
        }
        let task = Task {
            busy = true
            repeat {
                again = false
                do {
                    problem = nil
                    try await exchange()
                    if let problem { throw problem }
                    trouble = nil
                    last = .now
                    UserDefaults.standard.set(last, forKey: "drive.last")
                } catch is CancellationError {
                } catch {
                    trouble = Self.offline(error) ? String(localized: "No connection to Google Drive. It will try again.") : error.localizedDescription
                    if error is Google.SignedOut { signedIn = false }
                }
            } while again && trouble == nil && !Task.isCancelled
            busy = false
            run = nil
        }
        run = task
        return task
    }

    /// The app is going to the background: iOS leaves it half a minute.
    func finish() {
        guard signedIn, !Self.reads else { return }
        var ticket = UIBackgroundTaskIdentifier.invalid
        func done() {
            guard ticket != .invalid else { return }
            UIApplication.shared.endBackgroundTask(ticket)
            ticket = .invalid
        }
        ticket = UIApplication.shared.beginBackgroundTask { done() }
        let work = sync()
        Task {
            await work?.value
            done()
        }
    }

    private static func offline(_ error: Error) -> Bool { error is URLError }

    /// One thing that fails doesn't hold up the others.
    private func each<Thing>(_ things: [Thing], _ work: (Thing) async throws -> Void) async throws {
        for thing in things {
            try Task.checkCancellation()
            do {
                try await work(thing)
            } catch let error where Self.offline(error) || error is Google.SignedOut || error is CancellationError {
                throw error
            } catch {
                if problem == nil { problem = error }
            }
        }
    }

    /// Puts a file on Drive from a phone, which otherwise only reads.
    func send(_ url: URL, into folder: UUID?) async throws {
        guard signedIn, let up = folder == nil ? UserDefaults.standard.string(forKey: "drive.root") : store.folder(folder)?.drive?.file else {
            throw Trouble(text: "Sign in to Google Drive in Settings first.")
        }
        let old = store.documents(in: folder).first { $0.name == url.lastPathComponent }
        _ = try await Drive.put(Data(contentsOf: url), name: url.lastPathComponent, type: "application/pdf", in: up, over: old?.id)
        sync()
    }

    // MARK: One round

    private func exchange() async throws {
        guard let root = try await root() else {
            throw Trouble(text: "There is nothing on your Drive yet. Open the app on your iPad and sign in to Google there.")
        }
        tree = try await Tree(root)
        if !Self.reads { try await throwAway() }
        try await syncFolders()
        if !Self.reads { try await saveNotebooks() }
        try await fetchNotebooks()
        try await syncDocuments()
        try await syncBriefs()
        await readDocuments()
    }

    private func root() async throws -> String? {
        let key = "drive.root"
        if let known = UserDefaults.standard.string(forKey: key), try await Drive.look(known) != nil { return known }
        var root = try await Drive.list("appProperties has { key='squared' and value='root' }").first
        if root == nil {
            guard !Self.reads else { return nil }
            root = try await Drive.makeFolder("Squared", in: nil, ["squared": "root"])
        }
        UserDefaults.standard.set(root?.id, forKey: key)
        return root?.id
    }

    /// Our folder for a folder on Drive. `known` is false for one outside “Squared”.
    private func mine(_ file: String?) -> (known: Bool, id: UUID?) {
        if file == tree.root { return (true, nil) }
        guard let folder = store.folders.first(where: { $0.drive?.file == file }), file != nil else { return (false, nil) }
        return (true, folder.id)
    }

    /// The folder on Drive for one of ours; nil if it isn't there yet.
    private func theirs(_ folder: UUID?) -> String? {
        guard let folder = store.folder(folder) else { return tree.root }
        return folder.drive?.file
    }

    /// A file that the list may have missed.
    private func present(_ id: String?) async throws -> DriveFile? {
        if let file = tree[id] { return file }
        return try await Drive.look(id)
    }

    /// Settles a name and a place: what changed here goes there, otherwise what changed there comes here.
    /// Returns both, and what the two sides now agree on.
    private func settle(_ name: String, _ parent: UUID?, _ place: Place, _ there: DriveFile, ending: String = "") async throws -> (name: String, parent: UUID?, place: Place) {
        let renamed = name != place.name, moved = parent != place.parent
        let up = mine(there.parent)
        let title = ending.isEmpty ? there.name : there.title
        let newName = renamed ? name : title
        let newParent = moved ? parent : up.known ? up.id : place.parent
        let goal = theirs(newParent)
        let rename = renamed && title != newName, move = moved && goal != nil && there.parent != goal
        if rename || move {
            tree.set(try await Drive.change(there.id, name: rename ? newName + ending : nil, from: move ? there.parent : nil, to: move ? goal : nil))
        }
        // If its new folder isn't on Drive yet, it moves there the next time.
        return (newName, newParent, Place(file: there.id, name: newName, parent: moved && goal == nil ? place.parent : newParent))
    }

    // MARK: Folders

    private func throwAway() async throws {
        let files = store.goneFiles, books = store.goneBooks
        for id in files {
            if try await present(id) != nil { _ = try await Drive.change(id, trash: true) }
            tree.remove(id)
        }
        for file in tree.files where file.book.map(books.contains) ?? false {
            _ = try await Drive.change(file.id, trash: true)
            tree.remove(file.id)
        }
        if !files.isEmpty || !books.isEmpty { store.forgetGone(files: files, books: books) }
    }

    private func syncFolders() async throws {
        for there in tree.folders {
            let place = Place(file: there.id, name: there.name, parent: mine(there.parent).id)
            if let folder = store.folders.first(where: { $0.drive?.file == there.id }) {
                if Self.reads { store.update(folder: folder.id, quietly: true) { ($0.name, $0.parent, $0.drive) = (place.name, place.parent, place) } }
            } else if let id = there.appProperties?["folder"].flatMap(UUID.init), let folder = store.folder(id), folder.drive == nil {
                store.update(folder: id, quietly: true) { $0.drive = place }
            } else {
                let id = there.appProperties?["folder"].flatMap(UUID.init)
                store.adopt(Folder(id: id.flatMap { store.folder($0) == nil ? $0 : nil } ?? UUID(), name: there.name, parent: place.parent, drive: place))
            }
        }
        if Self.reads {
            for folder in store.folders where folder.drive != nil && tree[folder.drive?.file] == nil { store.forget(folder: folder.id) }
            return
        }
        try await each(store.foldersTopDown) { folder in
            if let place = folder.drive, let there = try await present(place.file) {
                let (name, parent, agreed) = try await settle(folder.name, folder.parent, place, there)
                store.update(folder: folder.id, quietly: true) {
                    if $0.name == folder.name { $0.name = name }
                    if $0.parent == folder.parent { $0.parent = parent }
                    $0.drive = agreed
                }
            } else if folder.drive != nil, !store.hasNotebooks(in: folder.id) {
                // Deleted on Drive, and nothing written is in it.
                store.forget(folder: folder.id)
            } else if let up = theirs(folder.parent) {
                let made = try await Drive.makeFolder(folder.name, in: up, ["squared": "folder", "folder": folder.id.uuidString])
                tree.set(made)
                store.update(folder: folder.id, quietly: true) { $0.drive = Place(file: made.id, name: folder.name, parent: folder.parent) }
            }
        }
    }

    // MARK: Notebooks

    private static func older(_ stamp: Double?, than date: Date) -> Bool { (stamp ?? 0) < date.timeIntervalSince1970 - 0.001 }

    private func saveNotebooks() async throws {
        var originals = tree.originals?.id
        try await each(store.notebooks) { book in
            guard let book = store[book.id] else { return }
            // While it is being written in, only every few minutes: with a PDF inside it can be large.
            if store.inUse.contains(book.id), let saved = book.saved, book.saved != book.stamp, saved.timeIntervalSinceNow > (book.papers.isEmpty ? -120 : -600), UIApplication.shared.applicationState == .active { return }
            // Without the PDFs behind its pages it isn't whole, and mustn't go over what is on Drive.
            guard book.papers.allSatisfy({ FileManager.default.fileExists(atPath: Papers.file(book.id, $0).path) }) else { return }
            let pdf = try await present(book.drive?.file) ?? tree.first("pdf", book.id)
            let ink = try await present(book.original) ?? tree.first("ink", book.id)
            var name = book.name, parent = book.folder, agreed: Place?
            if let pdf {
                let place = book.drive ?? Place(file: pdf.id, name: pdf.title, parent: mine(pdf.parent).id)
                let settled = try await settle(book.name, book.folder, place, pdf, ending: ".pdf")
                (name, parent, agreed) = (settled.name, settled.parent, settled.place)
                if name != place.name, let ink { _ = try await Drive.change(ink.id, name: name + ".squared") }
            }
            guard let up = agreed == nil ? theirs(parent) : tree.root else { return }
            let id = book.id.uuidString
            var seen = pdf, safe = ink
            // The original goes first: after it, what was written may go into a PDF that lay there before.
            if ink == nil || Self.older(ink?.stamp, than: book.stamp) {
                if originals == nil { originals = try await Drive.makeFolder("Originals (for the app)", in: tree.root, ["squared": "originals"]).id }
                for paper in book.papers where tree.paper(paper, book.id) == nil {
                    tree.set(try await Drive.put(Data(contentsOf: Papers.file(book.id, paper), options: .mappedIfSafe), name: paper, type: "application/pdf", in: originals!, ["squared": "paper", "book": id, "paper": paper]))
                }
                let data = try await Task.detached(priority: .utility) { try Export.pack(book) }.value
                safe = try await Drive.put(data, name: name + ".squared", type: "application/octet-stream", in: originals!, over: ink?.id,
                                           ["squared": "ink", "book": id, "stamp": String(book.stamp.timeIntervalSince1970)])
            }
            if pdf == nil || Self.older(pdf?.stamp, than: book.changed) {
                let marks = ["squared": "pdf", "book": id, "stamp": String(book.changed.timeIntervalSince1970)]
                if let pdf, pdf.kind == nil, book.taken == book.changed {
                    // A PDF that lay there before is left as it is until something is written on it.
                    seen = try await Drive.change(pdf.id, properties: marks)
                } else {
                    let data = await Studio.make { Export.pdf(book) }
                    seen = try await Drive.put(data, name: name + ".pdf", type: "application/pdf", in: up, over: pdf?.id, marks)
                }
            }
            if let seen { tree.set(seen) }
            if let safe { tree.set(safe) }
            store.update(book.id, quietly: true) {
                if $0.name == book.name { $0.name = name }
                if $0.folder == book.folder { $0.folder = parent }
                $0.drive = agreed ?? Place(file: seen?.id ?? "", name: name, parent: parent)
                $0.original = safe?.id
                $0.saved = book.stamp
            }
        }
    }

    /// Notebooks that are on Drive but not here, and on the iPhone the ones that have changed.
    private func fetchNotebooks() async throws {
        let inks = tree.files.filter { $0.kind == "ink" }
        try await each(inks) { ink in
            guard let id = ink.book else { return }
            let pdf = tree.first("pdf", id)
            if !Self.reads, store.bin.contains(where: { $0.id == id }) {
                // Deleted here, but Drive's list hadn't caught up then.
                for file in [ink, pdf].compactMap({ $0 }) { _ = try await Drive.change(file.id, trash: true) }
                return
            }
            let place = pdf.map { Place(file: $0.id, name: $0.title, parent: mine($0.parent).id) }
            if let mine = store[id] {
                let newer = (ink.stamp ?? 0) > (mine.saved?.timeIntervalSince1970 ?? 0) + 0.001
                let untouched = mine.saved.map { !Self.older($0.timeIntervalSince1970, than: mine.stamp) } ?? false
                guard newer, Self.reads || untouched, !store.inUse.contains(id) else {
                    if Self.reads, let place { store.update(id, quietly: true) { ($0.name, $0.folder, $0.drive) = (place.name, place.parent, place) } }
                    return
                }
            }
            for paper in tree.files where paper.kind == "paper" && paper.book == id {
                guard let name = paper.appProperties?["paper"], !FileManager.default.fileExists(atPath: Papers.file(id, name).path) else { continue }
                let data = try await Drive.download(paper.id)
                try Disk.queue.sync { try Disk.write(data, to: Papers.file(id, name)) }
            }
            let data = try await Drive.download(ink.id)
            var book = try await Task.detached { try Export.unpack(data) }.value
            if let place { (book.name, book.folder, book.drive) = (place.name, place.parent, place) }
            book.open = min(store[id]?.open ?? book.open, book.pages.count - 1)
            book.original = ink.id
            book.saved = Date(timeIntervalSince1970: ink.stamp ?? book.stamp.timeIntervalSince1970)
            store.adopt(book)
            fetched()
        }
        guard Self.reads else { return }
        for book in store.notebooks where book.original != nil && !inks.contains(where: { $0.book == book.id }) { store.drop(book.id) }
    }

    // MARK: Documents

    private func syncDocuments() async throws {
        let originals = tree.originals?.id
        // One that was made into a notebook is no document any more.
        let books = Set(store.notebooks.compactMap { $0.drive?.file })
        let shown = tree.files.filter { !$0.isFolder && ($0.kind == nil || $0.kind == "brief") && ($0.parent != originals || originals == nil) && !books.contains($0.id) }
        let before = store.documents
        var after: [Document] = []
        try await each(shown) { there in
            var name = there.name, parent = mine(there.parent).id, agreed: Place?
            if !Self.reads, let document = before.first(where: { $0.id == there.id }), let place = document.place {
                let settled = try await settle(document.name, document.folder, place, there)
                (name, parent, agreed) = (settled.name, settled.parent, settled.place)
            }
            after.append(Document(id: there.id, name: name, type: there.mimeType, folder: parent, version: there.version, size: there.size.flatMap(Int.init),
                                  place: agreed ?? Place(file: there.id, name: name, parent: parent), brief: there.kind == "brief"))
        }
        if !Self.reads {
            try await each(before.filter(\.waiting)) { document in
                guard let up = theirs(document.folder), store.document(document.id) != nil else { return }
                let file = Disk.outbox.appending(path: document.id).appending(path: document.name)
                let real = FileManager.default.fileExists(atPath: file.path) ? file : try Self.only(in: file.deletingLastPathComponent())
                let made = try await Drive.put(Data(contentsOf: real, options: .mappedIfSafe), name: document.name, type: document.type, in: up)
                let new = Document(id: made.id, name: document.name, type: made.mimeType, folder: document.folder, version: made.version, size: made.size.flatMap(Int.init),
                                   place: Place(file: made.id, name: document.name, parent: document.folder))
                let copy = Self.copy(new, ending: nil)
                try? FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.moveItem(at: real, to: copy)
                try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
                after.append(new)
                store.setDocuments(store.documents.filter { $0.id != document.id } + [new])
            }
        }
        // What was changed here in the meantime stays changed.
        let now = store.documents
        for index in after.indices {
            guard let old = before.first(where: { $0.id == after[index].id }), let current = now.first(where: { $0.id == old.id }) else { continue }
            if current.name != old.name { after[index].name = current.name }
            if current.folder != old.folder { after[index].folder = current.folder }
        }
        after.removeAll { store.goneFiles.contains($0.id) }
        // One that couldn't be looked at this time isn't gone.
        let missing = now.filter { document in !after.contains { $0.id == document.id } && (document.waiting || tree[document.id] != nil) }
        store.setDocuments(after + missing)
    }

    private static func only(in folder: URL) throws -> URL {
        guard let file = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first else { throw CocoaError(.fileNoSuchFile) }
        return file
    }

    // MARK: Course briefs

    private func syncBriefs() async throws {
        try await each(store.folders.filter { $0.drive != nil }) { folder in
            let there = try await present(folder.brief) ?? tree.files.first { $0.kind == "brief" && $0.appProperties?["folder"] == folder.id.uuidString }
            let text = folder.course, version = text.map { Insecure.MD5.hash(data: Data($0.utf8)).map { String(format: "%02x", $0) }.joined() }
            @MainActor func agree(_ course: String?, _ file: String?, _ version: String?) {
                store.update(folder: folder.id, quietly: true) {
                    if $0.course == folder.course { $0.course = course }
                    ($0.brief, $0.briefVersion) = (file, version)
                }
            }
            if let there {
                if there.version == version {
                    agree(text, there.id, version)
                } else if Self.reads || text == nil && folder.briefVersion == nil || version == folder.briefVersion {
                    let new = String(decoding: try await Drive.download(there.id), as: UTF8.self)
                    agree(new, there.id, there.version)
                } else if text == nil {
                    _ = try await Drive.change(there.id, trash: true)
                    agree(nil, nil, nil)
                } else if let text {
                    let new = try await Drive.put(Data(text.utf8), name: there.name, type: "text/markdown", in: "", over: there.id)
                    agree(text, new.id, new.version)
                }
            } else if folder.brief != nil, version == folder.briefVersion {
                // Deleted on Drive.
                agree(nil, nil, nil)
            } else if let text, let up = theirs(folder.id), !Self.reads {
                let new = try await Drive.put(Data(text.utf8), name: "Instructions for Claude.md", type: "text/markdown", in: up, ["squared": "brief", "folder": folder.id.uuidString])
                agree(text, new.id, new.version)
            }
        }
    }

    // MARK: Reading documents

    /// The copy of a document on this device, fetched if need be. Google's own kinds come as a PDF.
    func file(_ document: Document) async throws -> URL {
        if document.waiting { return try Self.only(in: Disk.outbox.appending(path: document.id)) }
        let google = document.type.hasPrefix("application/vnd.google-apps.")
        let place = Self.copy(document, ending: google ? "pdf" : nil)
        if FileManager.default.fileExists(atPath: place.path) { return place }
        if google, !["document", "spreadsheet", "presentation", "drawing"].contains(document.type.split(separator: ".").last.map(String.init) ?? "") {
            throw Trouble(text: "“\(document.name)” opens only in Google Drive.")
        }
        let data = google ? try await Drive.export(document.id, as: "application/pdf") : try await Drive.download(document.id)
        try Disk.write(data, to: place)
        return place
    }

    private static func copy(_ document: Document, ending: String?) -> URL {
        let version = document.version.filter { $0.isLetter || $0.isNumber }
        let name = document.name.replacingOccurrences(of: "/", with: "-") + (ending.map { "." + $0 } ?? "")
        return URL.cachesDirectory.appending(path: "Drive").appending(path: document.id + "-" + version).appending(path: name)
    }

    /// Keeps the words of the text documents at hand, for the questions.
    private func readDocuments() async {
        for document in store.documents where document.isText && !document.brief && !document.waiting && (document.size ?? 0) < 300_000 {
            let key = document.id + document.version
            guard words[key] == nil, !Task.isCancelled else { continue }
            let place = Self.copy(document, ending: "words")
            if let data = try? Data(contentsOf: place) {
                words[key] = String(decoding: data, as: UTF8.self)
                continue
            }
            let google = document.type.hasPrefix("application/vnd.google-apps.")
            guard let data = google ? try? await Drive.export(document.id, as: "text/markdown") : try? await Drive.download(document.id) else { continue }
            try? Disk.write(data, to: place)
            words[key] = String(decoding: data, as: UTF8.self)
        }
    }

    /// What a question in this notebook takes along: the briefs of its course and the text
    /// documents beside them, the nearest folder first.
    func knowledge(_ id: UUID) -> (names: [String], text: String) {
        guard let notebook = store[id] else { return ([], "") }
        var names: [String] = [], parts: [String] = [], room = 60_000
        func add(_ name: String, _ title: String, _ text: String?) {
            guard let text, !text.isEmpty, room > 500 else { return }
            names.append(name)
            parts.append("# " + title + "\n" + text.prefix(room))
            room -= text.count
        }
        add(String(localized: "your instructions for this notebook"), "The user's instructions for this notebook", notebook.course)
        for folder in store.path(notebook.folder).reversed() {
            add(String(localized: "your instructions for \(folder.name)"), "The user's instructions for the course “\(folder.name)”", folder.course)
            for document in store.documents(in: folder.id) where document.isText && !document.brief {
                add(document.name, "Document “\(document.name)” in the folder “\(folder.name)”", words[document.id + document.version])
            }
        }
        return (names, parts.joined(separator: "\n\n"))
    }
}
