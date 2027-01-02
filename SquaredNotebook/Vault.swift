import CryptoKit
import Foundation
import Observation
import PDFKit
import PencilKit
import UIKit

/// Keeps whole notebooks in our own cloud, for people with an account: they come back after the app was deleted, are on
/// all devices, and Claude reads them there while the app is closed. The other end is the folder `cloud`.
///
/// Everything is locked here before it is sent. A thing (a notebook, a folder, a file, the setup) has a `Value` that says
/// what it is made of; what is large lies in pieces that never change, and only what is new is sent. Each thing has a
/// number that grows with every change, by any device. Whoever sends something says on which number it is built: if
/// another device was first, nothing is written over, and both versions meet here. Which one stays, Versions.swift says.
@MainActor @Observable
final class Vault {
    static let shared = Vault()

    var on: Bool { Account.shared.pass != nil }
    var reachable: Bool? { on }
    private(set) var busy = false
    private(set) var trouble: String?
    /// So many things are still on the way here, and there.
    private(set) var coming = 0
    private(set) var going = 0
    /// Much at once waits for a connection that costs nothing.
    private(set) var waits = false
    private(set) var full = false
    /// The cloud knows of no subscription for this account: what is there still comes, but nothing new goes there.
    private(set) var unpaid = false
    /// The subscription of this device is used with another account, that one comes into this way.
    private(set) var elsewhere: Account.Way?
    /// Everything has been compared at least once since the app was opened.
    private(set) var compared = false
    /// Everything was there when it was compared last.
    var whole: Bool { on && compared && trouble == nil && coming == 0 && !left && !waits && !full && !unpaid }

    /// Called when something has come.
    @ObservationIgnored var fetched: () -> Void = {}
    /// Called when everything is there.
    @ObservationIgnored var arrived: () -> Void = {}
    /// Claude is connected, to this device or another one: then it needs pictures of the pages.
    @ObservationIgnored var linked = false
    @ObservationIgnored private var store: Store!
    @ObservationIgnored private var cloud: Cloud!
    @ObservationIgnored private var reading: Reading!
    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private var soon: Task<Void, Never>?
    @ObservationIgnored private var due = Date.distantFuture
    @ObservationIgnored private var again = false
    /// Something was left for later, because it is open.
    @ObservationIgnored private var left = false
    @ObservationIgnored private var problem: (any Error)?
    /// Apple's word that somebody has paid, as the cloud has heard it already.
    @ObservationIgnored private var brought: String?
    /// Until it is tried once more, when it didn't work.
    @ObservationIgnored private var pause = 30.0
    @ObservationIgnored private var state = State.load()
    /// When a notebook that is open was sent last.
    @ObservationIgnored private var saved: [UUID: Date] = [:]
    private var versions: Versions { .shared }

    /// Something as both sides last agreed.
    private struct Mark: Codable {
        /// What it was like here.
        var mine: String
        /// Its number there.
        var rev: Int
        /// When the notebook was changed last.
        var changed: Date?
        /// Whether Claude can look at all of it.
        var seen = false
    }

    private struct State: Codable {
        var account: String?
        /// So far the changes of the cloud were heard.
        var rev = 0
        /// The number of everything that is there, or was.
        var there: [String: Int] = [:]
        /// Deleted there.
        var graves: Set<String> = []
        var marks: [String: Mark] = [:]
        /// Deleted here, and the cloud doesn't know yet.
        var gone: Set<String> = []
        /// How the pictures of pages were made that are there.
        var drawn: Int? = Vault.drawn

        static func load() -> State { (try? Data(contentsOf: Vault.place.appending(path: "state"))).flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State() }
        func keep() {
            guard let data = try? JSONEncoder().encode(self) else { return }
            Disk.queue.async { try? Disk.write(data, to: Vault.place.appending(path: "state")) }
        }
    }

    /// A new number makes the pictures of all written pages once more. Until build 242 those that were made just after the
    /// app was left may be without the ink, see `Nib`.
    nonisolated private static let drawn = 2

    /// What there is of everything, as the cloud has it: so only what is different has to be sent and fetched.
    nonisolated private static let place = URL.applicationSupportDirectory.appending(path: "Vault")

    func begin(_ store: Store, _ cloud: Cloud, _ reading: Reading) {
        (self.store, self.cloud, self.reading, state) = (store, cloud, reading, State.load())
        if state.drawn != Self.drawn {
            for key in state.marks.keys where key.hasPrefix("Notebooks/") { state.marks[key]?.seen = false }
            state.drawn = Self.drawn
        }
        versions.ask { [weak self] in self?.on == true && self?.state.graves.contains("Notebooks/" + $0.uuidString) == true }
        let changed = store.changed, removed = store.removed
        store.changed = { [weak self] in
            changed()
            // While something is being written, once in two minutes is enough.
            self?.later(Desk.opened.isEmpty ? 8 : 120)
        }
        store.removed = { [weak self] keys in
            removed(keys)
            guard let self, on else { return }
            // What was never there needs no word about it. But it may be on its way at this very moment.
            state.gone.formUnion(keys.filter { self.state.marks[$0] != nil || self.run != nil })
            state.keep()
        }
    }

    // MARK: When

