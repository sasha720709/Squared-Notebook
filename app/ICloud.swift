import Foundation
import UIKit

/// The user's own iCloud. Everything lies in the app's hidden place there, with a ~ for every / in its name.
@MainActor
final class ICloud: Keeper {
    private var place: URL?
    private var query: NSMetadataQuery?
    private var ears: [NSObjectProtocol] = []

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
    }

    override func bring(_ spot: Spot) throws { try FileManager.default.startDownloadingUbiquitousItem(at: spot.url) }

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
        let url = place.appending(path: key.replacingOccurrences(of: "/", with: "~"))
        try await Self.off {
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
        Sky.versions(spot.url).map { version in
            Rival(read: { try await self.read(version.url) }, settle: { version.isResolved = true })
        }
    }

    override func settled(_ spot: Spot) async throws {
        let url = spot.url
        try await Self.off { Sky.forget(url) }
    }

    /// The PDFs lie here twice: once beside the notebook, and once for iCloud. The second goes once it has arrived there.
    override func tidy() {
        for (key, spot) in list where key.hasPrefix("Papers/") && spot.here && spot.up {
            let parts = key.split(separator: "/").map(String.init)
            guard parts.count == 3, let id = UUID(uuidString: parts[1]), store[id] != nil, FileManager.default.fileExists(atPath: Papers.file(id, parts[2]).path) else { continue }
            try? FileManager.default.evictUbiquitousItem(at: spot.url)
        }
    }
}
