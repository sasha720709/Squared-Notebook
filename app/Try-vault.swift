import CryptoKit
import PDFKit
import PencilKit
import SwiftUI
import UIKit

/// The way to the cloud: it can be gone, or lose what is sent or what comes back. ways.py puts it into Remote.
@MainActor enum Net {
    static var online = true
    /// Every byte costs something, as over the hotspot of a phone: what may not go over such a connection doesn't.
    static var dear = false
    /// One of so many requests is lost, on the way there or on the way back.
    static var bad = 0
    static var dice = Dice(state: 1)
    static var calls: [String] = [], sent = 0, got = 0, lost = 0
    /// Something happens while the so manieth piece is on its way.
    static var then: (piece: Int, deed: () -> Void)?

    static func before(_ request: URLRequest) throws {
        guard online else { throw URLError(.notConnectedToInternet) }
        if dear, !request.allowsExpensiveNetworkAccess {
            let why: Int = URLError.NetworkUnavailableReason.expensive.rawValue
            throw URLError(.notConnectedToInternet, userInfo: [NSURLErrorNetworkUnavailableReasonKey: why])
        }
        if bad > 0, dice.one(in: bad) { lost += 1; throw URLError(.networkConnectionLost) }
        calls.append((request.httpMethod ?? "") + " " + (request.url?.path ?? ""))
        sent += request.httpBody?.count ?? 0
        if let now = then, count("PUT /app/cloud/blob") == now.piece {
            then = nil
            now.deed()
        }
    }
    static func after(_ request: URLRequest, _ data: Data) throws {
        got += data.count
        if bad > 0, dice.one(in: bad) { lost += 1; throw URLError(.networkConnectionLost) }
    }
    static func fresh() { (calls, sent, got) = ([], 0, 0) }
    static func count(_ start: String) -> Int { calls.count { $0.hasPrefix(start) } }
    static var told: String { "\(calls.count) requests, \(sent / 1000) k there, \(got / 1000) k back" }

    /// more/vault.mjs
    static func helper(_ path: String, _ ask: [String: String] = [:]) async -> [String: Any] {
        var way = URLComponents(string: "http://localhost:8799" + path)!
        way.queryItems = ask.map { .init(name: $0.key, value: $0.value) }
        guard let (data, _) = try? await URLSession.own.data(from: way.url!) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? ["said": String(decoding: data, as: UTF8.self)]
    }
}

extension Gadget {
    /// One place at a time, as the app has it.
    static var keeps = true
    func vaults() async { await Vault.shared.sync()?.value }

    /// As SquaredApp puts it together.
    func began() {
        Calls.secrets = secrets
        Account.shared.pass = secrets["account"].flatMap { try? JSONDecoder().decode(Account.Pass.self, from: Data($0.utf8)) }
        let cloud = Cloud(store), reading = Reading(store)
        Remote.shared.begin(store, cloud, reading)
        Remote.shared.on = UserDefaults.standard.bool(forKey: "remote")
        Vault.shared.begin(store, cloud, reading)
        Vault.shared.fetched = { reading.load() }
        let places: [Keeping.Place: any Kept] = [.icloud: icloud, .drive: drive, .cloud: Vault.shared]
        for one in [icloud!, drive!] as [Keeper] { one.fetched = { reading.load(); Vault.shared.later() } }
        // With both on at once, neither is switched off when the other has everything.
        if Self.keeps { Keeping.shared.begin(places) } else { Vault.shared.arrived = {} }
    }

    func ended() {
        Vault.shared.stop()
        Gadget.held = nil
        secrets = Calls.secrets
        Remote.shared.hangUp()
        (Remote.shared.on, Remote.shared.linked) = (false, false)
        Calls.secrets = [:]
        Account.shared.pass = nil
    }

    func signIn(_ sub: String, _ way: Account.Way = .apple) async {
        let nonce = UUID().uuidString, hash = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        guard let token = await Net.helper("/token", ["by": way.rawValue, "sub": sub, "nonce": hash])["token"] as? String else { return check(false, "\(name): no token") }
        await Account.shared.enter(way, token, nonce, way == .apple ? sub : nil)
    }

    /// Until there is nothing more to do, or it doesn't get any further.
    func settle(_ rounds: Int = 4) async {
        for _ in 0..<rounds where !Vault.shared.whole { await sync() }
    }

    /// Everything that a person would miss.
    var all: [String: String] {
        var all: [String: String] = [:]
        func sum(_ data: Data?) -> String { data.map { SHA256.hash(data: $0).prefix(4).map { String(format: "%02x", $0) }.joined() + " \($0.count)" } ?? "none" }
        for book in store.notebooks {
            all["book " + book.name] = "\(book.pages.count) pages in \(store.pathName(book.folder)), \(sum(try? Versions.plain(Versions.bare(book))))"
            for file in ((try? FileManager.default.contentsOfDirectory(atPath: Disk.folder(book.id).path)) ?? []).sorted() where !file.hasPrefix(".") && file != "notebook.json" { all["\(book.name)/\(file.prefix(12))\(file.suffix(6))"] = sum(try? Data(contentsOf: Disk.folder(book.id).appending(path: file))) }
        }
        for folder in store.folders { all["folder " + store.pathName(folder.id)] = Versions.print(folder).suffix(30).description }
        for one in store.documents {
            let place = Disk.outbox.appending(path: one.id), file = (try? FileManager.default.contentsOfDirectory(atPath: place.path))?.first
            all["file " + one.name] = "in \(store.pathName(one.folder)), \(file ?? "nothing") \(sum(file.flatMap { try? Data(contentsOf: place.appending(path: $0)) }))"
        }
        return all
    }
}

@MainActor private var looks: [UIImage] = []
/// The page begins with the sign-in open. ways.py puts it there.
@MainActor var doors = false

