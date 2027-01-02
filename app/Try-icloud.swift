import PencilKit
import SwiftUI
import UIKit

/// A pretend iCloud: a folder that several devices share. ways.py puts it where the app asks for the real one.
/// Everything else is the app's own code.
enum Sky {
    static let used = ["icloud", "drive", "vault"].contains { CommandLine.arguments.contains($0) }
    nonisolated(unsafe) static var on = true
    /// Since when its list is known.
    nonisolated(unsafe) static var since = Date.now - 600
    nonisolated(unsafe) static var place = URL(fileURLWithPath: "/tmp/sky")
    /// Of two versions that were written without a connection, iCloud keeps the older one beside the file.
    private static let others = URL(fileURLWithPath: "/tmp/sky-versions")
    final class Version {
        let url: URL
        var isResolved = false
        init(_ url: URL) { self.url = url }
    }
    /// Without a connection, a device knows nothing of other versions.
    nonisolated(unsafe) static var online = true
    /// As the app was before a notebook said who had written in it.
    nonisolated(unsafe) static var blind = false
    /// By so many seconds the clock of the device in the hand is wrong.
    nonisolated(unsafe) static var clock = 0.0
    /// As the app was while a clock that was set back also set back the date of a notebook.
    nonisolated(unsafe) static var naive = false
    static func versions(_ url: URL) -> [Version] {
        guard online else { return [] }
        let place = others.appending(path: url.lastPathComponent)
        return ((try? FileManager.default.contentsOfDirectory(at: place, includingPropertiesForKeys: nil)) ?? []).map(Version.init)
    }
    static func beside(_ data: Data, _ name: String) {
        let there = others.appending(path: name)
        try! FileManager.default.createDirectory(at: there, withIntermediateDirectories: true)
        try! data.write(to: there.appending(path: UUID().uuidString))
    }
    static func forget(_ url: URL) { try? FileManager.default.removeItem(at: others.appending(path: url.lastPathComponent)) }

    /// Each of two devices worked in a copy of its own. Both have a connection again.
    static func meet(_ a: URL, _ b: URL) {
        func data(_ place: URL, _ name: String) -> Data? { try? Data(contentsOf: place.appending(path: name)) }
        func date(_ place: URL, _ name: String) -> Date { (try? FileManager.default.attributesOfItem(atPath: place.appending(path: name).path))?[.modificationDate] as? Date ?? .distantPast }
        let names = Set([a, b].flatMap { (try? FileManager.default.contentsOfDirectory(atPath: $0.path)) ?? [] })
        for name in names.sorted() {
            let old = data(place, name), one = data(a, name), two = data(b, name)
            let newer = date(a, name) > date(b, name) ? one : two, older = date(a, name) > date(b, name) ? two : one
            let new = one == old ? two : two == old ? one : newer
            try! new?.write(to: place.appending(path: name))
            guard one != two, one != old, two != old, let older else { continue }
            beside(older, name)
        }
    }
    static var files: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: place.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted() }
    static func date(_ name: String) -> Date { (try? FileManager.default.attributesOfItem(atPath: place.appending(path: name).path))?[.modificationDate] as? Date ?? .distantPast }
}

/// iCloud as it really is: a device works in a copy of its own, and the copies meet when it has a connection.
enum Wire {
    private static let server = URL(fileURLWithPath: "/tmp/sky-server")
    private static func own(_ name: String) -> URL { URL(fileURLWithPath: "/tmp/sky-own").appending(path: name) }
    private static func was(_ name: String) -> URL { URL(fileURLWithPath: "/tmp/sky-was").appending(path: name) }
    nonisolated(unsafe) static var clashes = 0

    static func clear() {
        clashes = 0
        for old in ["/tmp/sky-server", "/tmp/sky-own", "/tmp/sky-was", "/tmp/sky-versions"] { try? FileManager.default.removeItem(atPath: old) }
    }
    static func forget(_ name: String) { for place in [own(name), was(name)] { try? FileManager.default.removeItem(at: place) } }
    static func enter(_ name: String) {
        Sky.place = own(name)
        try! FileManager.default.createDirectory(at: Sky.place, withIntermediateDirectories: true)
    }

    static func meet(_ name: String) {
        let files = FileManager.default, mine = own(name), before = was(name)
        for place in [server, mine, before] { try! files.createDirectory(at: place, withIntermediateDirectories: true) }
        func data(_ place: URL, _ file: String) -> Data? { try? Data(contentsOf: place.appending(path: file)) }
        func date(_ place: URL, _ file: String) -> Date { (try? files.attributesOfItem(atPath: place.appending(path: file).path))?[.modificationDate] as? Date ?? .distantPast }
        // With its date, or not at all where it isn't there.
        func copy(_ file: String, _ from: URL, _ to: URL) {
            try? files.removeItem(at: to.appending(path: file))
            try? files.copyItem(at: from.appending(path: file), to: to.appending(path: file))
        }
        for file in Set([server, mine, before].flatMap { (try? files.contentsOfDirectory(atPath: $0.path)) ?? [] }).sorted() {
            let here = data(mine, file), there = data(server, file), old = data(before, file)
            if here != there {
                if here == old || here == nil { copy(file, server, mine) } else if there == old || there == nil { copy(file, mine, server) } else {
                    let won = date(mine, file) > date(server, file)
                    Sky.beside(won ? there! : here!, file)
                    clashes += 1
                    if won { copy(file, mine, server) } else { copy(file, server, mine) }
                }
            }
            copy(file, server, before)
        }
    }
}

struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        var x = state ^ (state >> 33)
        x = x &* 0xff51afd7ed558ccd
        return x ^ (x >> 33)
    }
    mutating func one(in many: Int) -> Bool { Int.random(in: 0..<many, using: &self) == 0 }
}

/// A device. One of them is in the hand: its files and settings are where the app looks for them.
@MainActor
final class Gadget {
    static var now: Gadget?
    static var round = 0
    private static let own = [Disk.root, Disk.bin, Disk.outbox, Disk.library, URL.applicationSupportDirectory.appending(path: "icloud.json"), URL.applicationSupportDirectory.appending(path: "ondrive.json"), URL.applicationSupportDirectory.appending(path: "versions.json"), URL.applicationSupportDirectory.appending(path: "Vault")]
    /// Our own cloud (try/vault.swift), and whether the user's iCloud is there too.
    static var vault = false, sky = true
    /// Notebooks that are open, as if somebody was writing in them.
    static var held: Set<UUID>?
    /// The Keychain. It stays when the app is deleted.
    var secrets: [String: String] = [:]
    let name: String
    private(set) var store: Store!
    private(set) var icloud: ICloud!
    private(set) var drive: OnDrive!
    static var onDrive = false
    private var kept: [String: Any] = [:]
    private var place: URL { URL(fileURLWithPath: "/tmp/devices").appending(path: name) }

    init(_ name: String) { self.name = name }

    private static var domain: String { Bundle.main.bundleIdentifier! }

    /// The app is opened on this device.
    @discardableResult func take() -> Gadget {
        Gadget.now?.away()
        Gadget.now = self
        for file in Self.own {
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.moveItem(at: place.appending(path: file.lastPathComponent), to: file)
        }
        UserDefaults.standard.setPersistentDomain(kept, forName: Self.domain)
        // A new start reads it, and writes nothing.
        Themes.shared.read()
        if kept[Themes.key] == nil { UserDefaults.standard.removeObject(forKey: Themes.key) }
        if !Self.sky { UserDefaults.standard.set(false, forKey: "icloud") }
        store = Store()
        if Self.onDrive { for (key, on) in [("icloud", false), ("ondrive", true)] { UserDefaults.standard.set(on, forKey: key) } }
        icloud = ICloud(store)
        drive = OnDrive(store)
        if Self.vault { began() } else {
            keeps()
            Guide.begin(store, icloud)
        }
        return self
    }

    /// What waits for a second waits so long. With "quick" it is over at once, so that everything overlaps.
    static let pace = CommandLine.arguments.contains("quick") ? 0.001 : 1
    /// How often a device asks Drive for news. With "watch" and "ghost" all the time.
    static let ear = CommandLine.arguments.contains("ghost") || CommandLine.arguments.contains("watch") ? 0.2 : 45
    /// What devices wrote that had been put away. There must be nothing of it, or this check proves nothing.
    static var ghosts: [String] = []
    static func writes(_ keeper: Keeper, _ id: UUID) {
        guard keeper !== now?.icloud, keeper !== now?.drive else { return }
        ghosts.append("\(id.uuidString.prefix(4)) while \(now?.name ?? "nobody") was in the hand")
    }
    /// With "cut" the app is closed in the middle of it, now and then, until the storm is over.
    static let cuts = CommandLine.arguments.contains("cut")
    static var over = false

    /// The app is closed. Nothing of it goes on, however far it had come. With "loose" it does, as in this check until
    /// 31 December: the device before then wrote into the files of the next.
    static func close() async {
        guard let now, !CommandLine.arguments.contains("loose") else { return }
        for one in ([now.icloud, now.drive] as [Keeper?]).compactMap({ $0 }) {
            let run = one.run
            one.on = false
            one.stop()
            await run?.value
        }
        Disk.queue.sync {}
    }

    /// Until it is through, or until the app is closed in the middle of it.
    func work() async {
        guard Self.cuts, !Self.over, Int.random(in: 0..<3) == 0 else { return await sync() }
        Sky.since = .now - 600
        _ = (Self.onDrive ? drive : icloud).sync()
        try? await Task.sleep(for: .microseconds(Int.random(in: 0...8000)))
        await Self.close()
    }

    /// It is closed and put away.
    private func away() {
        icloud.stop()
        if Self.vault { ended() }
        drive.stop()
        Disk.queue.sync {}
        kept = UserDefaults.standard.persistentDomain(forName: Self.domain) ?? [:]
        try? FileManager.default.removeItem(at: place)
        try! FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        for file in Self.own { try? FileManager.default.moveItem(at: file, to: place.appending(path: file.lastPathComponent)) }
        Gadget.now = nil
    }

    private var before: Data?
    private var told: URL { place.appending(path: "versions.json") }

    /// Until now an older build was used, which has all in icloud.json: either it was always older, or somebody went back to
    /// it for a while, and the file of the newer one is as it was before.
    func update(back: Bool) {
        if Gadget.now === self { away() }
        if back, let before { try? before.write(to: told) } else { try? FileManager.default.removeItem(at: told) }
    }
    func goBack() {
        if Gadget.now === self { away() }
        before = try? Data(contentsOf: told)
    }

    /// The app is deleted and installed again. If another device is in the hand, that one is put away first. With "ghost" it
    /// isn't, as in this check until 31 December: it went on asking Drive for news every 45 seconds, and wrote what it got
    /// into the files of whichever device was in the hand then. So a stroke was lost now and then.
    func wipe() {
        before = nil
        if Gadget.now !== self, !CommandLine.arguments.contains("ghost") { take() }
        away()
        try? FileManager.default.removeItem(at: place)
        kept = [:]
        take()
    }

