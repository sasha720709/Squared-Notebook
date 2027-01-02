import Foundation
import Observation
import UIKit

/// Keeps a copy of everything in a place that belongs to the user, so that it comes back after the app was deleted, and
/// on their other devices: their iCloud (ICloud.swift) or their Google Drive (OnDrive.swift). It lies there side by side:
/// Notebooks/<id>: a notebook with its ink
/// Papers/<id>/<name>: a PDF behind its pages, never changed
/// Folders/<id>: a folder
/// Files/<id> and Data/<id>: what another file is called, and the file itself
/// Setup/iPad and Setup/iPhone: how the app is set up there, and with -AI behind it what was chosen for the AI
/// Gone/<kind>/<id>: it was deleted. Nothing else ever counts as deleted: what is only missing is not.
@MainActor @Observable
class Keeper {
    /// Whether the user wants it.
    var on: Bool
    /// Nil until it is known whether it can be used on this device.
    var reachable: Bool?
    private(set) var busy = false
    var trouble: String?
    /// So many notebooks are still on the way here, and so many files on the way there.
    private(set) var coming = 0
    private(set) var going = 0
    /// Everything has been compared at least once since the app was opened.
    private(set) var compared = false
    /// Everything that is on this device is there too.
    private(set) var whole = false

    /// Called when notebooks have come.
    @ObservationIgnored var fetched: () -> Void = {}
    /// Called when everything is there.
    @ObservationIgnored var arrived: () -> Void = {}
    @ObservationIgnored let store: Store
    @ObservationIgnored private let name: String
    /// What is there is read at once, instead of coming by itself.
    @ObservationIgnored let direct: Bool
    private var versions: Versions { .shared }
    /// Since when there is a list.
    @ObservationIgnored var since = Date.distantFuture
    @ObservationIgnored var run: Task<Void, Never>?
    @ObservationIgnored private var soon: Task<Void, Never>?
    @ObservationIgnored private var due = Date.distantFuture
    @ObservationIgnored private var again = false
    @ObservationIgnored private var problem: Error?
    @ObservationIgnored var list: [String: Spot] = [:]
    /// What was just done there, until the list says so too: a file, or none.
    @ObservationIgnored var done: [String: Spot?] = [:]
    @ObservationIgnored var state: State
    /// This device and the place knew each other already when the app was opened.
    @ObservationIgnored var known = false
    /// When a notebook that is open was saved last.
    @ObservationIgnored private var saved: [UUID: Date] = [:]

    /// A file there.
    struct Spot {
        var url: URL
        var date: Date
        /// Its newest version is on this device.
        var here = true
        var up = false
        var clash = false
        var full = false
        /// Its bytes and its version, where the place knows them.
        var sum: String?
        var version: String?
    }

    struct Rival {
        var read: () async throws -> Data
        var settle: () async throws -> Void
    }

    /// Somebody else was faster. It is looked at anew.
    struct Later: Error {}

    /// Something as both sides last agreed.
    struct Mark: Codable {
        /// What it was like here.
        var mine: String
        /// The bytes there, and their date.
        var bytes: String
        var theirs: Date?
        /// When the notebook was changed last.
        var changed: Date?
    }

    struct State: Codable {
        var account: Data?
        var marks: [String: Mark] = [:]
        /// Deleted here, and the place doesn't know yet.
        var gone: Set<String> = []
        /// Only for iCloud, and for older builds: see Versions.swift.
        var past: [String: [Date]]?
        var writers: [String: [String: Date]]?
        /// Only on Drive: see OnDrive.swift.
        var writing: [String: Writing]?
        var over: [String: [Writing]]?
    }

    /// A file on Drive, and one of its versions.
    struct Writing: Codable, Hashable {
        var file: String
        var version: String
    }

    init(_ store: Store, _ name: String, on: Bool, direct: Bool = false) {
        (self.store, self.name, self.direct) = (store, name, direct)
        self.on = UserDefaults.standard.object(forKey: name) as? Bool ?? on
        state = (try? Data(contentsOf: Self.file(name))).flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
        known = !state.marks.isEmpty
    }

    private static func file(_ name: String) -> URL { URL.applicationSupportDirectory.appending(path: name + ".json") }

