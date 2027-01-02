import CryptoKit
import Foundation
import Observation
import SwiftUI
import UIKit

/// Keeps a copy of everything in the user's own iCloud, so that it comes back after the app was deleted, and on
/// their other devices. It lies in the app's hidden place there, side by side:
/// Notebooks~<id>: a notebook with its ink
/// Papers~<id>~<name>: a PDF behind its pages, never changed
/// Folders~<id>: a folder
/// Files~<id> and Data~<id>: what another file is called, and the file itself
/// Setup~iPad and Setup~iPhone: how the app is set up there
/// Gone~<kind>~<id>: it was deleted. Nothing else ever counts as deleted: what is only missing is not.
@MainActor @Observable
final class ICloud {
    static let key = "icloud"

    /// Whether the user wants it. They do until they say no.
    private(set) var on = UserDefaults.standard.object(forKey: ICloud.key) as? Bool ?? true
    /// Nil until it is known whether iCloud can be used on this device.
    private(set) var reachable: Bool?
    private(set) var busy = false
    private(set) var trouble: String?
    /// So many notebooks are still on the way here, and so many files on the way there.
    private(set) var coming = 0
    private(set) var going = 0
    /// Everything has been compared at least once since the app was opened.
    private(set) var compared = false

    /// Called when notebooks have come.
    @ObservationIgnored var fetched: () -> Void = {}
    @ObservationIgnored private let store: Store
    @ObservationIgnored private var place: URL?
    @ObservationIgnored private var query: NSMetadataQuery?
    @ObservationIgnored private var since = Date.distantFuture
    @ObservationIgnored private var ears: [NSObjectProtocol] = []
    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private var soon: Task<Void, Never>?
    @ObservationIgnored private var due = Date.distantFuture
    @ObservationIgnored private var again = false
    @ObservationIgnored private var problem: Error?
    @ObservationIgnored private var list: [String: Spot] = [:]
    /// What was just done there, until the list of iCloud says so too: a file, or none.
    @ObservationIgnored private var done: [String: Spot?] = [:]
    @ObservationIgnored private var state = State.load()
    /// This device and iCloud knew each other already when the app was opened.
    @ObservationIgnored private var known = false
    /// When a notebook that is open was saved last.
    @ObservationIgnored private var saved: [UUID: Date] = [:]

    /// A file in iCloud.
    private struct Spot {
        var url: URL
        var date: Date
        /// Its newest version is on this device.
        var here = true
        var up = false
        var clash = false
        var full = false
    }

    /// Something as both sides last agreed.
    private struct Mark: Codable {
        /// What it was like here.
        var mine: String
        /// The bytes there, and their date.
        var bytes: String
        var theirs: Date?
        /// When the notebook was changed last.
        var changed: Date?
    }

    private struct State: Codable {
        var account: Data?
        var marks: [String: Mark] = [:]
        /// Deleted here, and iCloud doesn't know yet.
        var gone: Set<String> = []
        /// When notebooks had been changed last, each time both sides agreed. A version with one of these dates is
        /// only an older one: nothing was written in it that isn't in the newer.
        var past: [String: [Date]]?
        /// When each device wrote last in the version that is here. Of two versions, one came out of the other if it
        /// has everything that was written in that one.
        var writers: [String: [String: Date]]?

        static let file = URL.applicationSupportDirectory.appending(path: "icloud.json")
        static func load() -> State { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State() }
        func keep() {
            guard let data = try? JSONEncoder().encode(self) else { return }
            Disk.queue.async { try? Disk.write(data, to: Self.file) }
        }
    }