    func sync(_ seconds: Double = 600) async {
        Sky.since = .now - seconds
        if Self.vault { await vaults() }
        if Self.sky { await (Self.onDrive ? drive : icloud).sync()?.value }
        Disk.queue.sync {}
    }

    /// Something is written in a notebook.
    func write(_ id: UUID, _ x: Double) {
        guard let page = store[id]?.pages.first else { return check(false, "\(name): no notebook to write in") }
        var ink = Disk.drawing(id, page)
        ink.strokes.append(PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<6).map { PKStrokePoint(location: CGPoint(x: x + Double($0) * 4, y: 500), timeOffset: 0, size: CGSize(width: 7, height: 7), opacity: 1, force: 1, azimuth: 0, altitude: 1) }, creationDate: .now)))
        try! Disk.write(ink.dataRepresentation(), to: Disk.ink(id, page))
        // The two ways in which the app says that something was written.
        if Int(x) % 2 == 0 { store.update(id) { $0.changed = .now + Sky.clock } } else {
            store.touch(id)
            store.settle()
        }
    }
    func strokes(_ id: UUID) -> Int { store[id].flatMap { $0.pages.first }.map { Disk.drawing(id, $0).strokes.count } ?? -1 }
    var names: [String] { store.notebooks.map(\.name).sorted() }
    /// Which strokes are in it, by where they begin.
    func marks(_ id: UUID) -> Set<Int> { Set(store[id].flatMap { $0.pages.first }.map { Disk.drawing(id, $0).strokes.compactMap { $0.path.first.map { Int($0.location.x.rounded()) } } } ?? []) }
    func ask(_ id: UUID) {
        let file = Disk.folder(id).appending(path: "chat.json"), old = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Turn].self, from: $0) } ?? []
        try! Disk.write(JSONEncoder().encode(old + [Turn(text: "Why?", answer: "Because.")]), to: file)
    }
}

/// What happened in a storm, for people.
enum Story {
    static func when(_ date: Date, _ start: Date) -> String { String(format: "%.3f", date.timeIntervalSince(start)) }
    static func short(_ all: Set<Int>) -> String { "[" + all.sorted().map(String.init).joined(separator: " ") + "]" }
    static func who(_ all: [String: Date]?, _ start: Date) -> String {
        guard let all else { return "{unsigned}" }
        return "{" + all.sorted { $0.key < $1.key }.map { "\($0.key.split(separator: " ").last ?? "-") \(when($0.value, start))" }.joined(separator: ", ") + "}"
    }
    /// A notebook as it lies in a cloud.
    static func version(_ data: Data, _ start: Date) -> String {
        guard let book = try? Export.notebook(in: data) else { return "?" }
        return when(book.changed, start) + who(book.writers, start)
    }
}

extension Try {
    func icloud() async {
        for old in ["/tmp/sky", "/tmp/sky-versions", "/tmp/devices"] { try? FileManager.default.removeItem(atPath: old) }
        if CommandLine.arguments.contains("many") { return await hunt { _ = await self.storm($0, .storm) } }
        old()
        await setups()
        await guides()
        await books()
        await clashes()
        await storms()
        check(Gadget.ghosts.isEmpty, "\(Gadget.ghosts.count) times a device wrote that had been put away: \(Gadget.ghosts.prefix(5))")
        say("icloud: \(wrong) things wrong")
    }

    /// Storms until the time is up, each other than the last, or with "same" always the same dice: the order of what the app
    /// does and the ids are still others every time. Of one that goes wrong, everything that happened is told.
    func hunt(_ storm: (UInt64) async -> Void) async {
        let first = CommandLine.arguments.compactMap { UInt64($0) }.first ?? 1, start = Date.now
        var seed = first
        while start.timeIntervalSinceNow > -390 {
            await storm(CommandLine.arguments.contains("same") ? first : seed)
            seed += 1
            Gadget.round += 1
        }
        say("hunt: \(seed - first) storms from \(first) on, \(wrong) things wrong")
    }

    /// The notebooks of a device in one line: which, changed when, what is written in it, and who has signed.
    func shelf(_ gadget: Gadget, _ start: Date) -> String {
        gadget.store.notebooks.sorted { $0.id.uuidString < $1.id.uuidString }.map { book in
            "\(book.id.uuidString.prefix(4)) \(Story.when(book.changed, start)) \(Story.short(gadget.marks(book.id)))\(Story.who(Versions.shared.signed(book)?.writers, start))"
        }.joined(separator: "; ")
    }

    private func bar(_ json: String, _ kind: TopBar.Kind = .book) -> TopBar { TopBar(Data(json.utf8), kind) }
    private func items(_ bar: TopBar) -> String { TopBar.Zone.allCases.map { $0.rawValue + ": " + bar[$0].map(\.item.rawValue).joined(separator: " ") }.joined(separator: ", ") }

