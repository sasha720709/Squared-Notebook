import Foundation
import Observation
import UIKit

/// The user's own Google Drive, in the folder “Open Write”. The app sees only what it has put there itself. Every file
/// carries a note that says what it is, so it may be renamed or moved.
///
/// Drive keeps one file where two devices have written, but it also keeps its older versions. So after a notebook was
/// saved, the versions are looked at: one between what this device knew and what it wrote is from somebody else, who
/// didn't know of this one either. It counts as a rival, as with iCloud.
@MainActor @Observable
final class OnDrive: Keeper {
    /// Whose Drive it is.
    private(set) var person = UserDefaults.standard.string(forKey: "ondrive.person")

    @ObservationIgnored private var root: String?
    @ObservationIgnored private var asked = false
    @ObservationIgnored private var twins: [String: [DriveFile]] = [:]
    @ObservationIgnored private var news: String?
    @ObservationIgnored private var watch: Task<Void, Never>?

    private static let mark = "openwrite", what = "what"

    init(_ store: Store) {
        super.init(store, "ondrive", on: false, direct: true)
        listen()
    }

    override func stop() {
        watch?.cancel()
        (watch, root, asked, twins, news) = (nil, nil, false, [:], nil)
        super.stop()
    }

    /// Nothing more goes there. What is there stays.
    func leave() {
        turn(false)
        person = nil
        UserDefaults.standard.removeObject(forKey: "ondrive.person")
        Task { await Google.shared.forget() }
    }

    override func ready() async throws -> Bool {
        guard Google.signedIn else {
            reachable = false
            return false
        }
        guard !asked else { return true }
        let who = try await Drive.who(), account = Data(who.id.utf8)
        try Task.checkCancellation()
        if state.account != account {
            // Another Drive: what was agreed with the last one means nothing there.
            if state.account != nil { (state, known) = (State(), false) }
            state.account = account
            keep()
        }
        (person, asked, reachable) = (who.name, true, true)
        UserDefaults.standard.set(who.name, forKey: "ondrive.person")
        return true
    }

    override func failed(_ error: Error) {
        if error is Google.SignedOut { (reachable, asked) = (false, false) }
        trouble = error is URLError ? String(localized: "No connection to Google Drive. It will try again.") : error.localizedDescription
        if !(error is Google.SignedOut) { later(60) }
    }

    // MARK: Looking

    override func look() async throws {
        if news == nil { news = try await Drive.now() }
        let all = try await Drive.list("appProperties has { key='\(Self.mark)' and value='1' }")
        try Task.checkCancellation()
        // The oldest of several counts. That is the same one for every device, whatever is written in them.
        let kinds = Dictionary(grouping: all) { $0.appProperties?[Self.what] ?? "" }.mapValues { $0.sorted { ($0.createdTime ?? "", $0.id) < ($1.createdTime ?? "", $1.id) } }
        root = kinds["Root"]?.first?.id
        (list, twins) = ([:], [:])
        try await interrupted()
        for (key, files) in kinds where key.contains("/") {
            let isBook = key.hasPrefix("Notebooks/")
            if files.count > 1 {
                if isBook { twins[key] = Array(files.dropFirst()) } else { for file in files.dropFirst() { try await Drive.bin(file.id) } }
            }
            list[key] = Self.spot(files[0], clash: isBook && (files.count > 1 || state.over?[key]?.isEmpty == false))
        }
        recall()
        if since == .distantFuture { since = .now }
        follow()
    }

    private static func spot(_ file: DriveFile, clash: Bool = false) -> Spot {
        Spot(url: URL(string: Drive.files)!.appending(path: file.id), date: date(file.modifiedTime), up: true, clash: clash, sum: file.md5Checksum, version: file.headRevisionId)
    }

    private static func date(_ text: String?) -> Date {
        guard let text else { return .distantPast }
        return (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) ?? (try? Date(text, strategy: .iso8601)) ?? .distantPast
    }