    init(_ store: Store) {
        self.store = store
        known = !state.marks.isEmpty
        let before = store.changed
        store.changed = { [weak self] in
            before()
            self?.later(10)
        }
        store.removed = { [weak self] keys in
            guard let self else { return }
            // What was never there needs no word about it. But it may be on its way at this very moment.
            state.gone.formUnion(keys.filter { self.state.marks[$0] != nil || self.run != nil })
            state.keep()
        }
        ears.append(NotificationCenter.default.addObserver(forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stop()
                self?.sync()
            }
        })
    }

    // MARK: When

    func turn(_ on: Bool) {
        self.on = on
        UserDefaults.standard.set(on, forKey: Self.key)
        stop()
        if on { sync() }
    }

    private func stop() {
        soon?.cancel()
        run?.cancel()
        query?.stop()
        (soon, query, place, since) = (nil, nil, nil, .distantFuture)
        (list, done) = ([:], [:])
        (reachable, compared, trouble, coming, going) = (nil, false, nil, 0, 0)
    }

    /// The earliest of all that ask for it counts.
    private func later(_ seconds: Double) {
        let time = Date.now + seconds
        guard on, soon == nil || time < due else { return }
        soon?.cancel()
        due = time
        soon = Task {
            try? await Task.sleep(for: .seconds(seconds))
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
                    }
                } catch is CancellationError {
                } catch { trouble = error.localizedDescription }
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

    /// Finds the app's place in iCloud and starts to list what is in it. False as long as there is no list.
    private func ready() async throws -> Bool {
        if query != nil { return since != .distantFuture }
        guard let token = FileManager.default.ubiquityIdentityToken,
              let account = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: false),
              // This can take a while the first time.
              let root = await Task.detached(operation: { FileManager.default.url(forUbiquityContainerIdentifier: nil) }).value
        else {
            try Task.checkCancellation()
            reachable = false
            return false
        }
        try Task.checkCancellation()
        let place = root.appending(path: "Open Write")
        try await Self.off { try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true) }
        try Task.checkCancellation()
        self.place = place
        reachable = true
        if !Self.same(state.account, token) {
            // Another iCloud: what was agreed with the last one means nothing there.
            if state.account != nil { (state, known) = (State(), false) }
            state.account = account
            state.keep()
        }
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        query.predicate = NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            ears.append(NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.query === query else { return }
                    if self.since == .distantFuture { self.since = .now }
                    self.later(name == .NSMetadataQueryDidUpdate ? 2 : 0)
                }
            })
        }
        self.query = query
        query.start()
        return false
    }

    private static func same(_ old: Data?, _ token: any NSObjectProtocol) -> Bool {
        guard let old, let reader = try? NSKeyedUnarchiver(forReadingFrom: old) else { return false }
        reader.requiresSecureCoding = false
        return token.isEqual(reader.decodeObject(forKey: NSKeyedArchiveRootObjectKey))
    }

    // MARK: One round

    private func exchange() async throws {
        look()
        var came = false
        coming = 0
        try await tellGone()
        let marks = await prints()
        try await hearGone(marks)
        try await each { try await self.setup() }
        for folder in Set(store.folders.map(\.id)).union(ids("Folders")) { try await each { try await self.folder(folder) } }
        // The last used first: after a new start, that is what is looked for.
        let here = store.recent.map(\.id), there = ids("Notebooks").subtracting(here)
        for id in there.sorted(by: { date("Notebooks", $0) > date("Notebooks", $1) }) + here {
            try await each { if try await self.notebook(id, marks[id]) { came = true } }
        }
        for id in Set(store.documents.filter(\.waiting).map(\.id)).union(list.keys.filter { $0.hasPrefix("Files/") }.map { String($0.dropFirst(6)) }) {
            try await each { try await self.file(id) }
        }
        going = list.values.filter { !$0.up }.count
        state.keep()
        if came { fetched() }
        await thin()
    }

    /// One thing that fails doesn't hold up the others.
    private func each(_ work: () async throws -> Void) async throws {
        try Task.checkCancellation()
        do { try await work() } catch is CancellationError { throw CancellationError() } catch { if problem == nil { problem = error } }
    }

    private func ids(_ kind: String) -> Set<UUID> { Set(list.keys.filter { $0.hasPrefix(kind + "/") }.compactMap { UUID(uuidString: String($0.dropFirst(kind.count + 1))) }) }
    private func date(_ kind: String, _ id: UUID) -> Date { list[kind + "/" + id.uuidString]?.date ?? .distantPast }

    /// Takes the list as iCloud has it now.
    private func look() {
        guard let query else { return }
        query.disableUpdates()
        defer { query.enableUpdates() }
        list = [:]
        for case let item as NSMetadataItem in query.results {
            guard let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL, url.deletingLastPathComponent().lastPathComponent == "Open Write" else { continue }
            let error = item.value(forAttribute: NSMetadataUbiquitousItemUploadingErrorKey) as? NSError
            list[url.lastPathComponent.replacingOccurrences(of: "~", with: "/")] = Spot(
                url: url,
                date: item.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date ?? .distantPast,
                here: item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String == NSMetadataUbiquitousItemDownloadingStatusCurrent,
                up: item.value(forAttribute: NSMetadataUbiquitousItemIsUploadedKey) as? Bool ?? false,
                clash: item.value(forAttribute: NSMetadataUbiquitousItemHasUnresolvedConflictsKey) as? Bool ?? false,
                full: error?.domain == NSCocoaErrorDomain && error?.code == NSUbiquitousFileNotUploadedDueToQuotaError)
        }
        for (key, spot) in done {
            if (list[key] == nil) == (spot == nil) { done[key] = nil } else { list[key] = spot }
        }
    }

    private func agree(_ key: String, _ mark: Mark) {
        state.marks[key] = mark
        guard let date = mark.changed, state.past?[key]?.last != date else { return }
        var past = state.past ?? [:]
        past[key] = Array(((past[key] ?? []) + [date]).suffix(200))
        state.past = past
    }

    private func knew(_ key: String, _ date: Date) -> Bool { state.marks[key]?.changed == date || state.past?[key]?.contains(date) == true }

    /// This device, as it signs what is written on it. After it was installed again it is another one.
    private static let me = String(Data((UIDevice.current.identifierForVendor ?? UUID()).uuidString.utf8).sum.prefix(8))

    /// Who has written in the version that is here, and when. How a notebook was at first, on every device or before
    /// they signed, is nobody's.
    private func writers(of book: Notebook) -> [String: Date] {
        let key = "Notebooks/" + book.id.uuidString
        var all = state.writers?[key] ?? (state.marks[key]?.changed ?? (book.id == Guide.id ? Guide.born : nil)).map { ["": $0] } ?? [:]
        if !all.values.contains(book.changed) { all[Self.me] = book.changed }
        return all
    }

    private func sign(_ key: String, _ writers: [String: Date]?) {
        var all = state.writers ?? [:]
        all[key] = writers
        state.writers = all
    }

    /// The version that is here, with who has written in it. Nil if that isn't known: builds before 209 didn't sign.
    private func signed(_ book: Notebook) -> Notebook? {
        let key = "Notebooks/" + book.id.uuidString
        guard state.writers?[key] != nil || state.marks[key] == nil && book.id == Guide.id else { return nil }
        var book = book
        book.writers = writers(of: book)
        return book
    }

    /// Everything that was written in the old version is in the new one too, or in a notebook of its own.
    private func holds(_ key: String, _ new: Notebook, _ old: Notebook) -> Bool {
        if new.changed == old.changed { return true }
        let after = new.changed > old.changed && knew(key, old.changed)
        guard let news = new.writers, let olds = old.writers else { return after }
        return olds.allSatisfy { news[$0.key] ?? .distantPast >= $0.value } || after && Set(olds.keys) == [""]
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
            state.keep()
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
                (here, same) = (true, agreed == nil ? folder.drive != nil : agreed == Self.print(folder))
                // What is still in it moves to the top.
                if same { store.forget(folder: folder.id) }
            } else if key.hasPrefix("Files/"), let document = store.document(id) {
                (here, same) = (true, agreed == nil ? UUID(uuidString: String(id.dropFirst(4))) == nil : agreed == Self.print(document))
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
    private func setup() async throws {
        let key = Setup.place, mark = state.marks[key]
        var there = ""
        if mark == nil {
            if let spot = list[key] {
                guard spot.here else { return try await bring(spot) }
                let all = Setup.unpack(try await read(spot.url))
                there = Setup.print(all)
                Setup.take(all)
            } else if Setup.here.isEmpty { return } else if !known, since.timeIntervalSinceNow > -60 {
                // On a new device the list may only not be complete yet, and what is there would be lost.
                return later(65)
            }
        }
        let mine = Setup.here, print = Setup.print(mine)
        guard mark?.mine != print || list[key] == nil, !unsure(key) else { return }
        if print != there || list[key] == nil { try await write(try Setup.pack(mine), key) }
        state.marks[key] = Mark(mine: print, bytes: "")
        state.keep()
    }

    private func folder(_ id: UUID) async throws {
        let key = "Folders/" + id.uuidString, mine = store.folder(id), print = mine.map { Self.print($0) }
        guard ask(key, mine != nil) else { return }
        switch try await theirs(key) {
        case .waiting: return
        case .new(let data, let bytes):
            guard var new = try? JSONDecoder().decode(Folder.self, from: data), store.folder(id) == mine else { return }
            (new.drive, new.brief, new.briefVersion) = (mine?.drive, mine?.brief, mine?.briefVersion)
            store.adopt(new)
            state.marks[key] = Mark(mine: Self.print(new), bytes: bytes, theirs: list[key]?.date)
        default:
            guard let mine, let print, state.marks[key]?.mine != print || list[key] == nil, !unsure(key) else { return }
            let data = try Self.plain(mine)
            try await write(data, key)
            state.marks[key] = Mark(mine: print, bytes: data.sum)
        }
    }

    private func file(_ id: String) async throws {
        let key = "Files/" + id, body = "Data/" + id, mine = store.document(id), print = mine.map { Self.print($0) }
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
            state.marks[key] = Mark(mine: Self.print(new), bytes: bytes, theirs: list[key]?.date)
        default:
            guard let mine, let print, state.marks[key]?.mine != print || list[key] == nil, !unsure(key) else { return }
            if list[body] == nil {
                let folder = Disk.outbox.appending(path: id)
                guard let file = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first else { return }
                try await write(try await Self.off { try Data(contentsOf: file, options: .mappedIfSafe) }, body)
            }
            let data = try Self.plain(mine)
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
        if let spot = list[key], spot.clash, spot.here { try await untangle(spot.url, id) }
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
                // Something was written here that isn't in the other: then there are two notebooks.
                var apart = false
                // By who has written in them, all devices decide the same. That comes first: a device that has taken over another
                // version since also knows the older one, and two of them would go on replacing each other's forever.
                if let all = signed(mine), new.writers != nil, mine.changed != new.changed {
                    // One that has become a notebook of its own already counts as older too. If both have, the newer wins.
                    let own = doubled(new) && (mine.changed > new.changed || !doubled(mine))
                    if holds(key, all, new) || !holds(key, new, all) && own {
                        try await Self.off { try Export.takeChat(data) }
                        return try await up(mine, print)
                    }
                    apart = !holds(key, new, all)
                } else if mine.changed > new.changed, knew(key, new.changed) {
                    // Another device has sent an older version once more.
                    try await Self.off { try Export.takeChat(data) }
                    return try await up(mine, print)
                } else if mark?.mine != print || print == nil {
                    // Changed on both sides. Only a name or a place is no reason for two notebooks, what was written is.
                    // Every device makes the same welcome notebook by itself, so there both sides know how it was at first.
                    let base = mark?.changed ?? (id == Guide.id ? Guide.born : nil)
                    if mark == nil, base == nil, mine.stamp > new.stamp || mine.changed > new.changed { return try await up(mine, print) }
                    if let base, new.changed == base, mine.changed != base { return try await up(mine, print) }
                    // One that is just as it came here holds nothing that could get lost.
                    let safe = Guide.fresh(mine) || mine.saved == mine.stamp
                    if safe, mine.changed > new.changed { return try await up(mine, print) }
                    apart = !safe && mine.changed != new.changed && base != mine.changed
                }
                if apart {
                    let old = try await Self.off { try Export.pack(mine) }
                    try await double(old)
                }
            }
            let files = try await Self.off { try Export.lay(data).files }
            // It may have been opened while they were laid ready. Then its pages are on the screen as they were, and would
            // be written over the new ones.
            guard store[id] == mine, !store.inUse.contains(id) else {
                try? FileManager.default.removeItem(at: files)
                return false
            }
            try Export.put(files, id)
            // What was on Drive is a matter of this device.
            var book = new
            book.writers = nil
            (book.drive, book.original, book.saved, book.taken) = (mine?.drive, mine?.original, mine == nil ? new.stamp : mine?.saved, mine?.taken)
            book.seen = [mine?.seen, new.seen].compactMap { $0 }.max()
            book.open = min(mine?.open ?? new.open, max(new.pages.count - 1, 0))
            store.adopt(book)
            sign(key, new.writers)
            agree(key, Mark(mine: try await Self.off { [book] in Self.print(book) }, bytes: bytes, theirs: list[key]?.date, changed: book.changed))
            state.keep()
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
        var bare = Self.bare(book)
        (bare.open, bare.seen, bare.writers) = (book.open, book.seen, writers(of: book))
        let (data, bytes) = try await Self.off { [bare] in
            let data = try Export.pack(bare)
            return (data, data.sum)
        }
        let key = "Notebooks/" + book.id.uuidString
        try await write(data, key)
        saved[book.id] = .now
        sign(key, bare.writers)
        agree(key, Mark(mine: print, bytes: bytes, changed: book.changed))
        state.keep()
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

    /// iCloud got two versions at once and chose one. The others become notebooks of their own, but only if something
    /// was written in both. Where one is just older, the newer one stays.
    private func untangle(_ url: URL, _ id: UUID) async throws {
        let key = "Notebooks/" + id.uuidString
        for version in try await Self.off({ NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? [] }) {
            let data = try await read(version.url)
            let now = try await read(url)
            let (other, chosen) = try await Self.off { (try Export.notebook(in: data), try Export.notebook(in: now)) }
            if holds(key, chosen, other) {
                if store[id] != nil, !store.inUse.contains(id) { try await Self.off { try Export.takeChat(data) } }
            } else if holds(key, other, chosen) {
                try await write(data, key)
            } else if chosen.writers != nil, let mine = store[id].flatMap(signed), holds(key, mine, other) {
                // It is still here, maybe with more in it: what becomes of it is seen when the chosen one comes in.
            } else {
                guard try await papers(of: other) else { return }
                try await double(data)
            }
            try await Self.off { version.isResolved = true }
        }
        try await Self.off { try NSFileVersion.removeOtherVersionsOfItem(at: url) }
    }

    /// Makes a second notebook out of a version, once.
    private func double(_ data: Data) async throws {
        let version = try await Self.off { try Export.notebook(in: data) }, new = Self.twin(version)
        guard !doubled(version) else { return }
        store.adopt(try await Self.off { try Export.double(data, as: new) })
        sign("Notebooks/" + new.uuidString, ["": version.changed])
        state.keep()
        fetched()
    }

    private func doubled(_ version: Notebook) -> Bool {
        let id = Self.twin(version)
        return store[id] != nil || buried(id) || store.bin.contains { $0.id == id }
    }

    /// The id of the second notebook goes by when the version was changed last, so that two devices make the same one,
    /// and one device makes it only once: the same version is never packed into the same bytes twice.
    private static func twin(_ version: Notebook) -> UUID {
        let bytes = Array(Insecure.MD5.hash(data: Data("\(version.id.uuidString) \(version.changed.timeIntervalSinceReferenceDate)".utf8)))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    /// The PDFs lie here twice: once beside the notebook, and once for iCloud. The second goes once it has arrived there.
    private func thin() async {
        let twice = list.compactMap { key, spot -> URL? in
            guard key.hasPrefix("Papers/"), spot.here, spot.up else { return nil }
            let parts = key.split(separator: "/").map(String.init)
            guard parts.count == 3, let id = UUID(uuidString: parts[1]), store[id] != nil, FileManager.default.fileExists(atPath: Papers.file(id, parts[2]).path) else { return nil }
            return spot.url
        }
        guard !twice.isEmpty else { return }
        try? await Self.off { for url in twice { try? FileManager.default.evictUbiquitousItem(at: url) } }
    }

    // MARK: What it is like

    /// Without what matters on this device only.
    nonisolated private static func bare(_ book: Notebook) -> Notebook {
        var bare = book
        (bare.open, bare.seen, bare.drive, bare.original, bare.saved, bare.taken, bare.writers) = (0, nil, nil, nil, nil, nil, nil)
        return bare
    }

    nonisolated private static func plain(_ thing: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(thing)
    }

    nonisolated private static func plain(_ folder: Folder) throws -> Data {
        var bare = folder
        (bare.drive, bare.brief, bare.briefVersion) = (nil, nil, nil)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(bare)
    }

    nonisolated private static func print(_ folder: Folder) -> String { (try? plain(folder))?.sum ?? "" }
    nonisolated private static func print(_ document: Document) -> String { (try? plain(document))?.sum ?? "" }

    /// The questions and the typed text have no date in the notebook: those of their files count.
    nonisolated private static func print(_ book: Notebook) -> String {
        var bare = bare(book)
        // A set has another order every time.
        let sets = (bare.grays ?? []).sorted().joined(separator: ",") + (bare.wides.map { "|" + $0.sorted().joined(separator: ",") } ?? "") + (bare.darks.map { "/" + $0.sorted().joined(separator: ",") } ?? "")
        (bare.grays, bare.wides, bare.darks) = (nil, nil, nil)
        let files = ["chat.json", "copy.json"].map { name -> String in
            let about = try? FileManager.default.attributesOfItem(atPath: Disk.folder(book.id).appending(path: name).path)
            return "\(about?[.size] as? Int ?? 0) \((about?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
        }
        return (((try? plain(bare)) ?? Data()) + Data((sets + files.joined()).utf8)).sum
    }

    /// Of all notebooks, beside what moves on the screen.
    private func prints() async -> [UUID: String] {
        let books = store.notebooks
        return await Task.detached(priority: .utility) { Dictionary(books.map { ($0.id, Self.print($0)) }) { one, _ in one } }.value
    }

    // MARK: Files

    nonisolated private static let queue = DispatchQueue(label: "icloud", qos: .utility)

    /// Files in iCloud may be locked for a moment, so whoever waits for them does it on a thread of its own.
    nonisolated private static func off<Result>(_ work: @escaping () throws -> Result) async throws -> Result {
        try await withCheckedThrowingContinuation { next in queue.async { next.resume(with: Swift.Result { try autoreleasepool(invoking: work) }) } }
    }

    /// iCloud is a process of its own, and whoever asks it waits for its answer. Where much is on its way, after the app was
    /// installed again, that is long, and there is a lot to ask for. So it never happens on the main thread.
    private func bring(_ spot: Spot) async throws {
        let url = spot.url
        try await Self.off { try FileManager.default.startDownloadingUbiquitousItem(at: url) }
        try Task.checkCancellation()
    }

    private func read(_ url: URL) async throws -> Data {
        try await Self.off {
            var trouble: NSError?, found: Result<Data, Error>?
            NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &trouble) { url in found = Result { try Data(contentsOf: url) } }
            if let trouble { throw trouble }
            guard let found else { throw CocoaError(.fileReadUnknown) }
            return try found.get()
        }
    }

    private func write(_ data: Data, _ key: String) async throws {
        try Task.checkCancellation()
        guard let place else { throw CancellationError() }
        let url = place.appending(path: key.replacingOccurrences(of: "/", with: "~"))
        try await Self.off {
            var trouble: NSError?, failed: Error?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &trouble) { url in
                do { try data.write(to: url, options: .atomic) } catch { failed = error }
            }
            if let error = trouble ?? failed { throw error }
        }
        let spot = Spot(url: url, date: .now)
        list[key] = spot
        done[key] = .some(spot)
    }

    private func remove(_ key: String) async throws {
        guard let spot = list[key] else { return }
        try Task.checkCancellation()
        try await Self.off {
            var trouble: NSError?, failed: Error?
            NSFileCoordinator().coordinate(writingItemAt: spot.url, options: .forDeleting, error: &trouble) { url in
                do { try FileManager.default.removeItem(at: url) } catch CocoaError.fileNoSuchFile {} catch { failed = error }
            }
            if let error = trouble ?? failed { throw error }
        }
        list[key] = nil
        done[key] = .some(nil)
    }
}