extension Try {
    func vault() async {
        for old in ["/tmp/sky", "/tmp/sky-versions", "/tmp/devices"] { try? FileManager.default.removeItem(atPath: old) }
        (Gadget.vault, Gadget.sky, Sky.on) = (true, false, false)
        UserDefaults.standard.set(true, forKey: "welcomed")
        First.shared.done()
        open()
        for _ in 0..<600 where !FileManager.default.fileExists(atPath: "/tmp/vault/up") { await wait(0.2) }
        guard FileManager.default.fileExists(atPath: "/tmp/vault/up") else { return check(false, "the cloud isn't there") }
        if CommandLine.arguments.contains("doors") {
            await entrance()
            _ = await Net.helper("/end")
            return
        }
        if CommandLine.arguments.contains("pocket") {
            await pocket()
            say("vault pocket: \(wrong) things wrong")
            if wrong > 0 { say("the cloud said: \((await Net.helper("/log")["said"] as? String ?? "").suffix(700))") }
            _ = await Net.helper("/end")
            return
        }
        if CommandLine.arguments.contains("pays") {
            await pays()
            say("vault: \(wrong) things wrong")
            if wrong > 0 { say("the cloud said: \((await Net.helper("/log")["said"] as? String ?? "").suffix(700))") }
            _ = await Net.helper("/end")
            return
        }
        await whole()
        // The first part alone, a minute: without the ways between the places and the storms.
        if CommandLine.arguments.contains("short") {
            say("vault: \(wrong) things wrong")
            _ = await Net.helper("/end")
            return
        }
        await moves()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        shots.append(("places", UIGraphicsImageRenderer(size: CGSize(width: 2200, height: 1540), format: format).image { _ in
            for (index, one) in looks.enumerated() { one.draw(at: CGPoint(x: index % 4 * 550, y: index / 4 * 770)) }
        }))
        high = true
        await tempests()
        say("vault: \(wrong) things wrong")
        if wrong > 0 { say("the cloud said: \((await Net.helper("/log")["said"] as? String ?? "").suffix(700))") }
        _ = await Net.helper("/end")
    }