    /// What an update does with a bar that was arranged before.
    private func old() {
        func row(_ items: String...) -> String { "[" + items.map { "{\"item\":\"\($0)\",\"size\":1}" }.joined(separator: ",") + "]" }
        let all = TopBar.usual[.middle].map(\.item.rawValue)
        func whole(_ middle: [String], _ right: [String], _ more: String) -> String {
            func some(_ items: [String]) -> String { "[" + items.map { "{\"item\":\"\($0)\",\"size\":1}" }.joined(separator: ",") + "]" }
            return "{\"groups\":{\"left\":\(row("home", "pages", "read")),\"middle\":\(some(middle)),\"right\":\(some(right)),\"below\":\(row("undo", "redo")),\"foot.right\":\(row("number"))}\(more)}"
        }
        let few = ["pen", "marker", "eraser", "lasso"], paper = ["photo", "template", "page", "share", "ai"], bare = ["photo", "page", "share", "ai"]
        // The first builds kept their usual bar too: whoever has that gets the new one.
        check(bar(whole(few, paper, ",\"paper\":true,\"numbers\":true")).looks(like: .usual), "the bar of the first builds stays")
        // Whatever this version keeps was set up by somebody.
        for (name, middle, right) in [("few tools", few, bare), ("few tools and the paper", few, paper), ("the paper where it was", all, paper)] {
            let one = bar(whole(middle, right, ",\"numbers\":true"))
            check(one[.middle].map(\.item.rawValue) == middle && one[.right].map(\.item.rawValue) == right, "\(name): became \(items(one))")
            let again = TopBar(one.data, .book)
            check(again.looks(like: one), "\(name): not the same after it was kept once more")
        }
        let strange = bar(whole(["pen", "hologram", "eraser"], ["photo", "ai", "teleport"], ",\"numbers\":true,\"smell\":3"))
        check(strange[.middle].map(\.item) == [.pen, .eraser] && strange[.right].map(\.item) == [.photo, .ai] && strange[.below].map(\.item) == [.undo, .redo], "buttons of a later version: became \(items(strange))")
        check(bar("nonsense").looks(like: .usual) && bar("").looks(like: .usual), "without anything it isn't the usual one")
        let first = bar("{\"groups\":{\"left\":\(row("home")),\"middle\":\(row("pen", "eraser")),\"right\":\(row("ai"))}}")
        check(first.place(of: .number)?.zone == .footRight && first[.middle].count == 2, "a very old bar: became \(items(first))")
        say("bars from before: \(wrong) things wrong")
    }