    /// Hears what happens to the notebooks from now on.
    func listen() {
        Versions.shared.ask { [weak self] in self?.buried($0) == true }
        let before = store.changed, gone = store.removed
        store.changed = { [weak self] in
            before()
            self?.later(10)
        }
        store.removed = { [weak self] keys in
            gone(keys)
            guard let self else { return }
            // What was never there needs no word about it. But it may be on its way at this very moment.
            state.gone.formUnion(keys.filter { self.state.marks[$0] != nil || self.run != nil })
            keep()
        }
    }

    // MARK: When

    func turn(_ on: Bool) {
        self.on = on
        UserDefaults.standard.set(on, forKey: name)
        stop()
        if on { sync() }
    }

    func stop() {
        soon?.cancel()
        run?.cancel()
        (soon, since) = (nil, .distantFuture)
        (list, done) = ([:], [:])
        (reachable, compared, whole, trouble, coming, going) = (nil, false, false, nil, 0, 0)
    }

    /// The earliest of all that ask for it counts.
    func later(_ seconds: Double) {
        let time = Date.now + seconds
        guard on, soon == nil || time < due else { return }
        soon?.cancel()
        due = time
        soon = Task {
            try? await Task.sleep(for: .seconds(seconds * Gadget.pace))
            guard !Task.isCancelled else { return }
            soon = nil
            sync()
        }
    }

    @discardableResult func sync() -> Task<Void, Never>? {
        guard on else { return nil }
        if let run {
            again = true
            return run
        }
        let task = Task {
            repeat {
                again = false
                do {
                    if try await ready() {
                        busy = true
                        problem = nil
                        try await exchange()
                        try Task.checkCancellation()
                        trouble = problem?.localizedDescription
                        if list.values.contains(where: \.full) { trouble = String(localized: "Your iCloud is full. Free some space, or get more, in the Settings app under your name.") }
                        compared = true
                        if whole { arrived() }
                    }
                } catch is CancellationError {
                } catch { failed(error) }
            } while again && !Task.isCancelled
            busy = false
            run = nil
            // It was switched off and on again, or another account came, in the meantime.
            if again || Task.isCancelled, on { later(1) }
        }
        run = task
        return task
    }