    /// The handwriting in a form that anybody can read, and back.
    private func open() {
        var dice = Dice(state: 5)
        func stroke(_ kind: PKInk.InkType, _ color: UIColor, _ many: Int, mask: Bool = false, moved: Bool = false) -> PKStroke {
            var at = CGPoint(x: Double.random(in: 100...700, using: &dice), y: Double.random(in: 100...900, using: &dice))
            let points = (0..<many).map { step -> PKStrokePoint in
                at.x += Double.random(in: -3...6, using: &dice)
                at.y += Double.random(in: -5...5, using: &dice)
                return PKStrokePoint(location: at, timeOffset: Double(step) * 0.008, size: CGSize(width: Double.random(in: 2...6, using: &dice), height: 3), opacity: 1, force: Double.random(in: 0...3, using: &dice), azimuth: 1.1, altitude: 0.8)
            }
            return PKStroke(ink: PKInk(kind, color: color), path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSince1970: 1_790_000_000)),
                            transform: moved ? CGAffineTransform(rotationAngle: 0.2).translatedBy(x: 20, y: -10) : .identity, mask: mask ? UIBezierPath(ovalIn: CGRect(x: at.x - 40, y: at.y - 40, width: 60, height: 60)) : nil)
        }
        let kinds: [PKInk.InkType] = [.pen, .pencil, .marker, .monoline, .fountainPen, .watercolor, .crayon]
        let drawing = PKDrawing(strokes: kinds.enumerated().flatMap { index, kind in (0..<12).map { stroke(kind, UIColor(hue: Double(index) / 7, saturation: 0.8, brightness: 0.7, alpha: kind == .marker ? 0.5 : 1), 60, mask: $0 == 3, moved: $0 == 4) } })
        guard let data = try? JSONEncoder().encode(Strokes(drawing)), let back = try? JSONDecoder().decode(Strokes.self, from: data).drawing else { return check(false, "the open form can't be read") }
        check(back.strokes.count == drawing.strokes.count, "\(back.strokes.count) of \(drawing.strokes.count) strokes")
        var far = 0.0, thick = 0.0
        for (one, two) in zip(drawing.strokes, back.strokes) {
            check(one.ink.inkType == two.ink.inkType && one.path.count == two.path.count && (one.mask == nil) == (two.mask == nil) && one.transform.b == two.transform.b, "a \(one.ink.inkType.rawValue) became a \(two.ink.inkType.rawValue) with \(two.path.count) of \(one.path.count) points")
            for (a, b) in zip(one.path, two.path) { (far, thick) = (max(far, hypot(a.location.x - b.location.x, a.location.y - b.location.y)), max(thick, abs(a.size.width - b.size.width), abs(a.force - b.force))) }
        }
        check(far < 0.02 && thick < 0.02, "points moved by \(far), sizes by \(thick)")
        let box = CGRect(x: 0, y: 0, width: 840, height: 1188), was = drawing.image(from: box, scale: 0.5), now = back.image(from: box, scale: 0.5)
        func bytes(_ image: UIImage) -> [UInt8] {
            let wide = 420, high = 594
            var all = [UInt8](repeating: 255, count: wide * high * 4)
            let context = CGContext(data: &all, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: wide, height: high))
            return all
        }
        let differ = zip(bytes(was), bytes(now)).count { abs(Int($0) - Int($1)) > 40 }
        check(differ < 1500, "it looks different in \(differ) places")
        say("the open form: \(data.count / 1000) k as text and \(((try? (data as NSData).compressed(using: .zlib).length) ?? 0) / 1000) k packed for \(drawing.dataRepresentation().count / 1000) k, \(differ) colours differ")
    }

    private func differ(_ one: [String: String], _ two: [String: String]) -> String {
        Set(one.keys).union(two.keys).sorted().filter { one[$0] != two[$0] }.prefix(8).map { "\($0): \(one[$0] ?? "nothing") / \(two[$0] ?? "nothing")" }.joined(separator: "; ")
    }

    /// One library with everything in it goes there, to another device, and comes back after the app was deleted.
    private func whole() async {
        let vault = Vault.shared, one = Gadget("one").take()
        var store = one.store!
        let physics = store.addFolder("Physics", in: nil), optics = store.addFolder("Optics", in: physics.id)
        let waves = make(25, down: true, into: store), small = store.add("Small", in: physics.id).id
        store.update(waves) { ($0.name, $0.folder) = ("Waves", optics.id) }
        one.write(small, 100)
        one.ask(waves)
        var texts: [String: PageText] = [:]
        for (index, page) in store[waves]!.pages.enumerated() { texts[page.uuidString] = PageText(ink: "x", about: "Waves, part \(index + 1) | wave", text: "A wave on page \(index + 1).") }
        try! Disk.write(JSONEncoder().encode(texts), to: Disk.folder(waves).appending(path: "pages.json"))
        // A PDF with writing on it, and one that is only a file. A large file that goes in two parts.
        let paper = URL.temporaryDirectory.appending(path: "Slides.pdf"), book = URL.temporaryDirectory.appending(path: "Book.pdf"), large = URL.temporaryDirectory.appending(path: "Large.txt")
        let made: Data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 500, height: 700)).pdfData { (context: UIGraphicsPDFRendererContext) in
            for page in 1...3 {
                context.beginPage()
                let words = NSString(string: "Slide number \(page)")
                words.draw(at: CGPoint(x: 60, y: 80), withAttributes: [.font: UIFont.systemFont(ofSize: 30)])
            }
        }
        try! made.write(to: paper)
        try! made.write(to: book)
        var letters = Data(count: 20_000_000)
        letters.withUnsafeMutableBytes { all in
            for at in 0..<all.count {
                let letter: Int = (at &* 7 &+ at / 1000) % 26
                all[at] = UInt8(97 + letter)
            }
        }
        try! letters.write(to: large)
        do {
            let slides = try await store.importPages(paper, in: physics.id)
            try! Disk.write(grid.dataRepresentation(), to: Disk.ink(slides.id, slides.pages[1]))
            store.touch(slides.id)
            store.settle()
            try store.take([book, large], into: optics.id)
        } catch { check(false, "it can't be brought in: \(error)") }
        await wait(0.5)
        // Opened again, it knows what the pages say.
        store = one.take().store
        await one.signIn("first")
        check(vault.on, "not signed in: \(Account.shared.trouble ?? "")")
        Net.fresh()
        let begun = Date.now
        await one.settle()
        check(vault.whole, "not everything is there: \(vault.trouble ?? "no trouble"), coming \(vault.coming), full \(vault.full), waits \(vault.waits)")
        say("everything there after \(short(-begun.timeIntervalSinceNow)) s: \(Net.told)")
        Net.fresh()
        await one.sync()
        check(Net.calls.count == 1, "nothing is new, and it asks for \(Net.calls)")
        let mine = one.all

        let two = Gadget("two").take()
        two.store.add("Own", in: nil)
        two.write(two.store.notebooks[0].id, 100)
        await two.signIn("first", .apple)
        Net.fresh()
        await two.settle()
        var theirs = two.all
        for key in theirs.keys where key.contains("Own") { theirs[key] = nil }
        check(mine == theirs, "on the second device: \(differ(mine, theirs))")
        check(vault.whole, "the second device isn't done: \(vault.trouble ?? "no trouble")")
        say("on the second device: \(Net.told)")
        // One stroke: how much is sent for it?
        two.write(waves, 333)
        Net.fresh()
        await two.sync()
        check(Net.count("PUT /app/cloud/blob") == 1, "one stroke: \(Net.calls)")
        say("one stroke there: \(Net.told)")
        one.take()
        Net.fresh()
        await one.settle()
        check(one.marks(waves).contains(333), "the stroke of the other isn't here")
        check(one.names.contains("Own"), "the notebook of the other isn't here: \(one.names)")
        check(Net.count("GET /app/cloud/blob") <= 2, "one stroke and one notebook: \(Net.calls)")
        say("and here: \(Net.told)")

        // Moved, renamed, deleted, taken back.
        one.store.update(folder: optics.id) { $0.name = "Light" }
        one.store.delete(.notebook(small))
        await one.sync()
        two.take()
        await two.sync()
        check(two.store.folder(optics.id)?.name == "Light", "the folder is called \(two.store.folder(optics.id)?.name ?? "nothing")")
        check(two.store[small] == nil && two.store.bin.contains { $0.id == small }, "deleted there, and not in the bin here")
        two.store.putBack(small)
        await two.sync()
        one.take()
        await one.sync()
        check(one.store[small] != nil && one.strokes(small) == 1, "taken back there, and not here: \(one.names)")
        one.store.delete(.folder(optics.id))
        await one.sync()
        two.take()
        await two.sync()
        check(two.store.folder(optics.id) == nil && two.store[waves] == nil && two.store.documents.isEmpty, "a folder with everything in it: still \(two.names), \(two.store.documents.map(\.name))")
        check(two.store.thrownFiles.count == 2 && one.store.thrownFiles.count == 2, "files in the trash: \(one.store.thrownFiles.count) here, \(two.store.thrownFiles.count) there")
        one.take()
        one.store.putBack(waves)
        let file = one.store.thrownFiles[0].id
        one.store.putBack(document: file)
        await one.sync()
        two.take()
        await two.sync()
        check(two.store.document(file) != nil && !two.store.thrownFiles.contains { $0.id == file } && (try? FileManager.default.contentsOfDirectory(atPath: Disk.outbox.appending(path: file).path))?.count == 1, "a file that was put back isn't on the other device")
        one.take()
        await one.sync()
        check(one.store.document(file) != nil, "a file that was put back is gone again")

        // The app is deleted and installed again. Nobody has to sign in.
        UserDefaults.standard.set(true, forKey: "organize")
        UserDefaults.standard.set("gemini", forKey: "provider")
        await one.sync()
        let before = one.all
        one.wipe()
        check(vault.on && one.store.notebooks.isEmpty, "after installing it again: signed in \(vault.on), \(one.names)")
        Net.fresh()
        await one.settle()
        check(before == one.all, "after installing it again: \(differ(before, one.all))")
        check(UserDefaults.standard.bool(forKey: "organize") && UserDefaults.standard.string(forKey: "provider") == "gemini", "the AI after installing it again: \(Setup.here(Setup.aiPlace))")
        say("installed again: \(Net.told)")

        await claude(one, waves, small)

        // Signed out: it stays, and what is written then doesn't go anywhere. Signed in again, it does.
        one.take()
        Account.shared.signOut()
        let kept = one.names
        one.write(small, 777)
        await wait(0.2)
        check(!vault.on && one.names == kept && vault.sync() == nil, "signed out, and \(one.names)")
        await one.signIn("first")
        await one.settle()
        two.take()
        await two.settle()
        check(two.marks(small).contains(777), "written while signed out: \(two.marks(small))")
        check(two.names == one.takeNames(), "after signing in again: \(two.names)")
        // Another way into the same account.
        one.take()
        await one.signIn("g-first", .google)
        check(Account.shared.ways.contains(.google) && Account.shared.trouble == nil, "no second way: \(Account.shared.trouble ?? "")")
        let three = Gadget("three").take()
        await three.signIn("g-first", .google)
        await three.settle()
        check(three.names == one.takeNames(), "in through Google: \(three.names)")
        // The account is deleted: what is on the devices stays.
        one.take()
        let last = one.names
        Net.online = false
        await Account.shared.delete()
        check(vault.on && Account.shared.trouble != nil, "deleting the account without a connection looks done")
        Net.online = true
        await Account.shared.delete()
        check(!vault.on && one.names == last, "deleted: \(vault.on), \(one.names)")
        two.take()
        await two.sync()
        check(!vault.on && two.names == last, "deleted on another device: signed in \(vault.on), \(two.names)")
        say("whole: \(wrong) things wrong")
    }

    /// From the user's iCloud into our cloud and back, and what a second device hears of it.
    private func moves() async {
        let keeping = Keeping.shared, kept = Sky.place
        (Gadget.sky, Sky.on, Sky.place) = (true, true, URL(fileURLWithPath: "/tmp/sky-moves"))
        try? FileManager.default.removeItem(at: Sky.place)
        defer { (Gadget.sky, Sky.on, Sky.place) = (false, false, kept) }
        var files: String { Sky.files.map { String($0.prefix(13)) }.joined(separator: " ") }
        let a = Gadget("mover a").take(), book = a.store.add("Physics", in: nil).id
        a.write(book, 100)
        for _ in 0..<2 { await a.sync() }
        check(keeping.now == .icloud && a.icloud.whole, "it doesn't begin in iCloud: \(keeping.now)")
        let b = Gadget("mover b").take()
        await b.sync()
        await look(b, KeepingPage())
        doors = true
        await look(b, KeepingPage())
        await look(b, KeepingPage(), "de", dark: true)
        doors = false
        check(b.strokes(book) == 1 && keeping.moved == nil, "the second has \(b.names), moved \(keeping.moved?.rawValue ?? "no")")
        a.take()
        await a.signIn("mover")
        check(keeping.now == .cloud && a.icloud.on == (keeping.before == .icloud), "signed in, and it is \(keeping.now), before \(keeping.before?.rawValue ?? "nothing")")
        await look(a, KeepingPage())
        for _ in 0..<3 { await a.sync() }
        await wait(0.3)
        check(Vault.shared.whole && !a.icloud.on && keeping.before == nil, "iCloud stays on: \(a.icloud.on), \(Vault.shared.trouble ?? "no trouble")")
        check(Sky.files.contains("Moved~Place"), "no word for the others: \(files)")
        await look(a, KeepingPage())
        await look(a, KeepingPage(), "he")
        await look(a, AccountPage())
        let many = Sky.files.count
        a.write(book, 201)
        await a.sync()
        check(Sky.files.count == many, "it still saves to iCloud")
        // The other one is told, writes, and comes along.
        b.take()
        await b.sync()
        check(keeping.moved == .cloud, "the second doesn't hear of it")
        await look(b, KeepingPage())
        b.write(book, 303)
        await b.signIn("mover")
        for _ in 0..<3 { await b.sync() }
        check(!b.icloud.on && keeping.now == .cloud, "the second stays in iCloud")
        a.take()
        await a.sync()
        let both = a.store.notebooks.reduce(into: Set<Int>()) { $0.formUnion(a.marks($1.id)) }
        check(both == [100, 201, 303], "after both have moved there is \(both)")
        // Signed out, and in again.
        Account.shared.signOut()
        for _ in 0..<2 { await a.sync() }
        check(keeping.now == .icloud && a.icloud.on && a.icloud.whole, "signed out, and it is \(keeping.now)")
        await a.sync()
        check(!Sky.files.contains("Moved~Place") && keeping.moved == nil, "its own word stays: \(files)")
        await a.signIn("mover")
        for _ in 0..<3 { await a.sync() }
        check(keeping.now == .cloud && !a.icloud.on, "in again, and it is \(keeping.now)")
        // Installed again.
        a.wipe()
        check(keeping.now == .cloud && !a.icloud.on, "installed again, and it is \(keeping.now), iCloud \(a.icloud.on)")
        await a.settle()
        check(a.store[book] != nil, "installed again, and it has \(a.names)")
        // Back into iCloud by hand.
        keeping.choose(.icloud, decided: true)
        check(Vault.shared.on && a.icloud.on, "our cloud is off before iCloud has everything")
        for _ in 0..<3 { await a.sync() }
        check(!Vault.shared.on && keeping.now == .icloud && keeping.before == nil && Account.shared.pass == nil, "back in iCloud, and our cloud is still on: \(keeping.before?.rawValue ?? "nothing")")
        // Somebody who wants no cloud at all.
        keeping.choose(.device)
        await a.signIn("mover")
        for _ in 0..<2 { await a.sync() }
        Account.shared.signOut()
        check(keeping.now == .device && !a.icloud.on, "without any, and it is \(keeping.now)")
        say("from one place to another: \(wrong) things wrong")
    }

    /// The pages in the settings as they are at this moment.
    private func look(_ one: Gadget, _ page: some View, _ language: String = "en", dark: Bool = false, _ size: CGSize = CGSize(width: 540, height: 760)) async {
        let host = UIHostingController(rootView: NavigationStack { page }.environment(one.store).environment(Cloud(one.store)).environment(one.icloud).environment(Reading(one.store))
            .environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, language == "he" ? .rightToLeft : .leftToRight))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = size.width < 500 ? .compact : .regular
        addChild(host)
        host.view.frame = CGRect(origin: .zero, size: size)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        await wait(1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = doors ? 2 : 1
        looks.append(UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) })
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }

    private func make(_ count: Int, down: Bool, into store: Store) -> UUID {
        let book = store.add("Try", in: nil).id, pages = (0..<count).map { _ in UUID() }
        store.update(book) { ($0.pages, $0.down) = (pages, down ? true : nil) }
        for (index, page) in pages.enumerated() where index != 7 { try! Disk.write(PKDrawing(strokes: Array(grid.strokes.prefix(20 + index))).dataRepresentation(), to: Disk.ink(book, page)) }
        return book
    }

    /// Over the hotspot of a phone, while the pictures of all pages are missing: what is written in a long notebook goes at once
    /// and by itself, nothing says that it waits, and with Wi-Fi the pictures follow.
    private func dear(_ one: Gadget, _ waves: UUID, _ pictures: Int, _ otherWay: () async -> Void) async {
        let vault = Vault.shared
        Net.dear = true
        await otherWay()
        one.write(waves, 555)
        await one.sync()
        func went() -> Int { Net.calls.count { $0.hasPrefix("PUT /app/cloud/thing") && $0.hasSuffix(waves.uuidString) } }
        let state = "waits \(vault.waits), whole \(vault.whole), \(vault.trouble ?? "no trouble")"
        say("over a hotspot: \(Net.told), sent \(went()) times, \(state)")
        check(went() == 1 && Net.count("PUT /app/cloud/blob") == 1, "written over a hotspot: \(Net.calls)")
        check(Net.sent < pictures / 4, "written over a hotspot: \(Net.sent) bytes")
        check(!vault.waits && vault.whole && vault.trouble == nil, "all that was written is there, and it says: \(state)")
        // So does a long PDF, without a look at its pages.
        let long = URL.temporaryDirectory.appending(path: "Long.pdf")
        let made: Data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 500, height: 700)).pdfData { (context: UIGraphicsPDFRendererContext) in
            for leaf in 1...26 {
                context.beginPage()
                let words = NSString(string: "Leaf \(leaf)")
                words.draw(at: CGPoint(x: 60, y: 80), withAttributes: [.font: UIFont.systemFont(ofSize: 30)])
            }
        }
        try! made.write(to: long)
        do { try one.store.take([long], into: nil) } catch { check(false, "it can't be brought in: \(error)") }
        await wait(0.5)
        Net.fresh()
        await one.sync()
        let after = "waits \(vault.waits), whole \(vault.whole), \(vault.trouble ?? "no trouble")"
        say("a long PDF over a hotspot: \(Net.told), \(after)")
        check(Net.count("PUT /app/cloud/thing") == 1 && Net.count("PUT /app/cloud/blob") == 1, "a long PDF over a hotspot: \(Net.calls)")
        check(!vault.waits && vault.whole && vault.trouble == nil, "the long PDF is there, and it says: \(after)")
        Net.fresh()
        await one.sync()
        check(Net.count("PUT") == 0, "pictures go over a hotspot: \(Net.calls)")
        Net.dear = false
        await one.sync()
        say("with Wi-Fi again: \(Net.told)")
        check(Net.sent > pictures * 6 / 10 && Net.sent < pictures * 2, "with Wi-Fi again: \(Net.sent) bytes instead of about \(pictures) and a little more")
        Net.fresh()
        await one.sync()
        check(Net.count("PUT") == 0, "the pictures are sent again and again after the hotspot: \(Net.calls)")
    }

    /// The app is closed, and Claude reads what is in the cloud.
    private func claude(_ one: Gadget, _ waves: UUID, _ small: UUID) async {
        let vault = Vault.shared, remote = Remote.shared
        remote.turn(true)
        await remote.newCode()
        guard let code = remote.code else { return check(false, "no code: \(remote.trouble ?? "")") }
        let status = await Net.helper("/connect", ["code": code])["status"] as? Int
        check(status == 200, "Claude can't connect: \(status ?? 0)")
        for _ in 0..<50 where !vault.linked { await wait(0.1) }
        check(vault.linked, "the app doesn't know that Claude is connected")
        // Once Claude is connected the app makes the pictures by itself. Then there is nothing more to send.
        await one.sync()
        await one.sync()
        Net.fresh()
        await one.sync()
        check(Net.count("PUT") == 0, "the pictures are sent again and again: \(Net.calls)")
        // A version of the app that draws pages in another way makes their pictures once more, and nothing else.
        func otherWay() async {
            Vault.drawn += 1
            one.take()
            remote.arrive()
            for _ in 0..<50 where !remote.linked { await wait(0.1) }
            Net.fresh()
        }
        if Vault.drawn > 0 {
            await otherWay()
            await one.sync()
            await one.sync()
            let pictures = Net.sent, pieces = Net.count("PUT /app/cloud/blob")
            say("the pictures for Claude: \(Net.told), \(pieces) pieces, \(vault.trouble ?? "no trouble")")
            check(pieces > 3, "drawn in another way, and only \(pieces) pieces are sent")
            Net.fresh()
            await one.sync()
            check(Net.count("PUT") == 0, "the pictures are sent again and again after the other way: \(Net.calls)")
            // What is written while they are made goes before the rest of them.
            await otherWay()
            var begun = 0
            Net.then = (3, {
                begun = Net.calls.count
                one.write(small, 444)
                _ = vault.sync()
            })
            await one.sync()
            await one.sync()
            let after = Net.calls.dropFirst(begun).filter { $0.hasPrefix("PUT /app/cloud/thing") }
            let place = after.firstIndex { $0.hasSuffix(small.uuidString) } ?? -1
            say("once more, and written meanwhile: \(Net.told), it is number \(place + 1) of \(after.count) that went after it, \(vault.trouble ?? "no trouble")")
            check(Net.then == nil && (0...1).contains(place) && place < after.count - 1, "what was written waits for the pictures: \(after)")
            check(Net.sent > pictures * 6 / 10 && Net.sent < pictures * 13 / 10, "drawn in another way: \(Net.sent) bytes instead of about \(pictures)")
            await dear(one, waves, pictures, otherWay)
        }
        // The app is closed. The iPad keeps what it has.
        Calls.away = true
        remote.leave()
        await wait(1)
        Calls.away = false
        Gadget("nobody").take()
        func ask(_ name: String, _ args: String = "{}") async -> (said: String, shots: [String]) {
            let answer = await Net.helper("/call", ["name": name, "args": args]), said = answer["said"] as? String ?? "nothing", shots = answer["shots"] as? [String] ?? []
            check(answer["failed"] as? Bool == false, "\(name) \(args) fails: \(said.prefix(300))")
            say("  Claude \(name): \(said.replacing("\n", with: " / ").prefix(260)), \(shots.count) pictures")
            return (said, shots)
        }
        let list = await ask("list_library").said
        check(list.contains("“Waves”") && list.contains("“Slides”"), "not everything is in the list")
        let tag = list.split(separator: "\n").first { $0.contains("“Waves”") }?.firstMatch(of: /\[(\w+)\]/)?.output.1 ?? ""
        let read = await ask("read_pages", "{\"item\":\"\(tag)\",\"from\":3,\"to\":4}").said
        check(read.contains("A wave on page 3."), "it doesn't read the page")
        let look = await ask("look_at_page", "{\"item\":\"\(tag)\",\"page\":3}").shots
        check(look.first.flatMap { Data(base64Encoded: $0) }.flatMap(UIImage.init) != nil, "it doesn't see the page")
        if let picture = look.first.flatMap({ Data(base64Encoded: $0) }).flatMap(UIImage.init) { shots.append(("claude sees page 3", picture)) }
        check(await ask("find_in_notebooks", "{\"words\":\"page 21\"}").said.contains("Waves"), "it isn't found")
        // Installed again: nobody has to switch it on once more.
        func comes(_ on: Bool, _ what: String) async {
            remote.arrive()
            for _ in 0..<(on ? 50 : 10) where !(on && remote.linked) { await wait(0.1) }
            check(remote.on == on && remote.linked == on, "\(what): on \(remote.on), connected \(remote.linked)")
        }
        one.take()
        one.wipe()
        await comes(true, "Claude after installing again")
        // A new iPad: the settings came along from a backup, but not who is signed in. Signing in must not end it for the others.
        let new = Gadget("from a backup").take()
        UserDefaults.standard.set(true, forKey: "remote")
        remote.on = true
        await comes(false, "Claude on a new iPad before signing in")
        await new.signIn("first")
        await comes(true, "Claude on a new iPad after signing in")
        // Signed out and in again.
        Account.shared.signOut()
        await comes(false, "Claude after signing out")
        await new.signIn("first")
        await comes(true, "Claude after signing in again")
        // Switched off by hand, it stays off, also for the first one.
        Net.online = false
        remote.turn(false)
        await wait(0.5)
        check(UserDefaults.standard.bool(forKey: "remote.leaving"), "switched off without a connection, and the cloud will never know")
        Net.online = true
        await comes(false, "Claude after switching it off")
        for _ in 0..<50 where UserDefaults.standard.bool(forKey: "remote.leaving") { await wait(0.1) }
        check(!UserDefaults.standard.bool(forKey: "remote.leaving"), "the cloud still doesn't know that Claude has to go")
        one.take()
        await wait(0.5)
        one.wipe()
        await comes(false, "Claude after switching it off elsewhere and installing again")
        await one.settle()
    }

    /// "vault doors": only pictures of the page where one signs in, on an iPhone and an iPad.
    private func entrance() async {
        let one = Gadget("one").take(), phone = CGSize(width: 390, height: 720)
        doors = true
        await look(one, KeepingPage(), "en", phone)
        await look(one, KeepingPage(), "he", dark: true, phone)
        await look(one, KeepingPage(), "de")
        // The same row without any distance: does the list cut it here too?
        await look(one, Sheeted { Section { Color.black.frame(height: 102).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) } }, "en", CGSize(width: 390, height: 300))
        doors = false
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        shots.append(("doors", UIGraphicsImageRenderer(size: CGSize(width: 1740, height: 770), format: format).image { _ in
            var x = 0.0
            for one in looks { one.draw(at: CGPoint(x: x, y: 0)); x += one.size.width + 10 }
        }))
        high = true
        say("doors: drawn")
    }

    // MARK: An iPad and an iPhone

    /// "vault pocket": Claude is connected on the iPad, and the iPhone comes into the same account. What is added there has to be
    /// there for Claude too, and what Claude was asked for is done by whichever is opened first.
    private func pocket() async {
        let remote = Remote.shared, vault = Vault.shared
        func ask(_ name: String, _ args: String = "{}", fails: Bool = false) async -> (said: String, shots: [String]) {
            let answer = await Net.helper("/call", ["name": name, "args": args]), said = answer["said"] as? String ?? "nothing", shots = answer["shots"] as? [String] ?? []
            check(answer["failed"] as? Bool == fails, "\(name) \(args) \(fails ? "works" : "fails"): \(said.prefix(300))")
            say("  Claude \(name): \(said.replacing("\n", with: " / ").prefix(300)), \(shots.count) pictures")
            return (said, shots)
        }
        func tag(_ list: String, _ name: String) -> String { String(list.split(separator: "\n").first { $0.contains("“\(name)") }?.firstMatch(of: /\[(\w+)\]/)?.output.1 ?? "") }
        /// As SquaredApp does it: both at once.
        func opened(_ one: Gadget, phone: Bool) {
            Phone.here = phone
            one.take()
            Calls.away = false
            Keeping.shared.sync()
            remote.arrive()
        }
        func left() async {
            Calls.away = true
            Keeping.shared.finish()
            remote.leave()
            await wait(2.5)
        }
        let pad = Gadget("pad").take(), phone = Gadget("phone")
        let physics = pad.store.addFolder("Physics", in: nil), waves = make(3, down: true, into: pad.store)
        pad.store.update(waves) { ($0.name, $0.folder, $0.seen) = ("Waves", physics.id, .now) }
        await pad.signIn("pocket")
        remote.turn(true)
        await remote.newCode()
        let status = await Net.helper("/connect", ["code": remote.code ?? ""])["status"] as? Int
        check(status == 200, "Claude can't connect: \(status ?? 0), \(remote.trouble ?? "")")
        for _ in 0..<50 where !remote.linked { await wait(0.1) }
        await pad.settle()
        await left()

        // The iPhone: nobody has to switch it on there.
        opened(phone, phone: true)
        check(!remote.on, "it is on before anybody signed in")
        await phone.signIn("pocket")
        for _ in 0..<80 where !(remote.on && remote.linked) { await wait(0.1) }
        check(remote.on && remote.linked, "the iPhone doesn't join: on \(remote.on), connected \(remote.linked)")
        await phone.settle()
        check(phone.store[waves] != nil, "the notebook isn't on the iPhone: \(phone.names)")

        // Something is added there.
        let sheet = URL.temporaryDirectory.appending(path: "Sheet.pdf"), scan = URL.temporaryDirectory.appending(path: "Scan.pdf")
        for (file, words) in [(sheet, "Exercise about pendulums"), (scan, "Notes about springs")] {
            try! UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 500, height: 700)).pdfData { context in
                context.beginPage()
                NSString(string: words).draw(at: CGPoint(x: 60, y: 80), withAttributes: [.font: UIFont.systemFont(ofSize: 30)])
            }.write(to: file)
        }
        do {
            try phone.store.take([sheet], into: physics.id)
            _ = try await phone.store.importPages(scan, in: nil)
        } catch { check(false, "it can't be brought in: \(error)") }
        let live = await ask("list_library").said
        check(live.contains("Sheet.pdf") && live.contains("“Scan”"), "Claude doesn't see it while the iPhone is open")
        await left()
        await wait(3)
        Gadget("nobody").take()

        // Both are closed.
        let list = await ask("list_library").said
        check(list.contains("Sheet.pdf") && list.contains("“Scan”") && list.contains("“Waves”"), "what was added on the iPhone isn't in the list")
        for (name, words) in [("Sheet.pdf", "pendulums"), ("Scan", "springs")] {
            check(await ask("read_pages", "{\"item\":\"\(tag(list, name))\"}").said.contains(words), "\(name) can't be read")
            let look = await ask("look_at_page", "{\"item\":\"\(tag(list, name))\",\"page\":1}").shots
            if let picture = look.first.flatMap({ Data(base64Encoded: $0) }).flatMap(UIImage.init) { shots.append(("\(name) from the iPhone, as Claude sees it", picture)) } else { check(false, "\(name) can't be seen") }
        }
        check(await ask("find_in_notebooks", "{\"words\":\"pendulums\"}").said.contains("Sheet"), "it isn't found")

        // On the iPad something new is made, which the iPhone doesn't know. Claude is asked for something with it, and the iPhone is opened first.
        opened(pad, phone: false)
        await pad.settle()
        let fresh = pad.store.add("Fresh", in: nil).id
        await pad.sync()
        await left()
        await wait(2)
        Gadget("nobody").take()
        let now = await ask("list_library").said
        _ = await ask("organize_library", "{\"changes\":[{\"item\":\"\(tag(now, "Fresh"))\",\"title\":\"Fresh\",\"name\":\"Optics\",\"folder\":[\"Physics\"]}]}")
        _ = await ask("create_notebook", "{\"name\":\"Week 1\",\"folder\":[\"Lectures\"]}")
        _ = await ask("save_document", "{\"name\":\"Formulas\",\"text\":\"A wave is $y = 1$.\",\"folder\":[\"Physics\"]}")
        opened(phone, phone: true)
        for _ in 0..<150 where !(phone.store[fresh]?.name == "Optics" && phone.names.contains("Week 1") && phone.store.documents.contains { $0.name.hasPrefix("Formulas") }) { await wait(0.1) }
        check(phone.store[fresh]?.name == "Optics" && phone.store[fresh]?.folder == physics.id, "what was made on the iPad isn't moved by the iPhone: \(phone.names)")
        check(phone.names.contains("Week 1") && phone.store.documents.contains { $0.name.hasPrefix("Formulas") }, "the iPhone doesn't make it: \(phone.names), \(phone.store.documents.map(\.name))")
        let told = await ask("list_library").said
        check(told.contains("finished in the meantime") && !told.contains("not done"), "Claude isn't told")
        await left()
        await wait(3)
        opened(pad, phone: false)
        await pad.settle()
        for _ in 0..<50 where pad.store[fresh]?.name != "Optics" { await wait(0.1) }
        check(pad.store[fresh]?.name == "Optics" && pad.names.filter { $0 == "Week 1" }.count == 1 && pad.store.documents.contains { $0.name.hasPrefix("Formulas") }, "the iPad doesn't get it: \(pad.names), \(pad.store.documents.map(\.name))")
        check(vault.trouble == nil, "trouble: \(vault.trouble ?? "")")
        // The page that is open on the iPad stays the one for a “check”, when the iPhone was only looked at.
        await left()
        let page = await ask("see_open_page")
        check(page.shots.count == 1, "no page")
        opened(phone, phone: true)
        for _ in 0..<50 where !remote.linked { await wait(0.1) }
        await wait(1)
        await left()
        let again = await ask("see_open_page")
        check(again.shots.count == 1 && again.said.prefix(60) == page.said.prefix(60), "after a look at the iPhone “check” shows something else")
        // Without an iPad's buttons.
        Phone.here = false
    }

    // MARK: Who pays

    /// "vault pays": it was free until now, and from today on it is sold. "vault pays edition": the version in the App Store,
    /// where it is sold from the beginning.
    private func pays() async {
        let vault = Vault.shared, subscription = Subscription.shared, until = "\(Int((Date.now.timeIntervalSince1970 + 3600) * 1000))"
        let free = !Subscription.sold, one = Gadget("one").take()
        let book = make(2, down: true, into: one.store)
        await one.signIn("payer")
        await one.settle()
        check(free ? vault.whole && !vault.unpaid : vault.unpaid && !vault.whole, "at first: unpaid \(vault.unpaid), whole \(vault.whole), \(vault.trouble ?? "no trouble")")
        // The app in which one can subscribe. The cloud asks only that one.
        subscription.trying = true
        one.write(book, 444)
        Net.fresh()
        await one.sync()
        check(vault.unpaid && !vault.whole && vault.trouble == nil && subscription.asks, "without a subscription: unpaid \(vault.unpaid), whole \(vault.whole), \(vault.trouble ?? "no trouble")")
        check(Net.count("PUT /app/cloud") == 0, "it is sent all the same: \(Net.calls)")
        check(one.marks(book).contains(444), "the stroke is gone")
        await look(one, KeepingPage())
        await look(one, KeepingPage(), "he")
        // What is there comes to another device all the same.
        let two = Gadget("two").take()
        await two.signIn("payer")
        await two.settle()
        check((two.store[book] != nil) == free && !two.marks(book).contains(444), "on another device: \(two.names), \(two.marks(book))")
        // Claude can't be connected now.
        Remote.shared.turn(true)
        await Remote.shared.newCode()
        check(Remote.shared.code == nil && Remote.shared.trouble != nil, "a code without a subscription")
        Remote.shared.turn(false)
        await wait(0.5)
        // Paid: it goes there by itself.
        one.take()
        Subscription.made = await Net.helper("/bought", ["deal": "1", "month": "1", "until": until])["proof"] as? String
        check(Subscription.made != nil, "no paper from Apple")
        await subscription.look()
        check(subscription.paid && !subscription.missing, "Apple says it, and the app doesn't know")
        for _ in 0..<100 where !vault.whole { await wait(0.1) }
        check(vault.whole && !vault.unpaid, "paid, and it isn't sent: unpaid \(vault.unpaid), \(vault.trouble ?? "no trouble")")
        two.take()
        await two.settle()
        check(two.marks(book).contains(444) && vault.whole, "paid on one device, and on the other: \(two.marks(book))")
        // The same subscription for somebody else, or for the same one with Google.
        let three = Gadget("three").take()
        await three.signIn("g-payer", .google)
        await three.sync()
        check(vault.unpaid && vault.elsewhere == .apple, "one subscription for two accounts: unpaid \(vault.unpaid), \(vault.elsewhere?.name ?? "nobody")")
        await look(three, KeepingPage())
        await look(three, KeepingPage(), "de", dark: true)
        say("  so far: \((await Net.helper("/lines")["said"] as? String ?? ""))")
        // Paid a moment ago, and at once a code for Claude.
        Subscription.made = await Net.helper("/bought", ["deal": "2", "month": "1", "until": until])["proof"] as? String
        vault.stop()
        subscription.proof = Subscription.made
        Remote.shared.turn(true)
        await Remote.shared.newCode()
        check(Remote.shared.code != nil, "paid, and no code: \(Remote.shared.trouble ?? "no trouble")")
        say("  then: \((await Net.helper("/lines")["said"] as? String ?? "").suffix(300))")
        await three.sync()
        check(!vault.unpaid && vault.elsewhere == nil, "with one of its own: unpaid \(vault.unpaid)")
        // The money was given back.
        let status = await Net.helper("/back", ["deal": "1", "month": "1", "until": until])["status"] as? Int
        check(status == 200, "Apple isn't heard: \(status ?? 0)")
        two.take()
        Subscription.made = nil
        await subscription.look()
        await two.sync()
        check(vault.unpaid && two.store[book] != nil, "given back: unpaid \(vault.unpaid), \(two.names)")
        // It was only a try, and is over. Later everybody is asked, whatever the app says.
        subscription.trying = false
        if free {
            two.write(book, 555)
            await two.settle()
            check(vault.whole && !vault.unpaid, "after the try: unpaid \(vault.unpaid), \(vault.trouble ?? "no trouble")")
        }
        _ = await Net.helper("/sold")
        two.write(book, 666)
        await two.sync()
        check(vault.unpaid && two.marks(book).contains(666), "when everybody is asked: unpaid \(vault.unpaid)")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        shots.append(("paid", UIGraphicsImageRenderer(size: CGSize(width: 2200, height: 770), format: format).image { _ in
            for (index, one) in looks.enumerated() { one.draw(at: CGPoint(x: index % 4 * 550, y: 0)) }
        }))
        say("who pays: \(wrong) things wrong")
    }

    // MARK: Everything at once

    enum Sea: String { case calm, one, wild, both }

    private func tempests() async {
        let before = wrong, begun = Date.now
        for seed in 1...3 { await tempest(UInt64(seed), .calm) }
        for seed in 1...6 { await tempest(UInt64(seed), .one) }
        for seed in 1...14 { await tempest(UInt64(seed), .wild) }
        (Gadget.sky, Sky.on, Gadget.keeps) = (true, true, false)
        for seed in 1...8 { await tempest(UInt64(seed), .both) }
        (Gadget.sky, Sky.on, Gadget.keeps) = (false, false, true)
        say("31 storms in \(short(-begun.timeIntervalSinceNow)) s: \(wrong - before) things wrong")
    }

    /// Several devices write, rename, ask, are left open, lose their connection in the middle of it, are signed out and
    /// installed anew. In the end every stroke is there, on all of them.
    private func tempest(_ seed: UInt64, _ sea: Sea) async {
        var dice = Dice(state: seed &* 104_729 &+ UInt64(sea.rawValue.count)), next = 1, written: Set<Int> = [], faults: [String] = [], strays = 0
        Wire.clear()
        Net.dice = Dice(state: seed)
        (Net.lost, Net.bad, Net.online) = (0, sea == .calm ? 0 : 12, true)
        Net.fresh()
        let sub = "\(sea) \(seed)", all = (0..<(seed % 2 == 0 ? 2 : 3)).map { Gadget("\(sub) \($0)") }
        var online = Array(repeating: true, count: all.count)
        func turn(_ index: Int, _ work: (Gadget) -> Void = { _ in }, during: ((Gadget) async -> Void)? = nil) async {
            let gadget = all[index].take()
            Wire.enter(gadget.name)
            (Sky.online, Net.online) = (online[index], online[index])
            if sea == .both, online[index] { Wire.meet(gadget.name) }
            for _ in 0..<5 where !Vault.shared.on && online[index] { await gadget.signIn(sub) }
            work(gadget)
            let more = during.map { work in Task { @MainActor in await work(gadget) } }
            await gadget.sync()
            await more?.value
            await Vault.shared.sync()?.value
            if sea == .both, online[index] { Wire.meet(gadget.name) }
            if Gadget.held != nil {
                // It is closed again.
                Gadget.held = nil
                gadget.store.settle()
            }
        }
        func write(_ gadget: Gadget, _ id: UUID) {
            gadget.write(id, Double(next))
            written.insert(next)
            next += 1
        }
        func pick(_ gadget: Gadget) -> Notebook? { gadget.store.notebooks.sorted { $0.id.uuidString < $1.id.uuidString }.randomElement(using: &dice) }
        await turn(0, { write($0, $0.store.add("Physics", in: nil).id) })
        for index in all.indices { await turn(index) }
        for _ in 0..<40 {
            let index = Int.random(in: 0..<all.count, using: &dice), writes = index == 0 || sea != .one
            if sea != .calm, dice.one(in: 4) { online[index].toggle() }
            if sea == .calm || dice.one(in: 2) { await turn(index) }
            let meanwhile = sea != .calm && dice.one(in: 3), pause = Int.random(in: 0...60, using: &dice), opens = sea != .calm && dice.one(in: 5)
            await turn(index, { gadget in
                for _ in 0..<Int.random(in: 0...2, using: &dice) {
                    guard let book = pick(gadget) else { return }
                    switch Int.random(in: 0..<6, using: &dice) {
                    case 0: gadget.store.update(book.id) { $0.name = "Name \(next)" }
                    case 1: gadget.ask(book.id)
                    default: if writes { write(gadget, book.id) }
                    }
                }
                if opens, let book = pick(gadget) { Gadget.held = [book.id] }
            }, during: meanwhile ? { gadget in
                // While it is being sent.
                try? await Task.sleep(for: .milliseconds(pause))
                if writes, let book = pick(gadget) { write(gadget, book.id) }
            } : nil)
            guard online[index], dice.one(in: 15), sea != .both else { continue }
            if dice.one(in: 2) {
                Account.shared.signOut()
                if writes, sea != .calm, let book = pick(all[index]) { write(all[index], book.id) }
            } else {
                // Only what has got there can come back.
                Net.bad = 0
                await turn(index)
                await all[index].settle()
                if Vault.shared.whole {
                    strays += 1
                    all[index].wipe()
                }
                Net.bad = sea == .calm ? 0 : 12
            }
        }
        Net.bad = 0
        online = online.map { _ in true }
        for _ in 0..<4 { for index in all.indices { await turn(index) } }
        var shelves: [[UUID: Set<Int>]] = []
        for index in all.indices {
            await turn(index)
            let gadget = all[index], shelf = Dictionary(uniqueKeysWithValues: gadget.store.notebooks.map { ($0.id, gadget.marks($0.id)) }), lost = written.subtracting(shelf.values.reduce(into: []) { $0.formUnion($1) })
            shelves.append(shelf)
            if !lost.isEmpty { faults.append("device \(index) has lost \(lost.sorted()) of \(written.count) strokes") }
            if sea == .calm || sea == .one, shelf.count > 1 { faults.append("device \(index) has \(shelf.count) notebooks with \(shelf.values.map(\.count).sorted()) strokes") }
            if !Vault.shared.whole { faults.append("device \(index) isn't done: \(Vault.shared.trouble ?? "no trouble")") }
        }
        if Set(shelves).count > 1 { faults.append("the devices don't have the same: \(shelves.map(\.count))") }
        let many = Net.calls.count
        await turn(0)
        if Net.calls.count - many > 3 { faults.append("it doesn't come to rest: \(Net.calls.suffix(from: many).prefix(8))") }
        for fault in faults { check(false, "\(sub): \(fault)") }
        let needless = shelves[0].count { one in shelves[0].contains { $0.key != one.key && one.value.isSubset(of: $0.value) } }
        say("\(sub): \(all.count) devices, \(written.count) strokes, \(Net.lost) requests lost, \(strays) installed again, \(shelves[0].count) notebooks, \(needless) of them needless, \(Net.calls.count) requests")
    }
}

extension Gadget {
    /// What is on another device, without leaving this one for good.
    @MainActor func takeNames() -> [String] {
        let before = Gadget.now
        take()
        let all = names
        before?.take()
        return all
    }
}
