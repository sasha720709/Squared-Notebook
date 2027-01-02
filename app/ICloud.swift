import Foundation
import Observation
import UIKit

/// The user's own iCloud. Everything lies in the app's hidden place there, with a ~ for every / in its name.
@MainActor @Observable
final class ICloud: Keeper {
    @ObservationIgnored private var place: URL?
    @ObservationIgnored private var query: NSMetadataQuery?
    @ObservationIgnored private var ears: [NSObjectProtocol] = []
    /// Another device keeps its notebooks somewhere else now, and says so here: see Keeping.Place.
    private(set) var moved: String?
    private static let note = "Moved/Place"
    /// This device keeps them here again, so that note has to go.
    @ObservationIgnored private var returns: Bool {
        get { UserDefaults.standard.bool(forKey: "icloud.returns") }
        set { UserDefaults.standard.set(newValue, forKey: "icloud.returns") }
    }

    /// They want it until they say no.
    init(_ store: Store) {
        super.init(store, "icloud", on: true)
        let past = state.marks.reduce(into: state.past ?? [:]) { all, mark in if all[mark.key] == nil, let date = mark.value.changed { all[mark.key] = [date] } }
        Versions.shared.begin(store, past: past, writers: state.writers ?? [:])
        listen()
        ears.append(NotificationCenter.default.addObserver(forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stop()
                self?.sync()
            }
        })
    }

    /// With what older builds look for here, see Versions.swift.
    override func keep() {
        (state.past, state.writers) = Versions.shared.told
        super.keep()
    }

    override func stop() {
        query?.stop()
        (query, place) = (nil, nil)
        super.stop()
    }

    /// Finds the app's place in iCloud and starts to list what is in it. False as long as there is no list.
    override func ready() async throws -> Bool {
        if Sky.used, Sky.on {
            if query == nil {
                try FileManager.default.createDirectory(at: Sky.place, withIntermediateDirectories: true)
                (place, reachable, query) = (Sky.place, true, NSMetadataQuery())
            }
            since = Sky.since
            return true
        }
        if query != nil { return since != .distantFuture }
        // It asks another process, and waits as long as that one is busy.
        guard let token = try await Self.off({ FileManager.default.ubiquityIdentityToken }),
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
            keep()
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

    /// Takes the list as iCloud has it now.
    override func look() async throws {
        if Sky.used, Sky.on {
            (list, done) = ([:], [:])
            for name in Sky.files { list[name.replacingOccurrences(of: "~", with: "/")] = Spot(url: Sky.place.appending(path: name), date: Sky.date(name), here: true, up: true, clash: !Sky.versions(Sky.place.appending(path: name)).isEmpty) }
            try await heed()
            return
        }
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
        recall()
        try await heed()
    }

    /// What this device and the others say about where they keep their notebooks now.
    private func heed() async throws {
        if returns, list[Self.note] != nil { try await remove(Self.note) }
        if returns { returns = false }
        if moved != nil, list[Self.note] == nil { moved = nil }
        if let spot = list[Self.note] {
            if spot.here { moved = (try? await read(spot.url)).map { String(decoding: $0, as: UTF8.self) } } else { try? await bring(spot) }
        }
    }

    /// They are kept here again. Another device's word stays, unless somebody has decided about it.
    func welcome(decided: Bool) {
        if decided || UserDefaults.standard.bool(forKey: "icloud.noted") { returns = true }
        UserDefaults.standard.removeObject(forKey: "icloud.noted")
    }

    /// Everything is in another place now, and nothing more is saved here. What is here stays.
    func leave(for other: String) {
        if let place {
            UserDefaults.standard.set(true, forKey: "icloud.noted")
            Task { _ = try? await Self.write(Data(other.utf8), Self.note, in: place) }
        }
        turn(false)
    }

    /// iCloud is a process of its own, and whoever asks it waits for its answer. Where much is on its way, after the app was
    /// installed again, that is long, and there is a lot to ask for. So it never happens on the main thread.
    override func bring(_ spot: Spot) async throws {
        let url = spot.url
        try await Self.off { try FileManager.default.startDownloadingUbiquitousItem(at: url) }
        try Task.checkCancellation()
    }

    override func read(_ url: URL) async throws -> Data {
        try await Self.off {
            var trouble: NSError?, found: Result<Data, Error>?
            NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &trouble) { url in found = Result { try Data(contentsOf: url) } }
            if let trouble { throw trouble }
            guard let found else { throw CocoaError(.fileReadUnknown) }
            return try found.get()
        }
    }

    override func put(_ data: Data, _ key: String) async throws -> Spot {
        guard let place else { throw CancellationError() }
        return try await Self.write(data, key, in: place)
    }

    private static func write(_ data: Data, _ key: String, in place: URL) async throws -> Spot {
        let url = place.appending(path: key.replacingOccurrences(of: "/", with: "~"))
        try await off {
            var trouble: NSError?, failed: Error?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &trouble) { url in
                do { try data.write(to: url, options: .atomic) } catch { failed = error }
            }
            if let error = trouble ?? failed { throw error }
        }
        return Spot(url: url, date: .now)
    }

    override func drop(_ spot: Spot) async throws {
        try await Self.off {
            var trouble: NSError?, failed: Error?
            NSFileCoordinator().coordinate(writingItemAt: spot.url, options: .forDeleting, error: &trouble) { url in
                do { try FileManager.default.removeItem(at: url) } catch CocoaError.fileNoSuchFile {} catch { failed = error }
            }
            if let error = trouble ?? failed { throw error }
        }
    }

    override func rivals(_ key: String, _ spot: Spot) async throws -> [Rival] {
        try await Self.off { Sky.versions(spot.url) }.map { version in
            Rival(read: { try await self.read(version.url) }, settle: { try await Self.off { version.isResolved = true } })
        }
    }

    override func settled(_ spot: Spot) async throws {
        let url = spot.url
        try await Self.off { Sky.forget(url) }
    }

    /// The PDFs lie here twice: once beside the notebook, and once for iCloud. The second goes once it has arrived there.
    override func tidy() async {
        let twice = list.compactMap { key, spot -> URL? in
            guard key.hasPrefix("Papers/"), spot.here, spot.up else { return nil }
            let parts = key.split(separator: "/").map(String.init)
            guard parts.count == 3, let id = UUID(uuidString: parts[1]), store[id] != nil, FileManager.default.fileExists(atPath: Papers.file(id, parts[2]).path) else { return nil }
            return spot.url
        }
        guard !twice.isEmpty else { return }
        try? await Self.off { for url in twice { try? FileManager.default.evictUbiquitousItem(at: url) } }
    }
}
