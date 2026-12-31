import Foundation

/// Files on their way from the share menu to the app. Both can reach the folder they lie in.
enum Handed {
    static let group = "group.com.sasha.squarednotebook"
    /// Said aloud when a file has been put down, for the case that the app is on the screen beside the other one.
    static let sign = "com.sasha.squarednotebook.handed"
    private static var place: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "Handed") }
    private static let taken = URL.temporaryDirectory.appending(path: "Handed")
    /// Lies beside a file and says where it goes.
    private static let wishes = ".wish"

    // MARK: In the share menu

    /// A copy that waits until somebody has chosen where it goes. The app doesn't see it yet.
    struct Draft: Sendable {
        let id: String
        /// What it is called without its ending.
        let name: String
    }

    /// Copies a file at once: it may only be there for a moment.
    static func draft(_ file: URL, named name: String?) throws -> Draft {
        guard let place else { throw CocoaError(.fileNoSuchFile) }
        let files = FileManager.default, id = UUID().uuidString, spot = place.appending(path: "." + id), name = Self.name(file, name)
        try files.createDirectory(at: spot, withIntermediateDirectories: true)
        do { try files.copyItem(at: file, to: spot.appending(path: name)) } catch {
            try? files.removeItem(at: spot)
            throw error
        }
        return Draft(id: id, name: (name as NSString).deletingPathExtension)
    }

    /// Hands it to the app. It is there all at once, so the app never finds half a file.
    static func put(_ draft: Draft, _ wish: Wish) throws {
        guard let place else { throw CocoaError(.fileNoSuchFile) }
        let spot = place.appending(path: "." + draft.id)
        try JSONEncoder().encode(wish).write(to: spot.appending(path: wishes), options: .atomic)
        try FileManager.default.moveItem(at: spot, to: place.appending(path: draft.id))
    }

    /// All of them are there.
    static func call() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(sign as CFString), nil, nil, true)
    }

    static func drop(_ draft: Draft) {
        if let place { try? FileManager.default.removeItem(at: place.appending(path: "." + draft.id)) }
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
            return try? files.contentsOfDirectory(at: mine, includingPropertiesForKeys: nil).first { $0.lastPathComponent != wishes }
        }
    }

    /// Where this file goes and what it is called, if that was chosen in the share menu.
    static func wish(_ file: URL) -> Wish? {
        guard ours(file), let data = try? Data(contentsOf: file.deletingLastPathComponent().appending(path: wishes)) else { return nil }
        return try? JSONDecoder().decode(Wish.self, from: data)
    }

    private static func ours(_ file: URL) -> Bool { file.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent == "Handed" }

    /// Clears away the copy, once it is a notebook.
    static func done(_ file: URL) {
        if ours(file) { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    }
}

/// Where a file goes and what it is called there.
struct Wish: Codable, Hashable, Sendable {
    enum Goal: Codable, Hashable, Sendable {
        /// The AI finds a folder for it.
        case ai
        /// Without one, it is the main page.
        case folder(UUID?)
        /// Its pages go into this notebook.
        case book(UUID)
    }
    var goal = Goal.folder(nil)
    /// Without one, the AI thinks of a name.
    var name: String?
}

/// What the share menu has to know about the app, which writes it down whenever something of it changes.
struct Rack: Codable, Equatable, Sendable {
    struct Folder: Codable, Hashable, Identifiable, Sendable {
        var id: UUID
        var name: String
        var parent: UUID?
    }
    struct Book: Codable, Hashable, Sendable {
        var id: UUID
        var name: String
    }
    var folders: [Folder] = []
    /// The notebook that was opened last.
    var book: Book?
    /// The AI that finds the folder, if there is one.
    var ai: String?

    static let empty = Rack()

    private static func file(_ name: String) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Handed.group)?.appending(path: name)
    }
    private static func read<Thing: Decodable>(_ name: String) -> Thing? {
        file(name).flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Thing.self, from: $0) }
    }
    private static func write(_ thing: some Encodable, _ name: String) {
        guard let file = file(name), let data = try? JSONEncoder().encode(thing) else { return }
        try? data.write(to: file, options: .atomic)
    }

    static func read() -> Rack { read("Rack.json") ?? .empty }
    func write() { Self.write(self, "Rack.json") }

    func folders(in parent: UUID?) -> [Folder] {
        folders.filter { $0.parent == parent }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The folder and those it lies in, from the inside out.
    func way(_ id: UUID?) -> [UUID] {
        var way: [UUID] = [], next = id
        while let folder = folders.first(where: { $0.id == next }), !way.contains(folder.id) {
            way.append(folder.id)
            next = folder.parent
        }
        return way
    }

    // MARK: What was chosen last

    /// Where the next file goes, unless somebody says otherwise: where the last one went, and the first time wherever
    /// the AI finds. A notebook is chosen anew each time.
    var usual: Wish.Goal {
        switch Self.read("Goal.json") as Wish.Goal? {
        case .folder(let id?) where folders.contains { $0.id == id }: .folder(id)
        case .folder(nil): .folder(nil)
        default: ai == nil ? .folder(nil) : .ai
        }
    }

    static func keep(_ goal: Wish.Goal) {
        if case .book = goal { return }
        write(goal, "Goal.json")
    }
}
