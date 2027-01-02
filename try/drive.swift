import Foundation
import PencilKit
import SwiftUI
import UIKit

/// A pretend Google Drive. ways.py sends the app's requests here. The rest is the app's own code.
enum Heaven {
    struct File {
        var id: String
        var about: [String: Any]
        var made: Date
        var changed: Date
        var versions: [(id: String, data: Data)] = []
        var trashed = false
        /// So many lists don't have it yet.
        var hidden = 0
    }
    struct Save { var key: String, data: Data }
    nonisolated(unsafe) static var files: [String: File] = [:]
    nonisolated(unsafe) static var online = true
    nonisolated(unsafe) static var news = 0
    nonisolated(unsafe) static var next = 0
    nonisolated(unsafe) static var lag = 0
    nonisolated(unsafe) static var uploads: [String: (id: String?, about: [String: Any])] = [:]
    /// What was saved since this was emptied.
    nonisolated(unsafe) static var saves: [Save] = []
    /// Somebody else saves at the very moment before this device does.
    nonisolated(unsafe) static var between: Data?
    /// The answer to the next save of a notebook gets lost.
    nonisolated(unsafe) static var deaf = false
    nonisolated(unsafe) static var calls = 0
    private static let lock = NSLock()

    static func clear() { (files, online, news, uploads, saves, between, deaf, lag) = ([:], true, 0, [:], [], nil, false, 0) }
    static func key(_ file: File) -> String { (file.about["appProperties"] as? [String: String])?["what"] ?? "" }
    static var keys: [String] { files.values.filter { !$0.trashed }.map(key).sorted() }
    private static func new(_ letter: String) -> String { next += 1; return letter + String(format: "%06d", next) }

    static func answer(_ request: URLRequest) async throws -> (Data, URLResponse) {
        await Task.yield()
        guard online else { throw URLError(.notConnectedToInternet) }
        return try lock.withLock { try act(request) }
    }

    private static func words(_ file: File) -> [String: Any] {
        let form = ISO8601DateFormatter()
        form.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var all: [String: Any] = ["id": file.id, "name": file.about["name"] ?? "", "mimeType": file.about["mimeType"] ?? "", "createdTime": form.string(from: file.made), "modifiedTime": form.string(from: file.changed), "trashed": file.trashed]
        all["appProperties"] = file.about["appProperties"]
        if let last = file.versions.last { (all["md5Checksum"], all["headRevisionId"]) = (last.data.sum, last.id) }
        return all
    }

    private static func save(_ id: String?, _ about: [String: Any], _ data: Data) throws -> [String: Any] {
        news += 1
        guard let id else {
            let file = File(id: new("f"), about: about, made: .now, changed: .now, versions: [(new("r"), data)], hidden: lag)
            files[file.id] = file
            saves.append(Save(key: key(file), data: data))
            return words(file)
        }
        files[id]!.about.merge(about) { $1 }
        let isBook = key(files[id]!).hasPrefix("Notebooks/")
        if isBook, let other = between {
            files[id]!.versions.append((new("r"), other))
            between = nil
        }
        files[id]!.versions.append((new("r"), data))
        files[id]!.changed = .now
        saves.append(Save(key: key(files[id]!), data: data))
        if isBook, deaf {
            deaf = false
            throw URLError(.networkConnectionLost)
        }
        return words(files[id]!)
    }