    private func setups() async {
        let pad = Gadget("pad").take(), kept = UserDefaults.standard
        var mine = TopBar.usual, few = TopBar.board
        mine.move(.pencil, to: nil)
        mine.move(.laser, to: .footRight, at: 0)
        mine.move(.zoom, to: .left, at: 1)
        mine.resize(nil, to: 1.3)
        few[.middle] = TopBar.Piece.row(.pen, .marker, .eraser, .lasso, .shape, .note, .text)
        kept.set(mine.data, forKey: TopBar.key)
        kept.set(few.data, forKey: TopBar.boardKey)
        kept.set(Data(), forKey: TopBar.canvasKey)
        kept.set(false, forKey: TopBar.solidKey)
        kept.set(0.55, forKey: TopBar.glassKey)
        Dock.kept = .left
        Themes.shared.now = .mint
        kept.set(5.0, forKey: "pen.width")
        kept.set(["112233", "445566"], forKey: "inks")
        kept.set(false, forKey: "gestures")
        kept.set("somewhere", forKey: "sheet")
        // What was chosen for the AI lies in a file of its own. Keys and permissions stay out of it.
        kept.set(true, forKey: "organize")
        kept.set(false, forKey: "reading")
        kept.set("gemini", forKey: "provider")
        kept.set("qwen", forKey: "job.naming")
        kept.set(true, forKey: "allowed.claude")
        let book = pad.store.add("Algebra", in: nil).id
        pad.write(book, 100)
        await pad.sync(5)
        check(!Sky.files.contains("Setup~iPad"), "written while the list may not be complete")
        check(Sky.files.contains { $0.hasPrefix("Notebooks~") }, "the notebook isn't in iCloud: \(Sky.files)")
        await pad.sync()
        check(Sky.files.contains("Setup~iPad"), "the setup isn't in iCloud: \(Sky.files)")
        let all = Setup.print(Setup.here)
        say("kept of the setup: \(Setup.here.keys.sorted())")
        // Opened again, nothing is sent once more.
        var date = Sky.date("Setup~iPad")
        await pad.sync()
        Gadget("other").take()
        pad.take()
        await pad.sync()
        check(Sky.date("Setup~iPad") == date, "sent again although nothing has changed")

        // Deleted and installed again.
        pad.wipe()
        check(TopBar.kept(.book).looks(like: .usual) && pad.store.notebooks.isEmpty && Themes.shared.now == .classic && kept.object(forKey: "pen.width") == nil, "not everything was deleted")
        await pad.sync(1)
        check(Setup.print(Setup.here) == all, "after it was installed again:\n\(Setup.print(Setup.here))\nand not\n\(all)")
        check(TopBar.kept(.book).looks(like: mine), "the bar became \(items(TopBar.kept(.book)))")
        check(TopBar.kept(.board).looks(like: few), "the bar of whiteboards became \(items(TopBar.kept(.board)))")
        check(TopBar.kept(.canvas).looks(like: .canvas), "the bar of canvases became \(items(TopBar.kept(.canvas)))")
        check(Themes.shared.now == .mint && Dock.kept == .left && kept.object(forKey: TopBar.solidKey) as? Bool == false && kept.object(forKey: TopBar.glassKey) as? Double == 0.55, "theme \(Themes.shared.now), tools \(Dock.kept), bar \(kept.object(forKey: TopBar.solidKey) ?? "none"), glass \(kept.object(forKey: TopBar.glassKey) ?? "none")")
        check(Pen.width(.pen) == 5 && Ink.kept(light: false) == ["112233", "445566"], "pen \(Pen.width(.pen)), colours \(Ink.kept(light: false))")
        check(kept.object(forKey: "sheet") == nil, "something came along that doesn't belong to it")
        check(pad.names == ["Algebra"] && pad.strokes(book) == 1, "notebooks \(pad.names), strokes \(pad.strokes(book))")
        check(Sky.date("Setup~iPad") == date, "sent again although it only came from there")
        check(kept.object(forKey: "organize") as? Bool == true && kept.object(forKey: "reading") as? Bool == false && kept.string(forKey: "provider") == "gemini" && kept.string(forKey: "job.naming") == "qwen", "the AI after it was installed again: \(Setup.here(Setup.aiPlace))")
        check(kept.object(forKey: "allowed.claude") == nil, "a permission came along")
        // Version 1.0 writes its file anew and knows nothing of the AI. A newer one has something in it that this one doesn't know.
        let ai = Sky.place.appending(path: "Setup~iPad-AI"), looks = Sky.place.appending(path: "Setup~iPad")
        check(!Setup.unpack(try! Data(contentsOf: looks)).keys.contains("organize"), "the AI is in the file that 1.0 writes anew")
        var more = Setup.unpack(try! Data(contentsOf: ai))
        more["tomorrow"] = "new"
        try! Setup.pack(more).write(to: ai)
        kept.set(true, forKey: "reading")
        await pad.sync()
        more = Setup.unpack(try! Data(contentsOf: ai))
        check(more["tomorrow"] as? String == "new" && more["reading"] as? Bool == true, "what a newer version had put there: \(more)")
        kept.set(false, forKey: "reading")
        await pad.sync()

        // Something was chosen before iCloud answered: it stays, and the rest comes.
        pad.wipe()
        Themes.shared.now = .purple
        kept.set(2.0, forKey: "pen.width")
        await pad.sync(1)
        check(Themes.shared.now == .purple && Pen.width(.pen) == 2 && TopBar.kept(.book).looks(like: mine), "chosen before: theme \(Themes.shared.now), pen \(Pen.width(.pen)), \(items(TopBar.kept(.book)))")
        check((Setup.unpack(try! Data(contentsOf: Sky.place.appending(path: "Setup~iPad"))))["theme"] as? String == "purple", "iCloud doesn't know the new theme")

        // A second iPad that was set up long ago keeps its own, and the two don't answer each other for ever.
        let other = Gadget("second").take()
        var theirs = TopBar.usual
        theirs.move(.brush, to: nil)
        kept.set(theirs.data, forKey: TopBar.key)
        await other.sync()
        check(TopBar.kept(.book).looks(like: theirs) && Themes.shared.now == .purple, "the second iPad: \(items(TopBar.kept(.book))), theme \(Themes.shared.now)")
        date = Sky.date("Setup~iPad")
        for _ in 0..<2 {
            pad.take()
            await pad.sync()
            check(TopBar.kept(.book).looks(like: mine), "the first iPad took over the bar of the second")
            other.take()
            await other.sync()
            check(TopBar.kept(.book).looks(like: theirs), "the second iPad took over the bar of the first")
        }
        check(Sky.date("Setup~iPad") == date, "the two iPads answer each other")

        // Put back to what is usual, it is usual again after installing.
        pad.take()
        kept.set(Data(), forKey: TopBar.key)
        await pad.sync()
        pad.wipe()
        await pad.sync(1)
        check(TopBar.kept(.book).looks(like: .usual) && TopBar.kept(.board).looks(like: few), "after Reset: \(items(TopBar.kept(.book)))")
        // Somebody emptied iCloud: it is filled again, but not in the first minute.
        for name in Sky.files { try? FileManager.default.removeItem(at: Sky.place.appending(path: name)) }
        await pad.sync(5)
        check(!Sky.files.contains("Setup~iPad"), "filled again too early")
        await pad.sync()
        check(Sky.files.contains("Setup~iPad"), "not filled again: \(Sky.files)")
        // The app is updated on an iPad that has been in iCloud for long: its setup is safe at once.
        try? FileManager.default.removeItem(at: Sky.place)
        let old = Gadget("long there").take()
        old.write(old.store.add("Old", in: nil).id, 100)
        await old.sync()
        check(!Sky.files.contains("Setup~iPad"), "a setup without anything in it")
        Gadget("another").take()
        old.take()
        kept.set(mine.data, forKey: TopBar.key)
        await old.sync(1)
        check(Sky.files.contains("Setup~iPad"), "not saved right after the update")
        old.wipe()
        await old.sync(1)
        check(TopBar.kept(.book).looks(like: mine), "after the update, deleting and installing: \(items(TopBar.kept(.book)))")
        say("setups: \(wrong) things wrong, in iCloud \(Sky.files.count) files")
    }