    /// The app is going to the background: iOS leaves it half a minute. What is in iCloud's place by then, iOS sends by itself.
    func finish() {
        guard on, reachable == true else { return }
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

    // MARK: One round

    private func exchange() async throws {
        try await look()
        var came = false
        coming = 0
        try await tellGone()
        let marks = await versions.prints()
        try await hearGone(marks)
        for place in Setup.places { try await each { try await self.setup(place) } }
        for folder in Set(store.folders.map(\.id)).union(ids("Folders")) { try await each { try await self.folder(folder) } }
        // The last used first: after a new start, that is what is looked for.
        let here = store.recent.map(\.id), there = ids("Notebooks").subtracting(here)
        if direct { coming = there.count { !state.gone.contains("Notebooks/" + $0.uuidString) } }
        for id in there.sorted(by: { date("Notebooks", $0) > date("Notebooks", $1) }) + here {
            try await each { if try await self.notebook(id, marks[id]) { came = true } }
            if direct, coming > 0 { coming -= 1 }
        }
        for id in Set(store.documents.filter(\.waiting).map(\.id)).union(list.keys.filter { $0.hasPrefix("Files/") }.map { String($0.dropFirst(6)) }) {
            try await each { try await self.file(id) }
        }
        going = list.values.filter { !$0.up }.count
        keep()
        whole = problem == nil && coming == 0 && going == 0 && state.gone.isEmpty && isThere
        if came { fetched() }
        await tidy()
    }

    private var isThere: Bool {
        store.notebooks.allSatisfy { state.marks["Notebooks/" + $0.id.uuidString]?.changed == $0.changed && list["Notebooks/" + $0.id.uuidString] != nil }
            && store.folders.allSatisfy { state.marks["Folders/" + $0.id.uuidString] != nil }
            && store.documents.allSatisfy { !$0.waiting || state.marks["Files/" + $0.id] != nil }
    }

    /// One thing that fails doesn't hold up the others.
    private func each(_ work: () async throws -> Void) async throws {
        try Task.checkCancellation()
        do { try await work() } catch is CancellationError { throw CancellationError() } catch is Later { later(2) } catch {
            // Without a connection, or signed out, the others wouldn't come through either.
            if direct, error is URLError || error is Google.SignedOut { throw error }
            if problem == nil { problem = error }
        }
    }

    private func ids(_ kind: String) -> Set<UUID> { Set(list.keys.filter { $0.hasPrefix(kind + "/") }.compactMap { UUID(uuidString: String($0.dropFirst(kind.count + 1))) }) }
    private func date(_ kind: String, _ id: UUID) -> Date { list[kind + "/" + id.uuidString]?.date ?? .distantPast }

    private func agree(_ key: String, _ mark: Mark) {
        state.marks[key] = mark
        if let date = mark.changed, let id = UUID(uuidString: String(key.split(separator: "/").last ?? "")) { versions.agree(id, date) }
    }

    func keep() {
        versions.keep()
        guard let data = try? JSONEncoder().encode(state) else { return }
        let file = Self.file(name)
        Disk.queue.async { try? Disk.write(data, to: file) }
    }

    // MARK: Deleted

    private static func grave(_ key: String) -> String { "Gone/" + key }

    /// A notebook that was deleted, here or on another device.
    func buried(_ id: UUID) -> Bool { list[Self.grave("Notebooks/" + id.uuidString)] != nil }

    private func tellGone() async throws {
        for key in state.gone {
            let id = String(key.split(separator: "/").last ?? "")
            // It was only replaced, or taken back at once. If it was in the bin meanwhile, it is as good as new.
            let back = key.hasPrefix("Folders/") ? store.folder(UUID(uuidString: id)) != nil : key.hasPrefix("Files/") ? store.document(id) != nil : UUID(uuidString: id).flatMap { store[$0] } != nil
            if !back {
                try await write(Data("gone".utf8), Self.grave(key))
                try await clear(key)
            }
            state.marks[key] = nil
            state.gone.remove(key)
            keep()
        }
    }

    /// Removes something with all that belongs to it.
    private func clear(_ key: String) async throws {
        let id = String(key.split(separator: "/").last ?? "")
        for other in list.keys where other == key || other == "Data/" + id || other.hasPrefix("Papers/" + id + "/") { try await remove(other) }
    }

    /// What was deleted on another device goes to the bin here too, unless it has changed here since.
    private func hearGone(_ marks: [UUID: String]) async throws {
        for grave in list.keys where grave.hasPrefix("Gone/") {
            let key = String(grave.dropFirst(5)), id = String(key.split(separator: "/").last ?? "")
            let agreed = state.marks[key]?.mine
            var here = false, same = false
            // What an older build only had from Drive, and iCloud never heard of, doesn't bring back what was deleted
            // on another device since.
            if key.hasPrefix("Notebooks/"), let id = UUID(uuidString: id), let book = store[id] {
                (here, same) = (true, agreed == nil ? Guide.fresh(book) || book.original != nil && book.saved == book.stamp : agreed == marks[id])
                if same, store.inUse.contains(id) { continue }
                if same { store.delete(.notebook(id)) }
            } else if key.hasPrefix("Folders/"), let folder = store.folder(UUID(uuidString: id)) {
                (here, same) = (true, agreed == nil ? folder.drive != nil : agreed == Versions.print(folder))
                // What is still in it moves to the top.
                if same { store.forget(folder: folder.id) }
            } else if key.hasPrefix("Files/"), let document = store.document(id) {
                (here, same) = (true, agreed == nil ? UUID(uuidString: String(id.dropFirst(4))) == nil : agreed == Versions.print(document))
                if same { store.delete(.document(id)) }
            }
            if here, !same {
                // It lives on.
                try await remove(grave)
            } else {
                state.marks[key] = nil
                state.gone.remove(key)
                if let grave = list[grave], let left = list[key], grave.date > left.date { try await clear(key) }
                // Not to be fetched again in this round.
                list[key] = nil
            }
        }
    }

    // MARK: Both sides

    private enum Theirs {
        /// As it was agreed.
        case same
        case new(Data, String)
        /// It is still on its way to this device.
        case waiting
        case none
    }

    private func theirs(_ key: String) async throws -> Theirs {
        guard let spot = list[key] else { return .none }
        if let known = state.marks[key]?.theirs, known == spot.date { return .same }
        if let known = state.marks[key]?.bytes, known == spot.sum { return .same }
        guard spot.here else {
            try await bring(spot)
            return .waiting
        }
        let data = try await read(spot.url), bytes = try await Self.off { data.sum }
        if state.marks[key]?.bytes == bytes {
            state.marks[key]?.theirs = spot.date
            return .same
        }
        return .new(data, bytes)
    }

    /// Something that both sides had once is missing there. The list may only not be complete yet.
    private func unsure(_ key: String) -> Bool {
        guard state.marks[key] != nil, list[key] == nil, since.timeIntervalSinceNow > -60 else { return false }
        later(65)
        return true
    }

    /// False for what was deleted here a moment ago. What is missing here for no reason comes anew.
    private func ask(_ key: String, _ here: Bool) -> Bool {
        guard !state.gone.contains(key) else { return false }
        if !here { state.marks[key] = nil }
        return true
    }

    /// How the app is set up. It comes back once, to where that wasn't done yet. A device that has its own keeps it.
    private func setup(_ key: String) async throws {
        let mark = state.marks[key]
        var there: [String: Any] = [:]
        if mark == nil {
            if let spot = list[key] {
                guard spot.here else { return try await bring(spot) }
                there = Setup.unpack(try await read(spot.url))
                Setup.take(there, key)
            } else if Setup.here(key).isEmpty { return } else if !known, since.timeIntervalSinceNow > -60 {
                // On a new device the list may only not be complete yet, and what is there would be lost.
                return later(65)
            }
        }
        let mine = Setup.here(key), print = Setup.print(mine)
        guard mark?.mine != print || list[key] == nil, !unsure(key) else { return }
        if mark != nil, let spot = list[key], spot.here { there = Setup.unpack(try await read(spot.url)) }
        let all = Setup.strange(there, key).merging(mine) { $1 }
        if Setup.print(all) != Setup.print(there) || list[key] == nil { try await write(try Setup.pack(all), key) }
        state.marks[key] = Mark(mine: print, bytes: "")
        keep()
    }

    private func folder(_ id: UUID) async throws {
        let key = "Folders/" + id.uuidString, mine = store.folder(id), print = mine.map { Versions.print($0) }
        guard ask(key, mine != nil) else { return }
        switch try await theirs(key) {
        case .waiting: return
        case .new(let data, let bytes):
            guard var new = try? JSONDecoder().decode(Folder.self, from: data), store.folder(id) == mine else { return }
            (new.drive, new.brief, new.briefVersion) = (mine?.drive, mine?.brief, mine?.briefVersion)
            store.adopt(new)
            state.marks[key] = Mark(mine: Versions.print(new), bytes: bytes, theirs: list[key]?.date)
        default:
            guard let mine, let print, state.marks[key]?.mine != print || list[key] == nil, !unsure(key) else { return }
            let data = try Versions.plain(Versions.bare(mine))
            try await write(data, key)
            state.marks[key] = Mark(mine: print, bytes: data.sum)
        }
    }

    private func file(_ id: String) async throws {
        let key = "Files/" + id, body = "Data/" + id, mine = store.document(id), print = mine.map { Versions.print($0) }
        guard ask(key, mine != nil) else { return }
        guard mine == nil || mine?.waiting == true else { return }
        switch try await theirs(key) {
        case .waiting: return
        case .new(let data, let bytes):
            guard let new = try? JSONDecoder().decode(Document.self, from: data), new.waiting, new.id == id else { return }
            if mine == nil {
                guard let spot = list[body] else { return }
                guard spot.here else { return try await bring(spot) }
                let data = try await read(spot.url)
                let file = Disk.outbox.appending(path: id).appending(path: new.name.replacingOccurrences(of: "/", with: "-"))
                try await Self.off { try Disk.write(data, to: file) }
            }
            guard store.document(id) == mine else { return }
            store.adopt(new)
            state.marks[key] = Mark(mine: Versions.print(new), bytes: bytes, theirs: list[key]?.date)
        default:
            guard let mine, let print, state.marks[key]?.mine != print || list[key] == nil, !unsure(key) else { return }
            if list[body] == nil {
                let folder = Disk.outbox.appending(path: id)
                guard let file = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first else { return }
                try await write(try await Self.off { try Data(contentsOf: file, options: .mappedIfSafe) }, body)
            }
            let data = try Versions.plain(mine)
            try await write(data, key)
            state.marks[key] = Mark(mine: print, bytes: data.sum)
        }
    }

    /// Returns whether it has come from there.
    private func notebook(_ id: UUID, _ print: String?) async throws -> Bool {
        let key = "Notebooks/" + id.uuidString
        guard ask(key, store[id] != nil) else { return false }
        // Taken out of the bin on another device.
        if store[id] == nil, list[key] != nil, store.bin.contains(where: { $0.id == id }) { store.putBack(id) }
        if let spot = list[key], spot.clash, spot.here { try await untangle(spot, id) }
        let open = store.inUse.contains(id)
        switch try await theirs(key) {
        case .waiting:
            coming += 1
            return false
        case .new(let data, let bytes):
            guard !open else { return false }
            let new = try await Self.off { try Export.notebook(in: data) }
            guard new.id == id, try await papers(of: new) else { return false }
            let mark = state.marks[key], mine = store[id]
            if let mine {
                switch versions.choose(mine, new, touched: mark?.mine != print || print == nil, agreed: mark != nil, base: mark?.changed) {
                case .mine(let asked):
                    if asked { try await Self.off { try Export.takeChat(data) } }
                    return try await up(mine, print)
                case .theirs(let apart):
                    if apart { try await double(try await Self.off { try Export.pack(mine) }) }
                }
            }
            let files = try await Self.off { try Export.lay(data).files }
            // It may have been opened while they were laid ready. Then its pages are on the screen as they were, and would
            // be written over the new ones.
            guard store[id] == mine, !store.inUse.contains(id) else {
                try? FileManager.default.removeItem(at: files)
                if !store.inUse.contains(id) { later(2) }
                return false
            }
            Gadget.writes(self, id)
            try Export.put(files, id)
            // What was on Drive is a matter of this device.
            var book = new
            book.writers = nil
            (book.drive, book.original, book.saved, book.taken) = (mine?.drive, mine?.original, mine == nil ? new.stamp : mine?.saved, mine?.taken)
            book.seen = [mine?.seen, new.seen].compactMap { $0 }.max()
            book.open = min(mine?.open ?? new.open, max(new.pages.count - 1, 0))
            store.adopt(book)
            versions.sign(id, new.writers)
            agree(key, Mark(mine: try await Self.off { [book] in Versions.print(book) }, bytes: bytes, theirs: list[key]?.date, changed: book.changed))
            keep()
            return true
        case .same, .none:
            guard let mine = store[id], let print else { return false }
            guard state.marks[key]?.mine != print || list[key] == nil, !unsure(key) else { return false }
            return try await up(mine, print)
        }
    }

    private func up(_ book: Notebook, _ print: String?) async throws -> Bool {
        // While it is being written in, only every two minutes.
        if store.inUse.contains(book.id), UIApplication.shared.applicationState == .active, let last = saved[book.id], last.timeIntervalSinceNow > -120 {
            later(120)
            return false
        }
        // Without the PDFs behind its pages it isn't whole.
        guard let print, book.papers.allSatisfy({ FileManager.default.fileExists(atPath: Papers.file(book.id, $0).path) }) else { return false }
        for paper in book.papers where list["Papers/\(book.id.uuidString)/\(paper)"] == nil {
            try await write(try await Self.off { try Data(contentsOf: Papers.file(book.id, paper), options: .mappedIfSafe) }, "Papers/\(book.id.uuidString)/\(paper)")
        }
        var bare = Versions.bare(book)
        (bare.open, bare.seen, bare.writers) = (book.open, book.seen, versions.writers(of: book))
        let (data, bytes) = try await Self.off { [bare] in
            let data = try Export.pack(bare)
            return (data, data.sum)
        }
        // While somebody moves to another place, both are on, and the other one may have put another version here meanwhile.
        // Then the ink in this would be of that one, and the rest not.
        func same() -> Bool { store[book.id]?.changed == book.changed || store.inUse.contains(book.id) }
        guard same() else {
            later(2)
            return false
        }
        let key = "Notebooks/" + book.id.uuidString
        try await write(data, key)
        saved[book.id] = .now
        if same() { versions.sign(book.id, bare.writers) }
        agree(key, Mark(mine: print, bytes: bytes, changed: book.changed))
        keep()
        return false
    }

    /// Whether the PDFs behind the pages are here. Those that aren't are fetched.
    private func papers(of book: Notebook) async throws -> Bool {
        var all = true
        for paper in book.papers where !FileManager.default.fileExists(atPath: Papers.file(book.id, paper).path) {
            guard let spot = list["Papers/\(book.id.uuidString)/\(paper)"], spot.here else {
                if let spot = list["Papers/\(book.id.uuidString)/\(paper)"] { try await bring(spot) }
                all = false
                continue
            }
            let data = try await read(spot.url)
            try await Self.off { try Disk.queue.sync { try Disk.write(data, to: Papers.file(book.id, paper)) } }
        }
        if !all { coming += 1 }
        return all
    }

    /// The place got two versions at once, and one of them counts. The others become notebooks of their own, but only if something
    /// was written in both. Where one is just older, the newer one stays.
    private func untangle(_ spot: Spot, _ id: UUID) async throws {
        let key = "Notebooks/" + id.uuidString
        for rival in try await rivals(key, spot) {
            let data = try await rival.read()
            let now = try await read(spot.url)
            let (other, chosen) = try await Self.off { (try Export.notebook(in: data), try Export.notebook(in: now)) }
            if versions.holds(chosen, other) {
                if store[id] != nil, !store.inUse.contains(id) { try await Self.off { try Export.takeChat(data) } }
            } else if versions.holds(other, chosen) {
                try await write(data, key)
            } else if chosen.writers != nil, let mine = store[id].flatMap(versions.signed), versions.holds(mine, other) {
                // It is still here, maybe with more in it: what becomes of it is seen when the chosen one comes in.
            } else {
                guard try await papers(of: other) else { return }
                try await double(data)
            }
            try await rival.settle()
        }
        try await settled(spot)
    }

    private func double(_ data: Data) async throws { if try await versions.double(data) { fetched() } }

    // MARK: Files

    nonisolated private static let queue = DispatchQueue(label: "keeper", qos: .utility)

    /// Files in iCloud may be locked for a moment, so whoever waits for them does it on a thread of its own.
    nonisolated static func off<Result>(_ work: @escaping () throws -> Result) async throws -> Result {
        try await withCheckedThrowingContinuation { next in queue.async { next.resume(with: Swift.Result { try autoreleasepool(invoking: work) }) } }
    }

    // MARK: What each place does in its own way

    /// Gets ready to look. False as long as that isn't possible.
    func ready() async throws -> Bool { false }
    /// Takes the list as it is there now.
    func look() async throws {}
    /// What isn't on this device yet is to come.
    func bring(_ spot: Spot) async throws {}
    func read(_ url: URL) async throws -> Data { throw CocoaError(.fileReadUnknown) }
    func put(_ data: Data, _ key: String) async throws -> Spot { throw CocoaError(.fileWriteUnknown) }
    func drop(_ spot: Spot) async throws {}
    /// Versions of a notebook that were written beside the one that counts there.
    func rivals(_ key: String, _ spot: Spot) async throws -> [Rival] { [] }
    /// None of them is needed any more.
    func settled(_ spot: Spot) async throws {}
    /// After everything was compared.
    func tidy() async {}
    /// A round has ended with this.
    func failed(_ error: Error) { trouble = error.localizedDescription }

    private func write(_ data: Data, _ key: String) async throws {
        try Task.checkCancellation()
        let spot = try await put(data, key)
        list[key] = spot
        done[key] = .some(spot)
    }

    func remove(_ key: String) async throws {
        guard let spot = list[key] else { return }
        try Task.checkCancellation()
        try await drop(spot)
        list[key] = nil
        done[key] = .some(nil)
    }

    /// The list may be older than what was just done.
    func recall() {
        for (key, spot) in done {
            if (list[key] == nil) == (spot == nil) { done[key] = nil } else { list[key] = spot }
        }
    }
}