    private static func act(_ request: URLRequest) throws -> (Data, URLResponse) {
        calls += 1
        let url = request.url!, parts = URLComponents(url: url, resolvingAgainstBaseURL: false)!, way = request.httpMethod ?? "GET"
        let ask = Dictionary((parts.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { $1 }, path = parts.path.split(separator: "/").map(String.init), body = request.httpBody ?? Data()
        func back(_ thing: Any, _ status: Int = 200, _ heads: [String: String] = [:]) -> (Data, URLResponse) {
            ((thing as? Data) ?? (try! JSONSerialization.data(withJSONObject: thing)), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: heads)!)
        }
        let none = back(["error": ["message": "none", "errors": [["reason": "notFound"]]]], 404)
        func json(_ data: Data) -> [String: Any] { (try! JSONSerialization.jsonObject(with: data)) as! [String: Any] }
        if path.last == "about" { return back(["user": ["permissionId": "7", "emailAddress": "someone@example.com"]]) }
        if path.last == "startPageToken" { return back(["startPageToken": String(news)]) }
        if path.last == "changes" { return back(["changes": Int(ask["pageToken"]!)! < news ? [["fileId": "x"]] : [], "newStartPageToken": String(news)]) }
        if way == "PUT" {
            let one = uploads.removeValue(forKey: ask["upload_id"]!)!
            return back(try save(one.id, one.about, body))
        }
        let at = path.firstIndex(of: "files")!, id = path.count > at + 1 ? path[at + 1] : nil
        if path.first == "upload" {
            if let id, files[id] == nil { return none }
            if ask["uploadType"] == "resumable" {
                let one = new("u")
                uploads[one] = (id, json(body))
                return back([:], 200, ["Location": "https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&upload_id=" + one])
            }
            let line = request.value(forHTTPHeaderField: "Content-Type")!.components(separatedBy: "boundary=")[1], gap = Data("\r\n\r\n".utf8), mark = Data("\r\n--\(line)".utf8)
            let one = body.range(of: gap)!, end = body.range(of: mark, in: one.upperBound..<body.endIndex)!, two = body.range(of: gap, in: end.upperBound..<body.endIndex)!, last = body.range(of: mark, options: .backwards)!
            return back(try save(id, json(body[one.upperBound..<end.lowerBound]), Data(body[two.upperBound..<last.lowerBound])))
        }
        guard let id else {
            if way == "POST" {
                news += 1
                let file = File(id: new("f"), about: json(body), made: .now, changed: .now)
                files[file.id] = file
                return back(words(file))
            }
            guard ask["q"]!.contains("key='openwrite'") else { return back(["files": []]) }
            let seen = files.values.filter { !$0.trashed && $0.hidden == 0 }
            for one in files.keys where files[one]!.hidden > 0 { files[one]!.hidden -= 1 }
            return back(["files": seen.map(words)])
        }
        guard let file = files[id] else { return none }
        if way == "PATCH" {
            news += 1
            files[id]!.trashed = json(body)["trashed"] as? Bool ?? false
            return back(["id": id])
        }
        if path.count > at + 2 {
            guard path.count > at + 3 else { return back(["revisions": file.versions.map { ["id": $0.id] }]) }
            return back(file.versions.first { $0.id == path[at + 3] }!.data)
        }
        return ask["alt"] == "media" ? back(file.versions.last!.data) : back(words(file))
    }
}

extension Try {
    func drive() async {
        for old in ["/tmp/sky", "/tmp/sky-versions", "/tmp/devices"] { try? FileManager.default.removeItem(atPath: old) }
        Gadget.onDrive = true
        if CommandLine.arguments.contains("look") { return await looks() }
        if CommandLine.arguments.contains("many") { return await hunt { await self.gale($0, calm: false) } }
        await plain()
        await overwritten()
        await twice()
        await moving()
        for seed in 1...6 { await gale(UInt64(seed), calm: true) }
        for seed in 1...30 { await gale(UInt64(seed), calm: false) }
        Gadget.onDrive = false
        for one in Gadget.ghosts.prefix(12) { say("    a device that was put away wrote \(one)") }
        check(Gadget.ghosts.isEmpty, "\(Gadget.ghosts.count) times a device wrote that had been put away")
        say("drive: \(wrong) things wrong, \(Heaven.calls) calls")
    }

    private func same(_ gadget: Gadget, _ want: [[Int]], _ what: String) {
        let have = gadget.store.notebooks.map { gadget.marks($0.id).sorted() }.sorted { $0.lexicographicallyPrecedes($1) }
        check(have == want.sorted { $0.lexicographicallyPrecedes($1) }, "\(what): \(gadget.name) has \(have) and not \(want), trouble \(gadget.drive.trouble ?? "none")")
    }