    /// The welcome notebook on several devices.
    private func guides() async {
        try? FileManager.default.removeItem(at: Sky.place)
        let id = Guide.id, file = "Notebooks~" + id.uuidString, grave = "Gone~Notebooks~" + id.uuidString
        func welcome(_ gadget: Gadget, online: Bool = true) async {
            Sky.on = online
            Guide.welcome()
            await gadget.sync()
            await wait(1.3)
            await gadget.sync()
            Sky.on = true
        }
        // Somebody new.
        let first = Gadget("first").take()
        await welcome(first)
        check(first.store[id] != nil && first.store.notebooks.count == 1, "no welcome notebook for somebody new: \(first.names)")
        check(first.store[id].map(Guide.fresh) == true, "it isn't fresh")
        check(Sky.files.contains(file), "it isn't in iCloud: \(Sky.files)")
        // Their second iPad.
        let second = Gadget("next").take()
        await welcome(second)
        check(second.store.notebooks.count == 1 && second.store[id].map(Guide.fresh) == true, "the second iPad has \(second.names)")
        // Written in there: it comes to the first.
        let before = second.strokes(id)
        second.write(id, 100)
        await second.sync()
        first.take()
        await first.sync()
        check(first.strokes(id) == before + 1 && first.store.notebooks.count == 1, "written on the second, the first has \(first.strokes(id)) strokes of \(before + 1), \(first.names)")
        // A third one made its own without iCloud. What was written wins.
        let third = Gadget("third").take()
        await welcome(third, online: false)
        check(third.store[id].map(Guide.fresh) == true, "none without iCloud")
        await third.sync()
        check(third.strokes(id) == before + 1 && third.store.notebooks.count == 1, "the third has \(third.strokes(id)) strokes, \(third.names)")
        // One that made its own without iCloud, and wrote in it: both stay.
        let fourth = Gadget("fourth").take()
        await welcome(fourth, online: false)
        fourth.write(id, 300)
        fourth.write(id, 320)
        await fourth.sync()
        await fourth.sync()
        check(fourth.store.notebooks.count == 2, "written on both sides without knowing of each other: \(fourth.names)")
        say("the fourth has \(fourth.store.notebooks.map { "\($0.name): \(fourth.strokes($0.id))" })")
        first.take()
        await first.sync()
        await first.sync()
        check(first.store.notebooks.count == 2, "the first sees \(first.names)")
        for book in first.store.notebooks where book.id != id { first.store.delete(.notebook(book.id)) }
        // Thrown away on one, it goes everywhere, and doesn't come again.
        first.store.delete(.notebook(id))
        await first.sync()
        check(Sky.files.contains(grave) && !Sky.files.contains(file), "deleted: \(Sky.files)")
        second.take()
        await second.sync()
        check(second.store[id] == nil && second.store.bin.contains { $0.id == id }, "still on the second")
        let fifth = Gadget("fifth").take()
        await welcome(fifth)
        check(fifth.store[id] == nil, "it comes again although it was thrown away")
        // One that made its own without iCloud hears later that it was thrown away.
        let sixth = Gadget("sixth").take()
        await welcome(sixth, online: false)
        check(sixth.store[id] != nil, "none without iCloud on the sixth")
        await sixth.sync()
        check(sixth.store[id] == nil && Sky.files.contains(grave), "the sixth keeps it, \(Sky.files)")
        // Asked for again.
        Guide.again()
        check(sixth.store[id] != nil && !sixth.store.bin.contains { $0.id == id }, "it doesn't come back from the bin")
        await sixth.sync()
        check(sixth.store[id] != nil && Sky.files.contains(file) && !Sky.files.contains(grave), "asked for again, it goes: \(sixth.names), \(Sky.files)")
        fifth.take()
        await fifth.sync()
        check(fifth.store[id] != nil, "asked for on another device, it doesn't come")
        // Somebody who has notebooks already doesn't get one.
        for name in Sky.files { try? FileManager.default.removeItem(at: Sky.place.appending(path: name)) }
        let owner = Gadget("owner").take()
        _ = owner.store.add("Mine", in: nil)
        await welcome(owner)
        check(owner.names == ["Mine"], "somebody with notebooks has \(owner.names)")
        let new = Gadget("owner's new one").take()
        await welcome(new)
        check(new.names == ["Mine"], "the new iPad of somebody with notebooks has \(new.names)")
        say("welcome notebooks: \(wrong) things wrong")
    }