    /// Drive doesn't call. While the app is in use, it is asked now and then whether anything is new.
    private func follow() {
        guard watch == nil else { return }
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Gadget.ear))
                guard let self, !Task.isCancelled else { return }
                guard UIApplication.shared.applicationState == .active, !busy, let news, let heard = try? await Drive.news(news), !Task.isCancelled else { continue }
                self.news = heard.next
                if heard.any { sync() }
            }
        }
    }

    // MARK: Files

    private static func id(_ url: URL) -> String { url.lastPathComponent }

    override func read(_ url: URL) async throws -> Data { try await Drive.download(Self.id(url)) }

    override func put(_ data: Data, _ key: String) async throws -> Spot {
        let (name, type) = about(key), old = list[key]
        guard let old else {
            if root == nil { root = try await Drive.folder("Open Write", [Self.mark: "1", Self.what: "Root"]).id }
            return Self.spot(try await Drive.save(data, name, type, parent: root, notes: [Self.mark: "1", Self.what: key]))
        }
        let id = Self.id(old.url), isBook = key.hasPrefix("Notebooks/")
        if isBook, let known = old.version {
            // The list may be some minutes old by now.
            guard try await Drive.look(id)?.headRevisionId == known else { throw Later() }
            state.writing = (state.writing ?? [:]).merging([key: Writing(file: id, version: known)]) { $1 }
            keep()
        }
        let new: DriveFile
        do { new = try await Drive.save(data, name, type, id: id) } catch let error as Drive.Refused where error.status == 404 {
            // It was deleted for good meanwhile.
            state.writing?[key] = nil
            list[key] = nil
            throw Later()
        }
        guard isBook, let known = old.version, let mine = new.headRevisionId else { return Self.spot(new) }
        try await compare(key, id, after: known, mine: mine)
        let clash = state.over?[key]?.isEmpty == false
        if clash { later(2) }
        return Self.spot(new, clash: clash)
    }

    override func drop(_ spot: Spot) async throws { try await Drive.bin(Self.id(spot.url)) }

    /// What lies between the version that was known and the one that is mine now, nobody has seen.
    private func compare(_ key: String, _ id: String, after known: String, mine: String?) async throws {
        let all = try await Drive.versions(id), end = mine.flatMap { all.firstIndex(of: $0) } ?? all.count - 1
        if let start = all.firstIndex(of: known), start + 1 < end {
            let new = all[(start + 1)..<end].map { Writing(file: id, version: $0) }
            state.over = (state.over ?? [:]).merging([key: new]) { old, new in old + new.filter { !old.contains($0) } }
        }
        state.writing?[key] = nil
        keep()
    }

    /// The app was closed, or the connection went, while something was being saved. Whether it arrived isn't known.
    private func interrupted() async throws {
        for (key, writing) in state.writing ?? [:] {
            do { try await compare(key, writing.file, after: writing.version, mine: nil) } catch let error as Drive.Refused where error.status == 404 {
                state.writing?[key] = nil
            }
        }
    }

    override func rivals(_ key: String, _ spot: Spot) async throws -> [Rival] {
        let files = (twins[key] ?? []).map { file in
            Rival(read: { try await Drive.download(file.id) }, settle: { try await Drive.bin(file.id) })
        }
        let versions = (state.over?[key] ?? []).map { one in
            Rival(read: { try await Drive.download(one.file, version: one.version) }, settle: {
                self.state.over?[key]?.removeAll { $0 == one }
                self.keep()
            })
        }
        return files + versions
    }

    /// How a file is called on Drive, for people who look into the folder.
    private func about(_ key: String) -> (name: String, type: String) {
        let parts = key.split(separator: "/").map(String.init), id = parts[1]
        func book(_ id: String) -> String { UUID(uuidString: id).flatMap { store[$0]?.name } ?? id }
        switch parts[0] {
        case "Notebooks": return (book(id) + ".openwrite", "application/octet-stream")
        case "Papers": return (book(id) + ".pdf", "application/pdf")
        case "Folders": return ((store.folder(UUID(uuidString: id))?.name ?? id) + ".folder", "application/json")
        case "Files": return ((store.document(id)?.name ?? id) + ".info", "application/json")
        case "Data": return (store.document(id)?.name ?? id, store.document(id)?.type ?? "application/octet-stream")
        case "Setup": return ("Settings " + id, "application/octet-stream")
        default: return (key.replacingOccurrences(of: "/", with: " "), "text/plain")
        }
    }
}