    private func plain() async {
        Heaven.clear()
        let one = Gadget("d1").take(), folder = one.store.addFolder("Course", in: nil).id
        let book = one.store.add("Physics", in: folder).id
        one.write(book, 100)
        await one.sync()
        check(one.drive.trouble == nil && one.drive.whole, "not all is there: \(one.drive.trouble ?? "no trouble"), \(Heaven.keys)")
        let count = Heaven.saves.count
        await one.sync()
        check(Heaven.saves.count == count, "sent again although nothing has changed")
        let two = Gadget("d2").take()
        await two.sync()
        same(two, [[100]], "the other")
        check(two.store.folders.map(\.name) == ["Course"] && two.store[book]?.folder == folder, "the folder: \(two.store.folders.map(\.name))")
        two.write(book, 201)
        await two.sync()
        one.wipe()
        await one.sync()
        same(one, [[100, 201]], "after it was installed again")
        one.store.delete(.notebook(book))
        await one.sync()
        two.take()
        await two.sync()
        same(two, [], "deleted")
        // Somebody empties the folder: nothing here is deleted.
        let kept = two.store.add("Kept", in: nil).id
        two.write(kept, 300)
        await two.sync()
        for id in Heaven.files.keys { Heaven.files[id]!.trashed = true }
        await two.sync()
        same(two, [[300]], "emptied on Drive")
        Heaven.online = false
        two.write(kept, 321)
        await two.sync()
        check(two.drive.trouble != nil, "no word about the missing connection")
        Heaven.online = true
        say("plain: \(wrong) things wrong")
    }

    /// Two save at the same moment, and the second never sees the first. The device of the first never comes back.
    private func overwritten() async {
        for deaf in [false, true] {
            Heaven.clear()
            let one = Gadget("o1 \(deaf)").take(), book = one.store.add("Physics", in: nil).id
            one.write(book, 100)
            await one.sync()
            let two = Gadget("o2 \(deaf)").take()
            await two.sync()
            let before = Heaven.files
            Heaven.saves = []
            two.write(book, 400)
            await two.sync()
            let theirs = Heaven.saves.last { $0.key.hasPrefix("Notebooks/") }?.data
            check(theirs != nil, "the second saved nothing")
            Heaven.files = before
            one.take()
            one.write(book, 301)
            (Heaven.between, Heaven.deaf) = (theirs, deaf)
            for _ in 0..<4 { await one.sync() }
            same(one, [[100, 301], [100, 400]], "overwritten, answer lost \(deaf)")
            let three = Gadget("o3 \(deaf)").take()
            for _ in 0..<2 { await three.sync() }
            same(three, [[100, 301], [100, 400]], "overwritten, a third, answer lost \(deaf)")
        }
        say("overwritten: \(wrong) things wrong")
    }

    /// Two devices that have the same notebook put it on Drive at the same time, so it lies there twice.
    private func twice() async {
        Heaven.clear()
        let one = Gadget("t1").take(), book = one.store.add("Physics", in: nil).id
        one.write(book, 100)
        await one.sync()
        let two = Gadget("t2").take()
        await two.sync()
        two.write(book, 400)
        let first = Heaven.files
        // The second sees an empty Drive.
        Heaven.files = [:]
        two.drive.forgetAll()
        await two.sync()
        check(Heaven.files.count > 1, "the second saved nothing: \(Heaven.keys)")
        Heaven.files.merge(first) { $1 }
        for gadget in [one, two, one, two] { gadget.take(); await gadget.sync(); await gadget.sync() }
        same(two, [[100, 400]], "twice")
        one.take()
        await one.sync()
        same(one, [[100, 400]], "twice")
        check(Heaven.keys.filter { $0.hasPrefix("Notebooks/") }.count == 1, "still twice: \(Heaven.keys)")
        say("twice: \(wrong) things wrong")
    }