    /// Notebooks on two devices.
    private func books() async {
        try? FileManager.default.removeItem(at: Sky.place)
        let one = Gadget("one").take()
        let book = one.store.add("Physics", in: nil).id
        one.write(book, 100)
        await one.sync()
        let two = Gadget("two").take()
        await two.sync()
        check(two.names == ["Physics"] && two.strokes(book) == 1, "the other has \(two.names), \(two.strokes(book)) strokes")
        two.write(book, 200)
        await two.sync()
        one.take()
        await one.sync()
        check(one.strokes(book) == 2 && one.store.notebooks.count == 1, "written on the other: \(one.strokes(book)) strokes, \(one.names)")
        // On both at once.
        one.write(book, 300)
        two.take()
        two.write(book, 400)
        two.write(book, 420)
        await two.sync()
        one.take()
        await one.sync()
        await one.sync()
        check(one.store.notebooks.count == 2, "written on both: \(one.names)")
        check(Set(one.store.notebooks.map { one.strokes($0.id) }) == [3, 4], "written on both: strokes \(one.store.notebooks.map { one.strokes($0.id) })")
        two.take()
        await two.sync()
        await two.sync()
        check(two.store.notebooks.count == 2, "the other sees \(two.names)")
        // Only a name on one side, and writing on the other.
        one.take()
        one.store.update(book) { $0.name = "Physics 2" }
        two.take()
        two.write(book, 500)
        await two.sync()
        one.take()
        await one.sync()
        check(one.store.notebooks.count == 2, "a name and writing: \(one.names)")
        // Deleted on one, and written in on the other: it lives on.
        await one.sync()
        two.take()
        await two.sync()
        two.store.delete(.notebook(book))
        await two.sync()
        one.take()
        one.write(book, 600)
        await one.sync()
        check(one.store[book] != nil, "deleted on the other, it goes although it was written in")
        // Deleted on one only.
        one.store.delete(.notebook(book))
        await one.sync()
        two.take()
        await two.sync()
        check(two.store[book] == nil, "deleted, the other still has it")
        // A file: deleted on one, put back on the other, and back again.
        let words = URL.temporaryDirectory.appending(path: "words.txt")
        try! Data("words".utf8).write(to: words)
        let file = try! two.store.put(words, into: nil)
        await two.sync()
        one.take()
        await one.sync()
        check(one.store.document(file) != nil, "a file doesn't arrive")
        one.store.delete(.document(file))
        await one.sync()
        two.take()
        await two.sync()
        check(two.store.document(file) == nil && two.store.thrownFiles.contains { $0.id == file }, "a file that was deleted isn't in the bin of the other")
        two.store.putBack(document: file)
        await two.sync()
        one.take()
        await one.sync()
        let there = try? String(contentsOf: Disk.outbox.appending(path: file).appending(path: "words.txt"), encoding: .utf8)
        check(one.store.document(file) != nil && !one.store.thrownFiles.contains { $0.id == file } && there == "words", "a file that was put back: \(there ?? "nothing")")
        say("notebooks: \(wrong) things wrong")
    }
    /// Two devices write in the same notebook without a connection, and both save. Nothing of it may get lost,
    /// whichever of them hears from the other first.
    private func clashes() async {
        let sky = Sky.place, a = URL(fileURLWithPath: "/tmp/sky-a"), b = URL(fileURLWithPath: "/tmp/sky-b")
        for later in ["one", "two"] { for first in ["one", "two"] {
            let name = "\(later) wrote last, \(first) hears first"
            for old in [sky, a, b, URL(fileURLWithPath: "/tmp/sky-versions")] { try? FileManager.default.removeItem(at: old) }
            let one = Gadget("one, " + name).take()
            let book = one.store.add("Physics", in: nil).id
            one.write(book, 100)
            await one.sync()
            let two = Gadget("two, " + name).take()
            await two.sync()
            check(two.strokes(book) == 1, "\(name): the second doesn't have it")
            for copy in [a, b] { try! FileManager.default.copyItem(at: sky, to: copy) }
            func alone(_ gadget: Gadget, _ place: URL, _ many: Int) async {
                gadget.take()
                Sky.place = place
                for x in 0..<many { gadget.write(book, 300 + Double(x) * 30) }
                await gadget.sync()
                await wait(0.05)
            }
            // The first writes one more stroke, and the second two.
            if later == "one" { await alone(two, b, 2); await alone(one, a, 1) } else { await alone(one, a, 1); await alone(two, b, 2) }
            Sky.place = sky
            Sky.meet(a, b)
            for _ in 0..<2 { for gadget in first == "one" ? [one, two] : [two, one] {
                gadget.take()
                await gadget.sync()
                await gadget.sync()
            } }
            for gadget in [one, two] {
                gadget.take()
                let all = gadget.store.notebooks.map { gadget.strokes($0.id) }.sorted()
                check(all == [2, 3], "\(name): \(gadget.name.prefix(3)) has notebooks with \(all) strokes and not with 2 and 3")
            }
        } }
        say("written without a connection: \(wrong) things wrong")
    }
    /// Several devices write, rename and ask, with and without a connection, in whatever order. In the end every
    /// stroke is still there on every device, and there is no notebook that holds only what another one has too.
    private func storms() async {
        Sky.blind = true
        var before = 0
        for seed in 1...3 { before += await storm(UInt64(seed), .old) }
        Sky.blind = false
        say("storms with the old rules: \(before) things wrong")
        let start = Date.now, old = wrong
        var many = 0
        for seed in 1...6 { (many, _) = (many + 1, await storm(UInt64(seed), .calm)) }
        for seed in 1...6 { (many, _) = (many + 1, await storm(UInt64(seed), .one)) }
        for seed in 1...30 where start.timeIntervalSinceNow > -170 { (many, _) = (many + 1, await storm(UInt64(seed), .storm)) }
        say("\(many) storms: \(wrong - old) things wrong")
        Sky.naive = true
        before = 0
        for seed in 1...4 { before += await storm(UInt64(seed), .back) }
        Sky.naive = false
        say("clocks that were set back, as it was before: \(before) things wrong")
        let mid = Date.now, so = wrong
        many = 0
        for seed in 1...8 { (many, _) = (many + 1, await storm(UInt64(seed), .alone)) }
        for seed in 1...24 where mid.timeIntervalSinceNow > -150 { (many, _) = (many + 1, await storm(UInt64(seed), .clock)) }
        say("\(many) storms with wrong clocks: \(wrong - so) things wrong")
        let same = wrong
        many = 0
        for seed in 1...8 { (many, _) = (many + 1, await storm(UInt64(seed), .quiet)) }
        for seed in 1...16 { (many, _) = (many + 1, await storm(UInt64(seed), .rough)) }
        say("\(many) storms with older builds in between: \(wrong - same) things wrong")
        Sky.clock = 0
        Sky.place = URL(fileURLWithPath: "/tmp/sky")
        Sky.online = true
    }