    /// The earliest of all that ask for it counts.
    func later(_ seconds: Double = 4) {
        let time = Date.now + seconds
        guard on, store != nil, soon == nil || time < due else { return }
        soon?.cancel()
        due = time
        soon = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            soon = nil
            sync()
        }
    }

    /// It is on for whoever is signed in.
    func turn(_ on: Bool) { if on { sync() } else { stop() } }

    func stop() {
        soon?.cancel()
        run?.cancel()
        (soon, run, again, left) = (nil, nil, false, false)
        (busy, trouble, coming, going, waits, full, compared, linked) = (false, nil, 0, 0, false, false, false, false)
        (unpaid, elsewhere, brought) = (false, nil, nil)
    }

    @discardableResult func sync() -> Task<Void, Never>? {
        guard on, store != nil else { return nil }
        if let run {
            again = true
            return run
        }
        busy = true
        let task = Task {
            var fine = true, rounds = 0
            repeat {
                again = false
                rounds += 1
                // Something doesn't fit together: everything is heard anew.
                if rounds == 4 { state.rev = 0 }
                (problem, left) = (nil, false)
                do {
                    try await exchange()
                    try Task.checkCancellation()
                    trouble = problem?.localizedDescription
                    compared = true
                } catch is CancellationError {} catch let refused as Remote.Refused where refused.status == 401 {
                    // The account was deleted on another device.
                    return Account.shared.signOut(String(localized: "You were signed out. Sign in again."))
                } catch { (trouble, problem) = (error.localizedDescription, error) }
                fine = problem == nil
                // What another device did in the meantime comes at once. Anything else is tried again later.
            } while again && fine && rounds < 6 && !Task.isCancelled
            // Another round may be going on already, after signing out and in again.
            guard !Task.isCancelled else { return }
            (busy, run) = (false, nil)
            if whole { arrived() }
            pause = fine ? 30 : min(pause * 2, 1800)
            // Now and then it is seen whether another device has written something.
            if UIApplication.shared.applicationState == .active { later(fine && !again ? 300 : pause) }
        }
        run = task
        return task
    }

    /// Until a whole round has ended that begins now, or after the one that is going on. But no longer than this.
    func round(within seconds: Double) async {
        sync()
        let end = Date.now + seconds
        while run != nil, .now < end { try? await Task.sleep(for: .seconds(0.1)) }
    }

    /// The app is going to the background: iOS leaves it half a minute.
    func finish() {
        guard on else { return }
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
        let account = Account.shared.pass?.account
        if state.account != account {
            // Another account: what was agreed with the last one means nothing there.
            try? await Self.off { try FileManager.default.removeItem(at: Self.place) }
            (state, saved) = (State(account: account), [:])
            state.keep()
        }
        await reading.loaded()
        // What Claude asked for until now is done, and goes along.
        let time = await Remote.shared.quiet()
        try await bring()
        try await hear()
        (waits, full) = (false, false)
        try await tellGone()
        let marks = await versions.prints()
        hearGone(marks)
        for place in Setup.places { try await each { try await self.setup(place) } }
        for id in Set(store.folders.map(\.id)).union(ids("Folders")) { try await each { try await self.folder(id) } }
        // The last used first: after a new start, that is what is looked for.
        let here = store.recent.map(\.id), missing = ids("Notebooks").subtracting(here), there = await missing.count > 1 ? byDate(missing) : Array(missing)
        let files = Set(store.documents.filter(\.waiting).map(\.id)).union(names("Files"))
        coming = there.count + files.filter { store.document($0) == nil }.count
        let sends = Set(here.filter { state.marks["Notebooks/" + $0.uuidString]?.mine != marks[$0] }.map(\.uuidString) + files.filter { store.document($0) != nil && state.marks["Files/" + $0] == nil })
        going = sends.count
        defer { going = 0 }
        var came = false
        for id in there + here {
            let new = store[id] == nil
            try await each { if try await self.notebook(id) { came = true } }
            if new, store[id] != nil { coming -= 1 }
            if sends.contains(id.uuidString) { going -= 1 }
        }
        for id in files {
            let new = store.document(id) == nil
            try await each { try await self.file(id) }
            if new, store.document(id) != nil { coming -= 1 }
            if sends.contains(id) { going -= 1 }
        }
        // What is missing only for Claude comes last, and what is written meanwhile goes before it.
        let books = here.map { "Notebooks/" + $0.uuidString }
        for key in books + files.map({ "Files/" + $0 }) where linked && state.marks[key]?.seen == false {
            guard !again, !waits, !full, !unpaid else {
                left = true
                break
            }
            let name = String(key.drop { $0 != "/" }.dropFirst())
            try await each {
                guard key.hasPrefix("Notebooks/"), let id = UUID(uuidString: name) else { return try await self.file(name, looks: true) }
                if try await self.notebook(id, looks: true) { came = true }
            }
            // Only Claude's pictures wait for Wi-Fi then. The notebooks and files themselves are saved.
            if waits {
                waits = false
                break
            }
        }
        keep()
        if came { fetched() }
        // From now on Claude goes by what is there, and no longer by what it has asked for.
        if let time, linked, problem == nil, !left, !again { try? await Remote.shared.ask("/app/cloud/even?since=\(Int(time))", "POST") }
    }

    /// One thing that fails doesn't hold up the others.
    private func each(_ work: () async throws -> Void) async throws {
        try Task.checkCancellation()
        do { try await work() } catch let error as Remote.Refused {
            switch error.status {
            case 401: throw error
            // Another device was first: it is heard, and looked at once more.
            case 409: again = true
            case 422:
                // A piece that was there is gone. It is made anew.
                lost((try? JSONSerialization.jsonObject(with: error.said) as? [String: Any])?["missing"] as? [String] ?? [])
                again = true
            case 402: unpaid = true
            case 507: full = true
            default: if problem == nil { problem = error }
            }
        } catch let error as URLError {
            if error.networkUnavailableReason != nil { return waits = true }
            if error.code == .cancelled { throw CancellationError() }
            // Without a connection the others don't get through either.
            throw error
        } catch is CancellationError { throw CancellationError() } catch { if problem == nil { problem = error } }
    }

    private func names(_ kind: String) -> Set<String> { Set(state.there.keys.filter { $0.hasPrefix(kind + "/") && !state.graves.contains($0) }.map { String($0.dropFirst(kind.count + 1)) }) }
    private func ids(_ kind: String) -> Set<UUID> { Set(names(kind).compactMap(UUID.init)) }

    private func byDate(_ ids: Set<UUID>) async -> [UUID] {
        let dates = (try? await Self.off { Dictionary(uniqueKeysWithValues: ids.map { id -> (UUID, Date) in
            let book = Self.known("Notebooks/" + id.uuidString)?.book
            return (id, book?.seen ?? book?.changed ?? .distantPast)
        }) }) ?? [:]
        return ids.sorted { dates[$0] ?? .distantPast > dates[$1] ?? .distantPast }
    }

    private func keep() {
        versions.keep()
        state.keep()
    }

    // MARK: What is there

    /// Where something lies: the piece, the first byte, and how many.
    struct Spot: Codable, Hashable {
        var blob: String
        var from: Int
        var length: Int

        init(_ blob: String, _ from: Int, _ length: Int) { (self.blob, self.from, self.length) = (blob, from, length) }
        init(from decoder: any Decoder) throws {
            var all = try decoder.unkeyedContainer()
            (blob, from, length) = (try all.decode(String.self), try all.decode(Int.self), try all.decode(Int.self))
        }
        func encode(to encoder: any Encoder) throws {
            var all = encoder.unkeyedContainer()
            try all.encode(blob)
            try all.encode(from)
            try all.encode(length)
        }
    }

    /// All about one thing. A file with a name lies in the pieces that `files` says; if it is very large, in several
    /// parts one after another, each locked by itself. For a notebook these are `<page>.ink` as PencilKit has it,
    /// `<page>.strokes` that anybody can read (Strokes.swift), `<page>.jpg` for Claude, the questions, the texts of the
    /// pages, the typed copy, and the PDFs and pictures behind its pages.
    struct Value: Codable {
        var v = 1
        var book: Notebook?
        var folder: Folder?
        var document: Document?
        var setup: Data?
        var files: [String: [Spot]] = [:]
        /// A sign for each page and file that changes when it does. For a page there are two: its ink, and all of it.
        var looks: [String: String] = [:]
        /// Which part of a page its picture shows.
        var sights: [String: Sight] = [:]

        var blobs: [String] { Set(files.values.joined().map(\.blob)).sorted() }
    }

    nonisolated private static func file(_ key: String, _ kind: String = "json") -> URL { place.appending(path: key.replacingOccurrences(of: "/", with: "~") + "." + kind) }
    nonisolated private static func known(_ key: String, _ kind: String = "json") -> Value? { (try? Data(contentsOf: file(key, kind))).flatMap { try? JSONDecoder().decode(Value.self, from: $0) } }

    private func value(_ key: String) async throws -> Value {
        let value = try await Self.off { try JSONDecoder().decode(Value.self, from: Data(contentsOf: Self.file(key))) }
        guard value.v == 1 else { throw Trouble(text: "Something was saved by a newer version of the app. Update the app.") }
        return value
    }

    private struct News: Decodable {
        struct Thing: Decodable {
            var kind: String
            var id: String
            var rev: Int
            var gone: Bool
            var value: Data?
        }
        var rev: Int
        var more: Bool
        var linked: Bool
        var paid: Bool?
        var things: [Thing]
    }

    private static let kinds = ["notebook": "Notebooks", "folder": "Folders", "file": "Files", "setup": "Setup"]
    private static func way(_ key: String) -> String {
        let parts = key.split(separator: "/", maxSplits: 1).map(String.init)
        return "/app/cloud/thing/\(kinds.first { $0.value == parts[0] }?.key ?? "")/\(parts[1])"
    }

    /// After each start of the app, and whenever Apple has something new to say.
    func bring() async throws {
        // Without an account there is nobody it could count for: then it goes along after the sign-in.
        guard Account.shared.pass != nil, let proof = await Subscription.shared.word(), proof != brought else { return }
        do {
            try await Remote.shared.ask("/app/cloud/paid", "POST", ["proof": proof])
            elsewhere = nil
        } catch let error as Remote.Refused where error.status == 409 {
            // The same person signed in another way before.
            elsewhere = ((try? JSONSerialization.jsonObject(with: error.said) as? [String: Any])?["ways"] as? [String])?.first.flatMap(Account.Way.init)
        } catch let error as Remote.Refused where [403, 404].contains(error.status) {}
        brought = proof
    }

    private func paid() throws { if unpaid { throw Remote.Refused(status: 402) } }

    private func hear() async throws {
        let lock = try lock()
        while true {
            let since = state.rev, data = try await Remote.shared.fetch("/app/cloud?since=\(since)")
            let news = try await Self.off { try JSONDecoder().decode(News.self, from: data) }
            // What this device has sent itself comes back too.
            let new = news.things.compactMap { one in Self.kinds[one.kind].map { (key: $0 + "/" + one.id, thing: one) } }.filter { state.there[$0.key] != $0.thing.rev }
            try await Self.off {
                for (key, one) in new {
                    if let value = one.value { try Disk.write(lock.open(value), to: Self.file(key)) } else { try? FileManager.default.removeItem(at: Self.file(key)) }
                }
            }
            try Task.checkCancellation()
            for (key, one) in new {
                state.there[key] = one.rev
                if one.gone { state.graves.insert(key) } else { state.graves.remove(key) }
            }
            (state.rev, linked, unpaid) = (news.rev, news.linked, news.paid == false)
            state.keep()
            if !news.more || news.rev <= since { return }
        }
    }

    /// Sends one thing, and returns its new number. What is large has to be there already.
    private func put(_ key: String, _ value: Value, head: [String: Any], pages: [[String: Any]]? = nil) async throws -> Int {
        try paid()
        let lock = try lock(), kept = Self.file(key)
        let (body, plain) = try await Self.off {
            let plain = try JSONEncoder().encode(value)
            var body: [String: Any] = ["head": try lock.shut(JSONSerialization.data(withJSONObject: head)).base64EncodedString(), "value": try lock.shut(plain).base64EncodedString(), "blobs": value.blobs]
            if let pages { body["pages"] = try lock.shut(JSONSerialization.data(withJSONObject: pages)).base64EncodedString() }
            return (body, plain)
        }
        let answer = try await Remote.shared.ask(Self.way(key) + "?base=\(state.there[key] ?? 0)", "PUT", body)
        try Task.checkCancellation()
        guard let rev = answer["rev"] as? Int else { throw Remote.Refused(status: 0) }
        // From here on nothing may come between, or this device would take its own word for another's.
        state.there[key] = rev
        state.graves.remove(key)
        if rev == state.rev + 1 { state.rev = rev }
        try await Self.off { try Disk.write(plain, to: kept) }
        return rev
    }

    // MARK: Deleted

    private func tellGone() async throws {
        for key in state.gone {
            let id = String(key.split(separator: "/").last ?? "")
            // It was only replaced, or taken back at once.
            let back = key.hasPrefix("Folders/") ? store.folder(UUID(uuidString: id)) != nil : key.hasPrefix("Files/") ? store.document(id) != nil : UUID(uuidString: id).flatMap { store[$0] } != nil
            if !back, let mark = state.marks[key], !state.graves.contains(key) {
                do {
                    let answer = try await Remote.shared.ask(Self.way(key) + "?base=\(mark.rev)", "DELETE")
                    if let rev = answer["rev"] as? Int, rev > 0 {
                        state.there[key] = rev
                        state.graves.insert(key)
                        if rev == state.rev + 1 { state.rev = rev }
                        try? await Self.off { try FileManager.default.removeItem(at: Self.file(key)) }
                    }
                } catch let error as Remote.Refused where error.status == 409 {
                    // Another device has written in it since: it lives on, and comes back.
                }
            }
            state.marks[key] = nil
            state.gone.remove(key)
            state.keep()
        }
    }

    /// What was deleted on another device goes to the bin here too, unless it has changed here since.
    private func hearGone(_ marks: [UUID: String]) {
        for key in state.graves {
            let id = String(key.split(separator: "/").last ?? ""), agreed = state.marks[key]?.mine
            var here = false, same = false
            if key.hasPrefix("Notebooks/"), let id = UUID(uuidString: id), let book = store[id] {
                (here, same) = (true, agreed == nil ? Guide.fresh(book) : agreed == marks[id])
                if same, store.inUse.contains(id) { left = true; continue }
                if same { store.delete(.notebook(id)) }
            } else if key.hasPrefix("Folders/"), let folder = store.folder(UUID(uuidString: id)) {
                (here, same) = (true, agreed == Versions.print(folder))
                // What is still in it moves to the top.
                if same { store.forget(folder: folder.id) }
            } else if key.hasPrefix("Files/"), let document = store.document(id) {
                (here, same) = (true, agreed == Versions.print(document))
                if same { store.delete(.document(id)) }
            }
            if !here || same { state.marks[key] = nil }
            state.gone.remove(key)
        }
    }

    /// False for what was deleted here a moment ago. What is missing here for no reason comes anew.
    private func ask(_ key: String, _ here: Bool) -> Bool {
        guard !state.gone.contains(key) else { return false }
        if !here { state.marks[key] = nil }
        return true
    }

    /// Its number there, if it is there.
    private func there(_ key: String) -> Int? { state.graves.contains(key) ? nil : state.there[key] }

    /// Whether it has to be sent: it is different here, or isn't there. What was deleted there while it is open here waits.
    private func lacks(_ key: String, _ print: String) -> Bool { state.marks[key]?.mine != print || there(key) == nil && !state.graves.contains(key) }

    // MARK: Small things

    /// How the app is set up. It comes back once, to where that wasn't done yet. A device that has its own keeps it.
    private func setup(_ key: String) async throws {
        let mark = state.marks[key]
        var before: [String: Any] = [:]
        if mark == nil, there(key) != nil, let data = try await value(key).setup {
            before = Setup.unpack(data)
            Setup.take(before, key)
        }
        let mine = Setup.here(key), print = Setup.print(mine)
        guard mark?.mine != print || there(key) == nil, !mine.isEmpty || there(key) != nil else { return }
        var rev = there(key) ?? 0
        if mark != nil, rev != 0, let data = try? await value(key).setup { before = Setup.unpack(data) }
        let all = Setup.strange(before, key).merging(mine) { $1 }
        if Setup.print(all) != Setup.print(before) || rev == 0 { rev = try await put(key, Value(setup: try Setup.pack(all)), head: ["id": String(key.dropFirst(6))]) }
        state.marks[key] = Mark(mine: print, rev: rev)
        state.keep()
    }

    private func folder(_ id: UUID) async throws {
        let key = "Folders/" + id.uuidString, mine = store.folder(id)
        guard ask(key, mine != nil) else { return }
        if let rev = there(key), state.marks[key]?.rev != rev {
            guard var new = try await value(key).folder, new.id == id, store.folder(id) == mine else { return }
            (new.drive, new.brief, new.briefVersion) = (mine?.drive, mine?.brief, mine?.briefVersion)
            store.adopt(new)
            state.marks[key] = Mark(mine: Versions.print(new), rev: rev)
        } else if let mine, case let print = Versions.print(mine), lacks(key, print) {
            var head: [String: Any] = ["id": id.uuidString, "name": mine.name]
            head["parent"] = mine.parent?.uuidString
            if mine.pinned == true { head["pinned"] = true }
            state.marks[key] = Mark(mine: print, rev: try await put(key, Value(folder: Versions.bare(mine)), head: head))
        }
    }

    // MARK: Notebooks

    /// Returns whether it has come from there. Where nothing has changed but its pictures are missing, it waits until it is
    /// asked for its `looks`.
    private func notebook(_ id: UUID, looks: Bool = false) async throws -> Bool {
        let key = "Notebooks/" + id.uuidString, book = store[id], print = try await Self.off { book.map { Versions.print($0) } }
        guard ask(key, store[id] != nil) else { return false }
        // Taken out of the bin on another device, or written in there after it was deleted here.
        if store[id] == nil, there(key) != nil, store.bin.contains(where: { $0.id == id }) { store.putBack(id) }
        guard let rev = there(key), state.marks[key]?.rev != rev else {
            guard let mine = store[id], let print, lacks(key, print) || looks && linked && state.marks[key]?.seen == false else { return false }
            return try await up(mine, print)
        }
        guard !store.inUse.contains(id) else {
            left = true
            return false
        }
        let value = try await value(key), mark = state.marks[key], mine = store[id]
        guard let new = value.book, new.id == id else { throw Trouble(text: "This didn’t work. Try again.") }
        if let mine {
            switch versions.choose(mine, new, touched: mark?.mine != print || print == nil, agreed: mark != nil, base: mark?.changed) {
            case .mine(let asked):
                if asked, value.looks["chat.json"] != nil, let chat = try await fetch(["chat.json"], value)["chat.json"] { try await Self.off { try Export.takeChat(chat, id) } }
                return try await up(mine, print)
            case .theirs(let apart):
                if apart, try await versions.double(try await Self.off { try Export.pack(mine) }) { fetched() }
            }
        }
        return try await take(new, value, rev, mine)
    }

    private func take(_ new: Notebook, _ value: Value, _ rev: Int, _ mine: Notebook?) async throws -> Bool {
        let key = "Notebooks/" + new.id.uuidString
        for paper in new.papers where !FileManager.default.fileExists(atPath: Papers.file(new.id, paper).path) { try await fetch(paper, value, to: Papers.file(new.id, paper)) }
        // What looks the same here already doesn't have to come again.
        let names = new.pages.map(\.uuidString), (looks, extras) = try await Self.off { (mine.map { Self.looks($0) } ?? [:], mine.map { Self.extras($0.id) } ?? [:]) }
        func ink(_ look: String?) -> Substring? { look?.split(separator: " ").first }
        let same = names.filter { looks[$0] != nil && ink(looks[$0]) == ink(value.looks[$0]) }, others = Set(names).subtracting(same)
        let wanted = others.compactMap { name in [name + ".ink", name + ".strokes"].first { value.files[$0] != nil } } + Self.extra.filter { value.files[$0] != nil && value.looks[$0] != extras[$0]?.look }
        let got = try await fetch(wanted, value)
        let files = try await Self.off {
            var inks: [String: Data] = [:]
            for name in same where ink(looks[name]) != "0" { inks[name] = try Data(contentsOf: Disk.folder(new.id).appending(path: name + ".ink")) }
            for name in others {
                // Written by a device that knows nothing of PencilKit.
                if let data = got[name + ".ink"] { inks[name] = data } else if let data = got[name + ".strokes"] { inks[name] = try JSONDecoder().decode(Strokes.self, from: Self.inflated(data)).drawing.dataRepresentation() }
                // A page whose ink is missing there is not an empty one.
                else if let look = ink(value.looks[name]), look != "0" { throw Trouble(text: "“\(new.name)” isn't complete yet. It will come with the next sync.") }
            }
            func extra(_ name: String) -> Data? { value.files[name] == nil ? nil : got[name] ?? extras[name]?.data }
            return try Export.lay(Export.pack(new, inks: inks, chat: extra("chat.json"), texts: extra("pages.json"), copy: extra("copy.json"))).files
        }
        // It may have been opened or changed while they were laid ready. Then its pages are on the screen as they were, and
        // would be written over the new ones.
        guard store[new.id] == mine, !store.inUse.contains(new.id), !Task.isCancelled else {
            try? FileManager.default.removeItem(at: files)
            left = true
            return false
        }
        try Export.put(files, new.id)
        // What was on Drive is a matter of this device.
        var book = new
        book.writers = nil
        (book.drive, book.original, book.saved, book.taken) = (mine?.drive, mine?.original, mine == nil ? new.stamp : mine?.saved, mine?.taken)
        book.seen = [mine?.seen, new.seen].compactMap { $0 }.max()
        book.open = min(mine?.open ?? new.open, max(new.pages.count - 1, 0))
        store.adopt(book)
        versions.sign(book.id, new.writers)
        versions.agree(book.id, book.changed)
        state.marks[key] = Mark(mine: try await Self.off { [book] in Versions.print(book) }, rev: rev, changed: book.changed, seen: names.allSatisfy { value.files[$0 + ".jpg"] != nil })
        keep()
        return true
    }

    /// So many pages go into one piece, or fewer if they are large.
    private static let many = 8, room = 3_000_000
    /// More pages than this at once wait for a connection that costs nothing.
    private static let few = 20

    private func up(_ book: Notebook, _ print: String?) async throws -> Bool {
        let key = "Notebooks/" + book.id.uuidString, pictures = linked
        // Nothing was changed, and only what Claude needs is missing.
        let extra = print != nil && state.marks[key]?.mine == print && there(key) != nil
        // While it is being written in, only every two minutes.
        if store.inUse.contains(book.id), UIApplication.shared.applicationState == .active, let last = saved[book.id], last.timeIntervalSinceNow > -115 {
            if !extra { left = true }
            later(120)
            return false
        }
        // Without the PDFs behind its pages it isn't whole.
        guard let print, book.papers.allSatisfy({ FileManager.default.fileExists(atPath: Papers.file(book.id, $0).path) }) else { return false }
        var bare = Versions.bare(book)
        (bare.open, bare.seen, bare.writers) = (book.open, book.seen, versions.writers(of: book))
        // What is there, and what was sent before it was interrupted.
        let (old, draft, looks, extras) = try await Self.off { (Self.known(key), Self.known(key, "draft"), Self.looks(book), Self.extras(book.id)) }
        let there = there(key) == nil ? nil : old, known = [there, try await still(draft)].compactMap { $0 }
        var new = Value(book: bare), todo: [(page: UUID, ink: Bool, picture: Bool)] = []
        func ink(_ look: String?) -> Substring? { look?.split(separator: " ").first }
        for page in book.pages {
            let name = page.uuidString, look = looks[name] ?? "0 0"
            new.looks[name] = look
            for one in known where ink(one.looks[name]) == ink(look) {
                for kind in [".ink", ".strokes"] where new.files[name + kind] == nil { new.files[name + kind] = one.files[name + kind] }
                if one.looks[name] == look, new.files[name + ".jpg"] == nil { (new.files[name + ".jpg"], new.sights[name]) = (one.files[name + ".jpg"], one.sights[name]) }
            }
            let need = (ink: ink(look) != "0" && new.files[name + ".ink"] == nil, picture: pictures && new.files[name + ".jpg"] == nil)
            if need.ink || need.picture { todo.append((page, need.ink, need.picture)) }
        }
        // Many pictures don't hold up what was written: they get their own turn, and until then Claude sees the older ones.
        let rest = !extra && todo.count { !$0.ink } > Self.few
        if rest {
            for one in todo where !one.ink {
                let name = one.page.uuidString
                guard let was = known.first(where: { ink($0.looks[name]) == ink(new.looks[name]) && $0.files[name + ".jpg"] != nil }) else { continue }
                (new.looks[name], new.files[name + ".jpg"], new.sights[name]) = (was.looks[name], was.files[name + ".jpg"], was.sights[name])
            }
            todo.removeAll { !$0.ink }
        }
        var parts: [(name: String, data: Data)] = []
        for (name, extra) in extras {
            new.looks[name] = extra.look
            if let one = known.first(where: { $0.looks[name] == extra.look && $0.files[name] != nil }) { new.files[name] = one.files[name] } else { parts.append((name, extra.data)) }
        }
        for paper in book.papers {
            if let one = known.first(where: { $0.files[paper] != nil }) { new.files[paper] = one.files[paper] } else {
                new.files[paper] = try await send(Papers.file(book.id, paper))
                try await Self.off { [new] in try Disk.write(JSONEncoder().encode(new), to: Self.file(key, "draft")) }
            }
        }
        // The questions and texts first, then the ink, and what only others need last: so the first part of a piece is
        // enough to bring a notebook back.
        let large = extra || todo.count > Self.few
        if extra, let there, there.looks == new.looks, there.files == new.files {
            state.marks[key]?.seen = pictures
            return false
        }
        var back: [(name: String, data: Data)] = [], size = parts.reduce(0) { $0 + $1.data.count }, count = 0
        for (index, one) in todo.enumerated() {
            try Task.checkCancellation()
            let made = try await Self.made(book, one.page, ink: one.ink, picture: one.picture)
            if let ink = made.ink { parts.append((one.page.uuidString + ".ink", ink)) }
            if let strokes = made.strokes { back.append((one.page.uuidString + ".strokes", strokes)) }
            if let picture = made.picture {
                back.append((one.page.uuidString + ".jpg", picture))
                new.sights[one.page.uuidString] = made.sight
            }
            size += [made.ink, made.strokes, made.picture].compactMap { $0?.count }.reduce(0, +)
            count += 1
            guard index == todo.count - 1 || count == Self.many || size > Self.room else { continue }
            for (name, spots) in try await send(parts + back.filter { $0.name.hasSuffix(".strokes") } + back.filter { $0.name.hasSuffix(".jpg") }, large: large) { new.files[name] = spots }
            (parts, back, size, count) = ([], [], 0, 0)
            guard index < todo.count - 1 else { continue }
            try await Self.off { [new] in try Disk.write(JSONEncoder().encode(new), to: Self.file(key, "draft")) }
            if extra, again {
                left = true
                return false
            }
        }
        if !parts.isEmpty { for (name, spots) in try await send(parts, large: false) { new.files[name] = spots } }
        // Another cloud may have brought another version in the meantime. What is written here meanwhile goes along next time.
        guard let now = store[book.id], now == book || store.inUse.contains(book.id) || now.changed == book.changed && now.pages == book.pages else {
            again = again || store[book.id] != nil
            return false
        }
        let told = there?.looks["pages.json"] == new.looks["pages.json"] && there?.book.map { $0.read == book.read && $0.pages == book.pages && $0.prints == book.prints } ?? false
        // Those that go along, and not those in the memory: a notebook out of the bin has none there yet.
        let texts = extras["pages.json"].flatMap { try? JSONDecoder().decode([String: PageText].self, from: $0.data) } ?? [:], pages = told ? nil : await Studio.make { Self.leaves(book, texts) }
        let rev = try await put(key, new, head: head(book, texts), pages: pages)
        saved[book.id] = .now
        if store[book.id]?.changed == book.changed || store.inUse.contains(book.id) { versions.sign(book.id, bare.writers) }
        versions.agree(book.id, book.changed)
        state.marks[key] = Mark(mine: print, rev: rev, changed: book.changed, seen: pictures && !rest)
        keep()
        try? await Self.off { try FileManager.default.removeItem(at: Self.file(key, "draft")) }
        return false
    }

    /// For the list that Claude sees.
    private func head(_ book: Notebook, _ texts: [String: PageText]) -> [String: Any] {
        var one: [String: Any] = ["id": book.id.uuidString, "name": book.name, "pages": book.pages.count, "used": Int((book.seen ?? book.changed).timeIntervalSince1970 * 1000), "open": min(max(book.open, 0), book.pages.count - 1) + 1]
        one["folder"] = book.folder?.uuidString
        if book.isBoard { one["kind"] = "whiteboard" } else if book.isCanvas { one["kind"] = "canvas" } else { one["cover"] = CoverArt(book.cover)?.kept }
        if book.pinned == true { one["pinned"] = true }
        var said = ""
        for (index, page) in book.pages.enumerated() where said.count < 400 {
            guard let about = texts[page.uuidString]?.about.split(separator: "|").first?.trimmingCharacters(in: .whitespaces), !about.isEmpty else { continue }
            said += (said.isEmpty ? "" : "; ") + "\(index + 1) " + about
        }
        if !said.isEmpty { one["about"] = String(said.prefix(400)) }
        return one
    }

    // MARK: What a notebook is made of

    nonisolated private static let extra = ["chat.json", "pages.json", "copy.json"]
    nonisolated private static func extras(_ id: UUID) -> [String: (data: Data, look: String)] {
        extra.reduce(into: [:]) { all, name in if let data = Disk.queue.sync(execute: { try? Data(contentsOf: Disk.folder(id).appending(path: name)) }), !data.isEmpty { all[name] = (data, sum(data)) } }
    }

    nonisolated private static func sum(_ data: Data) -> String { SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined() }

    /// A sign for the ink of each page, 0 without any, and one for all that is on it.
    nonisolated private static func looks(_ book: Notebook) -> [String: String] {
        struct Look: Encodable {
            var print: Print?
            var pictures: [Picture]
            var things: [Thing]
            var sheet: Sheet
            var wide: Bool
            var drawn: Int?
        }
        return Dictionary(book.pages.map { page in
            let ink = Disk.queue.sync { try? Data(contentsOf: Disk.ink(book.id, page), options: .mappedIfSafe) }.map(sum) ?? "0"
            let rest = (try? Versions.plain(Look(print: book.print(page), pictures: book.pictures(page), things: book.things(page), sheet: book.sheet(page), wide: book.wide(page), drawn: ink == "0" ? nil : drawn))) ?? Data()
            return (page.uuidString, ink + " " + sum(Data(ink.utf8) + rest))
        }) { one, _ in one }
    }

    private struct Made {
        var ink: Data?
        var strokes: Data?
        var picture: Data?
        var sight: Sight?
    }

    nonisolated private static func made(_ book: Notebook, _ page: UUID, ink: Bool, picture: Bool) async throws -> Made {
        try await Studio.make { Result {
            var made = Made()
            if ink {
                let data = try Disk.queue.sync { try Data(contentsOf: Disk.ink(book.id, page)) }
                made.ink = data
                // Ink that this version can't read goes along as it is.
                if let drawing = try? PKDrawing(data: data) { made.strokes = try deflated(JSONEncoder().encode(Strokes(drawing))) }
            }
            if picture {
                let area = book.area(page), small = Remote.fit(Export.picture(book, page, scale: Sight.scale(area)))
                (made.picture, made.sight) = (small.data, Sight(page: page, area: area, size: small.size))
            }
            return made
        } }.get()
    }

    /// So much text goes along with one page: all of a book together has to fit into one message.
    nonisolated private static func most(_ pages: Int) -> Int { min(12_000, 1_500_000 / max(pages, 1)) }

    /// What every page says, for Claude.
    nonisolated private static func leaves(_ book: Notebook, _ texts: [String: PageText]) -> [[String: Any]] {
        var papers: [String: PDFDocument] = [:]
        let most = most(book.pages.count)
        return book.pages.map { page in
            let known = texts[page.uuidString]
            var one: [String: Any] = ["id": page.uuidString], text = known?.text ?? ""
            one["about"] = known?.about
            one["found"] = known?.found.map { String($0.prefix(most)) }
            // One that wasn't read yet.
            if known == nil, let print = book.print(page) {
                if papers[print.file] == nil { papers[print.file] = PDFDocument(url: Papers.file(book.id, print.file)) }
                text = papers[print.file]?.page(print.page)?.string ?? ""
            }
            one["text"] = String(text.prefix(most))
            return one
        }
    }

    // MARK: Other files

    private func file(_ id: String, looks: Bool = false) async throws {
        let key = "Files/" + id, mine = store.document(id)
        guard ask(key, mine != nil), mine == nil || mine?.waiting == true else { return }
        if let rev = there(key), state.marks[key]?.rev != rev {
            let value = try await value(key)
            guard let new = value.document, new.waiting, new.id == id else { return }
            if mine == nil {
                try await fetch("data", value, to: Disk.outbox.appending(path: id).appending(path: new.name.replacingOccurrences(of: "/", with: "-")))
                if value.files["typed.json"] != nil, let typed = try await fetch(["typed.json"], value)["typed.json"] { (try? JSONDecoder().decode(Typed.self, from: typed))?.keep(for: id) }
            }
            guard store.document(id) == mine else { return }
            store.adopt(new)
            state.marks[key] = Mark(mine: Versions.print(new), rev: rev, seen: value.looks["seen"] != nil)
        } else if let mine, case let print = Versions.print(mine), lacks(key, print) || looks && linked && state.marks[key]?.seen == false {
            guard let file = try? cloud.file(mine) else { return }
            let old = there(key) == nil ? nil : try? await value(key)
            var new = Value(document: mine, files: old?.files ?? [:], looks: old?.looks ?? [:]), pages: [[String: Any]]?
            if new.files["data"] == nil { new.files["data"] = try await send(file) }
            if let typed = Typed.of(id), let data = try? Versions.plain(typed), new.looks["typed.json"] != Self.sum(data) {
                new.looks["typed.json"] = Self.sum(data)
                for (name, spots) in try await send([("typed.json", data)], large: false) { new.files[name] = spots }
            }
            if old == nil || linked && new.looks["seen"] == nil {
                let read = try await read(mine, file, pictures: linked, many: looks)
                pages = read.pages
                for (name, spots) in read.files { new.files[name] = spots }
                if linked, !read.rest { new.looks["seen"] = "1" }
            }
            var head: [String: Any] = ["id": id, "name": mine.name]
            head["folder"] = mine.folder?.uuidString
            let rev = try await put(key, new, head: head, pages: pages)
            state.marks[key] = Mark(mine: print, rev: rev, seen: new.looks["seen"] != nil)
        }
        state.keep()
    }

    /// What it says, and how it looks. One that can't be read is there all the same, without pages. Many pictures are the
    /// `rest`: they don't hold up the file itself, and come in their own turn.
    private func read(_ document: Document, _ file: URL, pictures: Bool, many: Bool) async throws -> (pages: [[String: Any]], files: [String: [Spot]], rest: Bool) {
        if document.isText {
            let text = await Studio.make { (try? Data(contentsOf: file, options: .mappedIfSafe)).map { String(decoding: $0.prefix(400_000), as: UTF8.self) } ?? "" }
            return ([["id": "1", "text": String(text.prefix(60_000))]], [:], false)
        }
        guard Papers.fits(file), (document.size ?? 0) < 300_000_000, let data = try? await Papers.read(file).pdf, let pdf = PDFDocument(data: data), pdf.pageCount > 0 else { return ([], [:], false) }
        let typed = Typed.of(document.id), count = min(pdf.pageCount, 2000), most = Self.most(count), rest = pictures && !many && count > Self.few
        var pages: [[String: Any]] = [], files: [String: [Spot]] = [:], parts: [(name: String, data: Data)] = []
        for index in 0..<count {
            try Task.checkCancellation()
            // What was typed here is there as LaTeX, with its formulas.
            let text = if let typed { index == 0 ? String(typed.body.prefix(60_000)) : "(The whole text stands with page 1.)" } else { await Studio.make { String((pdf.page(index)?.string ?? "").prefix(most)) } }
            pages.append(["id": "\(index + 1)", "text": text])
            // A thick book is read, and looked at only where most of them begin.
            guard pictures, !rest, index < 300 else { continue }
            let picture = await Studio.make { () -> Data? in
                pdf.page(index).flatMap { Papers.picture($0, within: CGSize(width: 1500, height: 1500)) }.map { Remote.fit($0).data }
            }
            if let picture { parts.append(("\(index + 1).jpg", picture)) }
            if parts.count >= 20 {
                files.merge(try await send(parts, large: count > Self.few)) { $1 }
                parts = []
            }
        }
        if !parts.isEmpty { files.merge(try await send(parts, large: count > Self.few)) { $1 } }
        return (pages, files, rest)
    }

    // MARK: Pieces

    /// What was sent before, as far as it is still there.
    private func still(_ draft: Value?) async throws -> Value? {
        try paid()
        guard var draft, !draft.blobs.isEmpty else { return nil }
        let gone = Set(try await Remote.shared.ask("/app/cloud/missing", "POST", ["blobs": draft.blobs])["missing"] as? [String] ?? [])
        draft.files = draft.files.filter { !$0.value.contains { gone.contains($0.blob) } }
        return draft
    }

    /// These aren't there, whatever this device believes.
    private func lost(_ blobs: [String]) {
        let gone = Set(blobs)
        for key in state.there.keys {
            for kind in ["json", "draft"] {
                guard var value = Self.known(key, kind), value.blobs.contains(where: gone.contains) else { continue }
                value.files = value.files.filter { !$0.value.contains { gone.contains($0.blob) } }
                if let data = try? JSONEncoder().encode(value) { try? Disk.write(data, to: Self.file(key, kind)) }
            }
        }
    }

    /// Several small files in one piece. Returns where each of them lies.
    private func send(_ parts: [(name: String, data: Data)], large: Bool) async throws -> [String: [Spot]] {
        guard !parts.isEmpty else { return [:] }
        try paid()
        let lock = try lock()
        let (id, body, files) = try await Self.off {
            let id = lock.name(parts.map { Data($0.name.utf8) + $0.data })
            var body = Data(), files: [String: [Spot]] = [:]
            for part in parts {
                let sealed = try lock.seal(part.data)
                files[part.name] = [Spot(id, body.count, sealed.count)]
                body.append(sealed)
            }
            return (id, body, files)
        }
        try await Remote.shared.send("/app/cloud/blob/" + id, body, large: large)
        return files
    }

    /// So much of a large file goes at once.
    nonisolated private static let slice = 16_000_000

    /// One file, in as many pieces as it needs.
    private func send(_ file: URL) async throws -> [Spot] {
        try paid()
        let lock = try lock()
        let names = try await Self.off { () -> [(id: String, length: Int)] in
            let data = try Data(contentsOf: file, options: .mappedIfSafe)
            // An empty file is one piece too.
            return stride(from: 0, to: max(data.count, 1), by: Self.slice).map { at -> (id: String, length: Int) in
                let part = data.dropFirst(at).prefix(Self.slice)
                return autoreleasepool { (id: lock.name([part]), length: part.count) }
            }
        }
        let missing = Set(try await Remote.shared.ask("/app/cloud/missing", "POST", ["blobs": names.map { $0.id }])["missing"] as? [String] ?? [])
        for (index, one) in names.enumerated() where missing.contains(one.id) {
            try Task.checkCancellation()
            let sealed = try await Self.off { try lock.seal(Data(contentsOf: file, options: .mappedIfSafe).dropFirst(index * Self.slice).prefix(Self.slice)) }
            try await Remote.shared.send("/app/cloud/blob/" + one.id, sealed, large: names.count > 1)
        }
        return names.map { Spot($0.id, 0, $0.length + Lock.more) }
    }

    /// Several files. What lies in the same piece comes at once.
    private func fetch(_ names: [String], _ value: Value) async throws -> [String: Data] {
        let lock = try lock(), spots = names.flatMap { name in (value.files[name] ?? []).enumerated().map { (name: name, part: $0.offset, spot: $0.element) } }
        var all: [String: [Int: Data]] = [:]
        for (blob, some) in Dictionary(grouping: spots, by: { $0.spot.blob }) {
            try Task.checkCancellation()
            guard let from = some.map({ $0.spot.from }).min(), let to = some.map({ $0.spot.from + $0.spot.length }).max() else { continue }
            let data = try await Remote.shared.fetch("/app/cloud/blob/" + blob, from..<to)
            guard data.count == to - from else { throw Trouble(text: "This didn’t work. Try again.") }
            let opened = try await Self.off { try some.map { try lock.unseal(data.dropFirst($0.spot.from - from).prefix($0.spot.length)) } }
            for (one, data) in zip(some, opened) { all[one.name, default: [:]][one.part] = data }
        }
        return all.mapValues { parts in parts.sorted { $0.key < $1.key }.reduce(into: Data()) { $0.append($1.value) } }
    }

    /// One that may be very large, straight to its place.
    private func fetch(_ name: String, _ value: Value, to place: URL) async throws {
        guard let spots = value.files[name] else { throw Trouble(text: "This didn’t work. Try again.") }
        let lock = try lock(), new = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: new) }
        try Data().write(to: new)
        for spot in spots {
            try Task.checkCancellation()
            let data = try await Remote.shared.fetch("/app/cloud/blob/" + spot.blob, spot.from..<spot.from + spot.length)
            try await Self.off {
                let end = try FileHandle(forWritingTo: new)
                defer { try? end.close() }
                try end.seekToEnd()
                try end.write(contentsOf: lock.unseal(data))
            }
        }
        try await Self.off {
            try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: place.path) { try FileManager.default.moveItem(at: new, to: place) }
        }
    }

    // MARK: The lock

    /// 12 bytes to begin with, the locked content, and 16 that prove it. What isn't large is packed before.
    private struct Lock: Sendable {
        static let more = 28
        let key: SymmetricKey

        func seal(_ data: Data) throws -> Data {
            guard let all = try AES.GCM.seal(data, using: key).combined else { throw CryptoKitError.incorrectParameterSize }
            return all
        }
        func unseal(_ data: Data) throws -> Data { try AES.GCM.open(AES.GCM.SealedBox(combined: Data(data)), using: key) }
        func shut(_ data: Data) throws -> Data { try seal(Vault.deflated(data)) }
        func open(_ data: Data) throws -> Data { try Vault.inflated(unseal(data)) }

        /// The name of a piece goes by what is in it: the same is never sent twice. Nobody else can tell what it is.
        func name(_ parts: [Data]) -> String {
            var hash = HMAC<SHA256>(key: key)
            for part in parts { hash.update(data: part) }
            return hash.finalize().prefix(16).map { String(format: "%02x", $0) }.joined()
        }
    }

    private func lock() throws -> Lock {
        guard let text = Account.shared.pass?.key, let key = Data(base64Encoded: text.replacing("-", with: "+").replacing("_", with: "/") + "="), key.count == 32 else { throw CancellationError() }
        return Lock(key: SymmetricKey(data: key))
    }

    nonisolated private static func deflated(_ data: Data) throws -> Data { try (data as NSData).compressed(using: .zlib) as Data }
    nonisolated private static func inflated(_ data: Data) throws -> Data { try (data as NSData).decompressed(using: .zlib) as Data }

    nonisolated private static let queue = DispatchQueue(label: "vault", qos: .utility)
    nonisolated private static func off<Result>(_ work: @escaping () throws -> Result) async throws -> Result {
        try await withCheckedThrowingContinuation { next in queue.async { next.resume(with: Swift.Result { try autoreleasepool(invoking: work) }) } }
    }
}