    /// The page in the settings: in iCloud, on the way to Drive without and with a connection, there, and only here.
    private func looks() async {
        Heaven.clear()
        try? FileManager.default.removeItem(at: Sky.place)
        Gadget.onDrive = false
        let one = Gadget("l1").take(), reading = Reading(one.store), cloud = Cloud(one.store), keeping = Keeping.shared
        for name in ["Physics", "Algebra", "Optics"] { one.write(one.store.add(name, in: nil).id, 100) }
        Sky.since = .now - 600
        keeping.begin([.icloud: one.icloud, .drive: one.drive])
        func rounds() async { for _ in 0..<3 { await keeping.sync()?.value }; Disk.queue.sync {} }
        var some: [UIImage] = []
        func show(_ language: String, _ size: CGSize, whole: Bool = false) async {
            let page = NavigationStack { if whole { SettingsView() } else { KeepingPage() } }.environment(one.store).environment(cloud).environment(one.icloud).environment(reading)
                .environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, language == "he" ? .rightToLeft : .leftToRight)
            let host = UIHostingController(rootView: page)
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = size.width < 500 ? .compact : .regular
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(1.2)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            some.append(UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) })
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        let normal = CGSize(width: 540, height: 700)
        await rounds()
        await show("en", normal, whole: true)
        await show("en", normal)
        Heaven.online = false
        keeping.choose(.drive)
        await rounds()
        await show("en", normal)
        Heaven.online = true
        await rounds()
        await show("en", normal)
        await show("de", CGSize(width: 390, height: 700))
        keeping.choose(.device)
        await show("he", normal)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        shots.append(("drive", UIGraphicsImageRenderer(size: CGSize(width: 1650, height: 1420), format: format).image { _ in
            for (index, one) in some.enumerated() { one.draw(at: CGPoint(x: index % 3 * 550, y: index / 3 * 710)) }
        }))
        high = true
        say("drive: \(wrong) things wrong")
    }

    /// From iCloud to Drive, and back.
    private func moving() async {
        Heaven.clear()
        try? FileManager.default.removeItem(at: Sky.place)
        Gadget.onDrive = false
        let one = Gadget("m1").take(), book = one.store.add("Physics", in: nil).id
        one.write(book, 100)
        Sky.since = .now - 600
        let keeping = Keeping.shared
        func rounds() async { for _ in 0..<3 { await keeping.sync()?.value }; Disk.queue.sync {} }
        keeping.begin([.icloud: one.icloud, .drive: one.drive])
        await rounds()
        check(keeping.now == .icloud && one.icloud.whole, "not in iCloud")
        Heaven.online = false
        keeping.choose(.drive)
        await rounds()
        check(one.icloud.on && one.drive.on && keeping.before == .icloud, "iCloud went off before anything was on Drive")
        Heaven.online = true
        await rounds()
        check(!one.icloud.on && one.drive.on && keeping.before == nil && one.drive.whole, "iCloud stays on: \(one.drive.trouble ?? "no trouble"), whole \(one.drive.whole)")
        check(Heaven.keys.contains("Notebooks/" + book.uuidString) && Sky.files.contains("Notebooks~" + book.uuidString), "not in both: \(Heaven.keys), \(Sky.files)")
        one.write(book, 201)
        await rounds()
        keeping.choose(.icloud)
        await rounds()
        check(one.icloud.on && !one.drive.on, "Drive stays on")
        same(one, [[100, 201]], "back in iCloud")
        keeping.choose(.device)
        check(!one.icloud.on && !one.drive.on && keeping.now == .device, "something is still on")
        Gadget.onDrive = true
        say("moving: \(wrong) things wrong")
    }

    private func gale(_ seed: UInt64, calm: Bool) async {
        Heaven.clear()
        var dice = Dice(state: seed &* 7919 &+ (calm ? 1 : 0)), next = 1, written: Set<Int> = [], story: [String] = []
        let start = Date.now, old = wrong
        let all = (0..<(seed % 2 == 0 ? 2 : 3)).map { Gadget("\(Gadget.round) g\(calm) \(seed) \($0)") }
        var online = all.map { _ in true }
        func turn(_ index: Int, _ work: (Gadget) -> Void = { _ in }) async {
            await Gadget.close()
            let gadget = all[index].take()
            Heaven.online = online[index]
            Heaven.lag = calm ? 0 : Int.random(in: 0...1, using: &dice)
            work(gadget)
            let before = shelf(gadget, start), deaf = Heaven.deaf
            await gadget.work()
            let after = shelf(gadget, start)
            story.append("\(index)\(online[index] ? "" : " alone")\(deaf ? " deaf" : "")\(Heaven.lag > 0 ? " late" : ""): \(before)\(after == before ? "" : "  =>  " + after)\(gadget.drive.trouble.map { " (" + $0 + ")" } ?? "")")
            let there = Heaven.files.values.filter { !$0.trashed && Heaven.key($0).hasPrefix("Notebooks/") }.sorted { $0.id < $1.id }.map { file in
                "\(Heaven.key(file).dropFirst(10).prefix(4)) \(file.id)\(file.hidden > 0 ? " hidden" : "") " + file.versions.suffix(4).map { "\($0.id) " + Story.version($0.data, start) }.joined(separator: " > ")
            }
            story.append("    there: " + there.joined(separator: "; "))
        }
        func write(_ gadget: Gadget, _ id: UUID) {
            gadget.write(id, Double(next))
            written.insert(next)
            next += 1
        }
        await turn(0) { write($0, $0.store.add("Physics", in: nil).id) }
        for index in all.indices { await turn(index); await turn(index) }
        for _ in 0..<40 {
            let index = Int.random(in: 0..<all.count, using: &dice)
            if !calm, dice.one(in: 4) { online[index].toggle() }
            if calm || dice.one(in: 2) { await turn(index) }
            if !calm, dice.one(in: 8) { Heaven.deaf = true }
            await turn(index) { gadget in
                for _ in 0..<Int.random(in: 0...2, using: &dice) {
                    guard let book = gadget.store.notebooks.sorted(by: { $0.id.uuidString < $1.id.uuidString }).randomElement(using: &dice) else { return }
                    switch Int.random(in: 0..<6, using: &dice) {
                    case 0: gadget.store.update(book.id) { $0.name = "Name \(next)" }
                    case 1: gadget.ask(book.id)
                    default: write(gadget, book.id)
                    }
                }
            }
            if online[index], dice.one(in: 20) {
                Heaven.deaf = false
                await turn(index)
                await turn(index)
                if all[index].drive.whole {
                    all[index].wipe()
                    story.append("\(index) is installed anew")
                }
            }
        }
        Heaven.deaf = false
        online = online.map { _ in true }
        Gadget.over = true
        defer { Gadget.over = false }
        for _ in 0..<5 { for index in all.indices { await turn(index) } }
        var shelves: [[UUID: Set<Int>]] = []
        for index in all.indices {
            await turn(index)
            let gadget = all[index], shelf = Dictionary(uniqueKeysWithValues: gadget.store.notebooks.map { ($0.id, gadget.marks($0.id)) }), lost = written.subtracting(shelf.values.reduce(into: []) { $0.formUnion($1) })
            shelves.append(shelf)
            check(lost.isEmpty, "gale \(seed) calm \(calm): device \(index) has lost \(lost.sorted()) of \(written.count) strokes")
            check(!calm || shelf.count == 1, "gale \(seed) calm: \(shelf.count) notebooks")
        }
        check(Set(shelves).count == 1, "gale \(seed) calm \(calm): the devices don't have the same: \(shelves.map(\.count))")
        if wrong > old { for line in story.suffix(160) { say("  | " + line) } }
        say("gale \(seed) calm \(calm): \(all.count) devices, \(written.count) strokes, \(shelves[0].count) notebooks")
    }
}

extension OnDrive {
    /// As if this device had never heard of Drive.
    func forgetAll() {
        stop()
        state = State()
        known = false
    }
}