    /// calm: every device always has a connection, and has what is new before it writes. one: only the first one
    /// writes, the others rename and ask.
    /// In both there is no reason for a second notebook. clock and alone: as storm and one, and now and then somebody
    /// sets a clock by up to two days. back: the same, as the app was before. quiet and rough: as calm and storm, and now
    /// and then a device had an older build until now.
    private enum Weather: String { case old, calm, one, storm, back, clock, alone, quiet, rough }

    private func storm(_ seed: UInt64, _ weather: Weather) async -> Int {
        var dice = Dice(state: seed &* 7919), faults: [String] = [], copies = 0, story: [String] = []
        let start = Date.now
        Wire.clear()
        let all = (0..<(seed % 2 == 0 ? 2 : 3)).map { Gadget("\(Gadget.round) \(weather) \(seed) \($0)") }
        var online = Array(repeating: true, count: all.count), next = 1, written: Set<Int> = []
        var clocks = Array(repeating: 0.0, count: all.count)
        let askew = weather == .back || weather == .clock || weather == .alone, single = weather == .one || weather == .alone
        func turn(_ index: Int, _ work: (Gadget) -> Void = { _ in }) async {
            if weather == .quiet || weather == .rough { if dice.one(in: 4) { all[index].update(back: dice.one(in: 2)) } else if dice.one(in: 4) { all[index].goBack() } }
            await Gadget.close()
            let gadget = all[index].take()
            Wire.enter(gadget.name)
            Sky.online = online[index]
            Sky.clock = clocks[index]
            if online[index] { Wire.meet(gadget.name) }
            work(gadget)
            let before = shelf(gadget, start)
            await gadget.work()
            if online[index] { Wire.meet(gadget.name) }
            let after = shelf(gadget, start)
            story.append("\(index)\(online[index] ? "" : " alone"): \(before)\(after == before ? "" : "  =>  " + after)")
            let sky = Sky.files.filter { $0.hasPrefix("Notebooks~") }.map { name -> String in
                let url = Sky.place.appending(path: name), all = [url] + Sky.versions(url).map(\.url)
                return name.dropFirst(10).prefix(4) + " " + all.map { (try? Data(contentsOf: $0)).map { Story.version($0, start) } ?? "-" }.joined(separator: " | ")
            }
            story.append("    there: " + sky.joined(separator: "; "))
        }
        func write(_ gadget: Gadget, _ id: UUID) {
            gadget.write(id, Double(next))
            written.insert(next)
            next += 1
        }
        await turn(0) { write($0, $0.store.add("Physics", in: nil).id) }
        for index in all.indices { await turn(index) }
        for _ in 0..<50 {
            let index = Int.random(in: 0..<all.count, using: &dice)
            if weather != .calm, weather != .quiet, dice.one(in: 4) { online[index].toggle() }
            if askew, dice.one(in: 4) { clocks[index] = Double.random(in: -2...2, using: &dice) * 86_400 }
            // Opened with what is new there, or used before anything has come.
            if weather == .calm || weather == .quiet || dice.one(in: 2) { await turn(index) }
            await turn(index) { gadget in
                for _ in 0..<Int.random(in: 0...2, using: &dice) {
                    guard let book = gadget.store.notebooks.sorted(by: { $0.id.uuidString < $1.id.uuidString }).randomElement(using: &dice) else { return }
                    switch Int.random(in: 0..<6, using: &dice) {
                    case 0: gadget.store.update(book.id) { $0.name = "Name \(next)" }
                    case 1: gadget.ask(book.id)
                    default: if index == 0 || !single { write(gadget, book.id) }
                    }
                }
            }
            // Deleted and installed again, once everything of it is in iCloud.
            if online[index], dice.one(in: 20) {
                await turn(index)
                if Gadget.cuts, !all[index].icloud.whole { continue }
                Wire.forget(all[index].name)
                all[index].wipe()
                story.append("\(index) is installed anew")
            }
        }
        online = online.map { _ in true }
        Gadget.over = true
        defer { Gadget.over = false }
        for _ in 0..<4 { for index in all.indices { await turn(index) } }
        var shelves: [[UUID: Set<Int>]] = []
        for index in all.indices {
            await turn(index)
            let gadget = all[index], shelf = Dictionary(uniqueKeysWithValues: gadget.store.notebooks.map { ($0.id, gadget.marks($0.id)) })
            shelves.append(shelf)
            let lost = written.subtracting(shelf.values.reduce(into: []) { $0.formUnion($1) })
            if !lost.isEmpty { faults.append("device \(index) has lost \(lost.sorted()) of \(written.count) strokes") }
            if weather == .calm || weather == .quiet || single, shelf.count > 1 { faults.append("device \(index) has \(shelf.count) notebooks with \(shelf.values.map(\.count).sorted()) strokes") }
            copies = shelf.count { one in shelf.contains { $0.key != one.key && one.value.isSubset(of: $0.value) } }
        }
        if Set(shelves).count > 1 { faults.append("the devices don't have the same: \(shelves.map(\.count))") }
        if weather != .old, weather != .back { for fault in faults { check(false, "\(weather) \(seed): \(fault)") } }
        if weather != .old, weather != .back, !faults.isEmpty { for line in story.suffix(160) { say("  | " + line) } }
        say("\(weather) \(seed): \(all.count) devices, \(written.count) strokes, \(Wire.clashes) clashes, \(shelves[0].count) notebooks, \(copies) of them needless\(faults.isEmpty ? "" : ", \(faults.count) faults")")
        return faults.count
    }
}
