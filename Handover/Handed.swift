import Foundation

/// Files on their way from the share menu to the app. Both can reach the folder they lie in.
enum Handed {
    static let group = "group.com.sasha.squarednotebook"
    /// Said aloud when a file has been put down, for the case that the app is on the screen beside the other one.
    static let sign = "com.sasha.squarednotebook.handed"
    private static var place: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "Handed") }
    private static let taken = URL.temporaryDirectory.appending(path: "Handed")

    // MARK: In the share menu

    /// Puts a copy down. It is there all at once, so the app never finds half a file.
    static func put(_ file: URL, named name: String?) throws {
        guard let place else { throw CocoaError(.fileNoSuchFile) }
        let files = FileManager.default, id = UUID().uuidString
        let draft = place.appending(path: "." + id)
        try files.createDirectory(at: draft, withIntermediateDirectories: true)
        do {
            try files.copyItem(at: file, to: draft.appending(path: Self.name(file, name)))
            try files.moveItem(at: draft, to: place.appending(path: id))
        } catch {
            try? files.removeItem(at: draft)
            throw error
        }
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(sign as CFString), nil, nil, true)
    }

    /// The name the other app gives it, with the file's own ending.
    private static func name(_ file: URL, _ given: String?) -> String {
        let ending = file.pathExtension
        var stem = given ?? ""
        if !ending.isEmpty, stem.lowercased().hasSuffix("." + ending.lowercased()) { stem = String(stem.dropLast(ending.count + 1)) }
        stem = stem.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespacesAndNewlines.union(["."]))
        guard !stem.isEmpty else { return file.lastPathComponent }
        // A file's name has room for 255 bytes.
        while stem.utf8.count > 200 { stem.removeLast() }
        return ending.isEmpty ? stem : stem + "." + ending
    }

    // MARK: In the app

    /// A file has been put down while the app is running.
    static let came = Notification.Name("handed")

    /// Hears the sign from the share menu and passes it on inside the app.
    static func listen() {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async { NotificationCenter.default.post(name: Handed.came, object: nil) }
        }, sign as CFString, nil, .deliverImmediately)
    }

    /// Takes everything out that is waiting, the oldest first. What one window has taken, another doesn't find any more.
    static func take() -> [URL] {
        guard let place else { return [] }
        let files = FileManager.default
        guard let waiting = try? files.contentsOfDirectory(at: place, includingPropertiesForKeys: [.contentModificationDateKey]) else { return [] }
        func age(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        try? files.createDirectory(at: taken, withIntermediateDirectories: true)
        return waiting.sorted { age($0) < age($1) }.compactMap { spot in
            // One that was never finished, because the share menu was closed on the way.
            if spot.lastPathComponent.hasPrefix(".") {
                if age(spot) < .now.addingTimeInterval(-86400) { try? files.removeItem(at: spot) }
                return nil
            }
            let mine = taken.appending(path: spot.lastPathComponent)
            guard (try? files.moveItem(at: spot, to: mine)) != nil else { return nil }
            return try? files.contentsOfDirectory(at: mine, includingPropertiesForKeys: nil).first
        }
    }

    /// Clears away the copy, once it is a notebook.
    static func done(_ file: URL) {
        let spot = file.deletingLastPathComponent()
        guard spot.deletingLastPathComponent().lastPathComponent == "Handed" else { return }
        try? FileManager.default.removeItem(at: spot)
    }
}
