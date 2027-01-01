import CryptoKit
import Foundation
import UIKit

/// Which version of a notebook came out of which. The user's own iCloud and our cloud both go by this, also when both
/// are on: the newer one wins, and what was written apart on two devices stays as two notebooks.
@MainActor
final class Versions {
    static let shared = Versions()

    private struct State: Codable {
        /// When notebooks had been changed last, each time this device and a cloud agreed. A version with one of these
        /// dates is only an older one: nothing was written in it that isn't in the newer.
        var past: [String: [Date]] = [:]
        /// When each device wrote last in the version that is here. Of two versions, one came out of the other if it
        /// has everything that was written in that one.
        var writers: [String: [String: Date]] = [:]

        static let file = URL.applicationSupportDirectory.appending(path: "versions.json")
        static func load() -> State? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(State.self, from: $0) } }
    }

    private var store: Store!
    private var state = State()
    /// Whether a notebook was deleted, here or on another device, as one of the clouds knows it.
    private var graves: [(UUID) -> Bool] = []

    /// `past` and `writers` are what icloud.json says. Builds before this had a file of its own knew it only from there,
    /// and somebody may go back to one of those for a while: the App Store has an older version than TestFlight. So it is
    /// kept there as well, and what is newer there counts.
    func begin(_ store: Store, past: [String: [Date]], writers: [String: [String: Date]]) {
        (self.store, graves, state) = (store, [], State.load() ?? State())
        for (key, dates) in past {
            let known = state.past[key] ?? [], last = known.last ?? .distantPast, new = dates.filter { !known.contains($0) }
            if !new.isEmpty { state.past[key] = Array((new.filter { $0 < last } + known + new.filter { $0 > last }).suffix(200)) }
        }
        func last(_ all: [String: Date]?) -> Date { all?.values.max() ?? .distantPast }
        for (key, all) in writers where last(all) > last(state.writers[key]) { state.writers[key] = all }
    }

    /// For icloud.json.
    var told: (past: [String: [Date]], writers: [String: [String: Date]]) { (state.past, state.writers) }

    func ask(_ buried: @escaping (UUID) -> Bool) { graves.append(buried) }
    func buried(_ id: UUID) -> Bool { graves.contains { $0(id) } }

    func keep() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        Disk.queue.async { try? Disk.write(data, to: State.file) }
    }

    private static func key(_ id: UUID) -> String { "Notebooks/" + id.uuidString }

    // MARK: Who has written

    /// This device, as it signs what is written on it. After it was installed again it is another one.
    private static let me = String(Data((UIDevice.current.identifierForVendor ?? UUID()).uuidString.utf8).sum.prefix(8))

    /// Who has written in the version that is here, and when. How a notebook was at first, on every device or before
    /// they signed, is nobody's.
    func writers(of book: Notebook) -> [String: Date] {
        let key = Self.key(book.id)
        var all = state.writers[key] ?? (state.past[key]?.last ?? (book.id == Guide.id ? Guide.born : nil)).map { ["": $0] } ?? [:]
        if !all.values.contains(book.changed) { all[Self.me] = book.changed }
        return all
    }

    func sign(_ id: UUID, _ writers: [String: Date]?) { state.writers[Self.key(id)] = writers }

    /// Here and there it is the same now.
    func agree(_ id: UUID, _ changed: Date) {
        let key = Self.key(id)
        guard state.past[key]?.last != changed else { return }
        state.past[key] = Array(((state.past[key] ?? []) + [changed]).suffix(200))
    }

    private func knew(_ id: UUID, _ date: Date) -> Bool { state.past[Self.key(id)]?.contains(date) == true }

    /// The version that is here, with who has written in it. Nil if that isn't known: builds before 209 didn't sign.
    func signed(_ book: Notebook) -> Notebook? {
        let key = Self.key(book.id)
        guard state.writers[key] != nil || state.past[key] == nil && book.id == Guide.id else { return nil }
        var book = book
        book.writers = writers(of: book)
        return book
    }

    /// Everything that was written in the old version is in the new one too, or in a notebook of its own.
    func holds(_ new: Notebook, _ old: Notebook) -> Bool {
        if new.changed == old.changed { return true }
        let after = new.changed > old.changed && knew(new.id, old.changed)
        guard let news = new.writers, let olds = old.writers else { return after }
        return olds.allSatisfy { news[$0.key] ?? .distantPast >= $0.value } || after && Set(olds.keys) == [""]
    }

    // MARK: Which one stays

    enum Choice {
        /// The one that is here. Questions that were only asked in the other one are taken over, if it is worth looking.
        case mine(asked: Bool)
        /// The one from there. If something was written here that isn't in it, that becomes a notebook of its own.
        case theirs(apart: Bool)
    }

    /// `touched`: something is different here since both sides agreed. `base`: when it had been changed last by then.
    func choose(_ mine: Notebook, _ new: Notebook, touched: Bool, agreed: Bool, base: Date?) -> Choice {
        // By who has written in them, all devices decide the same. That comes first: a device that has taken over another
        // version since also knows the older one, and two of them would go on replacing each other's forever.
        if let all = signed(mine), new.writers != nil, mine.changed != new.changed {
            // One that has become a notebook of its own already counts as older too. If both have, the newer wins.
            let own = doubled(new) && (mine.changed > new.changed || !doubled(mine))
            if holds(all, new) || !holds(new, all) && own { return .mine(asked: true) }
            return .theirs(apart: !holds(new, all))
        }
        // Another device has sent an older version once more.
        if mine.changed > new.changed, knew(mine.id, new.changed) { return .mine(asked: true) }
        guard touched else { return .theirs(apart: false) }
        // Changed on both sides. Only a name or a place is no reason for two notebooks, what was written is.
        // Every device makes the same welcome notebook by itself, so there both sides know how it was at first.
        let base = base ?? (mine.id == Guide.id ? Guide.born : nil)
        if !agreed, base == nil, mine.stamp > new.stamp || mine.changed > new.changed { return .mine(asked: false) }
        if let base, new.changed == base, mine.changed != base { return .mine(asked: false) }
        // One that is just as it came here holds nothing that could get lost.
        let safe = Guide.fresh(mine) || mine.saved == mine.stamp
        if safe, mine.changed > new.changed { return .mine(asked: false) }
        return .theirs(apart: !safe && mine.changed != new.changed && base != mine.changed)
    }

    // MARK: Two out of one

    /// Makes a second notebook out of a version, once. Returns whether it did.
    @discardableResult func double(_ data: Data) async throws -> Bool {
        let version = try await Task.detached(priority: .utility) { try Export.notebook(in: data) }.value, new = Self.twin(version)
        guard !doubled(version) else { return false }
        let double = try await Task.detached(priority: .utility) { try Export.double(data, as: new) }.value
        store.adopt(double)
        sign(new, ["": version.changed])
        keep()
        return true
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

    // MARK: What it is like

    /// Without what matters on this device only.
    nonisolated static func bare(_ book: Notebook) -> Notebook {
        var bare = book
        (bare.open, bare.seen, bare.drive, bare.original, bare.saved, bare.taken, bare.writers) = (0, nil, nil, nil, nil, nil, nil)
        return bare
    }

    nonisolated static func bare(_ folder: Folder) -> Folder {
        var bare = folder
        (bare.drive, bare.brief, bare.briefVersion) = (nil, nil, nil)
        return bare
    }

    nonisolated static func plain(_ thing: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(thing)
    }

    nonisolated static func print(_ folder: Folder) -> String { (try? plain(bare(folder)))?.sum ?? "" }
    nonisolated static func print(_ document: Document) -> String { (try? plain(document))?.sum ?? "" }

    /// The questions and the typed text have no date in the notebook: those of their files count.
    nonisolated static func print(_ book: Notebook) -> String {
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
    func prints() async -> [UUID: String] {
        let books = store.notebooks
        return await Task.detached(priority: .utility) { Dictionary(books.map { ($0.id, Self.print($0)) }) { one, _ in one } }.value
    }
}

extension Data {
    var sum: String { Insecure.MD5.hash(data: self).map { String(format: "%02x", $0) }.joined() }
}