private extension Data {
    var sum: String { Insecure.MD5.hash(data: self).map { String(format: "%02x", $0) }.joined() }
}

/// iCloud in the settings.
struct ICloudSection: View {
    @Environment(ICloud.self) private var icloud

    var body: some View {
        Section {
            Toggle("Save to iCloud", isOn: Binding(get: { icloud.on }, set: { icloud.turn($0) }))
            if icloud.on {
                if icloud.reachable == false {
                    Text("Sign in to iCloud in the Settings app of this device and switch on iCloud Drive. Until then your notebooks are only here.").foregroundStyle(.secondary)
                } else {
                    LabeledContent("Your notebooks") {
                        if icloud.coming > 0 { Text("\(icloud.coming) on the way here") }
                        else if icloud.busy || !icloud.compared { ProgressView() }
                        else if icloud.trouble != nil { Text("Not all saved") }
                        else if icloud.going > 0 { Text("Uploading") }
                        else { Text("Saved") }
                    }
                    if let trouble = icloud.trouble { Text(trouble).foregroundStyle(.red) }
                }
            }
        } header: { Text("iCloud") } footer: {
            Text("Your folders, notebooks and files come back if you delete the app and install it again, and are on your other devices. They are in your own iCloud, not on a server of ours. Your colours and the way you arranged the buttons come back too, but not what is in the trash.")
        }
    }
}
