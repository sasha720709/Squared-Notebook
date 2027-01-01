import PencilKit
import SwiftUI
import UIKit

/// Made-up wishes, the same ones for the same number.
private struct AbsurdDice: RandomNumberGenerator {
    var s: UInt64
    /// The tags of everything in the app, and of what lies on the page.
    var tags: [String] = []

    init(_ seed: Int) { s = UInt64(truncatingIfNeeded: seed) &* 0x9E37_79B9_7F4A_7C15 &+ 77 }
    mutating func next() -> UInt64 {
        s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        var x = s
        x ^= x >> 33
        x = x &* 0xff51_afd7_ed55_8ccd
        return x ^ (x >> 33)
    }
    mutating func up(_ count: Int) -> Int { Int.random(in: 0..<max(count, 1), using: &self) }
    mutating func one<T>(_ all: [T]) -> T { all[up(all.count)] }
    mutating func chance(_ part: Double) -> Bool { Double.random(in: 0..<1, using: &self) < part }

    static let numbers: [Double] = [0, -1, 1, 2, 3, 12, 0.5, 99_999, -99_999, 1e9, -1e9, 1e15, -1e15, 9e18, -9e18, 1e19, 1e300, -1e300, 5e-324]
    static let words = ["", " ", "\n", "x", "Waves", "Lecture 3", "שיעור שלוש על גלים", "Лекция о волнах", "محاضرة", "👨‍👩‍👧‍👦", "e\u{301}\u{302}\u{303}", "$\\frac{x^2}{2}$ and **bold**", "../../..", "/", "a/b\\c:d", "\u{0}\u{7}", "\u{202E}abc", "NaN", "-1", "true", "#FF00GG", "FF0000", "[n1]", "f1", "this", "t000000"]

    mutating func number() -> Any {
        if chance(0.7) { return up(1600) }
        let some = one(Self.numbers)
        return abs(some) < 1e15 && some == some.rounded() ? Int(some) as Any : some as Any
    }

    mutating func text() -> String {
        if chance(0.3), !tags.isEmpty { return one(tags) }
        switch up(20) {
        case 0: return String(repeating: one(Self.words) + " ", count: up(1500))
        case 1: return String(repeating: one(Self.words), count: up(400))
        case 2: return (0..<up(60)).map { _ in one(Self.words) }.joined(separator: "\n")
        case 3...8: return (0..<(up(9) + 1)).map { _ in one(Self.words) }.joined(separator: " ")
        default: return one(Self.words)
        }
    }

    /// Something that fits what the tool asks for, mostly.
    mutating func value(_ about: [String: Any], _ deep: Int = 0) -> Any {
        if chance(0.04) { return one([NSNull(), "x", 7, [Any](), [String: Any](), true, [[1, 2], ["a"]]] as [Any]) }
        if let all = about["enum"] as? [String], chance(0.95) { return one(all) }
        switch about["type"] as? String {
        case "integer", "number": return number()
        case "boolean": return chance(0.5)
        case "array":
            let inside = about["items"] as? [String: Any] ?? ["type": "string"], many = chance(0.06) ? up(70) : up(deep > 1 ? 7 : 4)
            return (0..<many).map { _ in value(inside, deep + 1) }
        case "object":
            let all = about["properties"] as? [String: Any] ?? [:], needed = about["required"] as? [String] ?? []
            return all.keys.sorted().reduce(into: [String: Any]()) { made, key in
                if chance(needed.contains(key) ? 0.97 : 0.45) { made[key] = value(all[key] as? [String: Any] ?? [:], deep + 1) }
            }
        default: return text()
        }
    }
}

extension Try {
    /// "absurd": the AI's tools with whatever an AI could ever send: places a million pixels away, empty lists, words where
    /// a number belongs, a table of seventy rows. Nothing may close the app, and each notebook has to stay one that can be
    /// saved and drawn. "absurd 7" takes other wishes. Each of them is in the log behind "Z A", so the last one there is
    /// the one that closed the app.
    func absurd() async {
        let seed = CommandLine.arguments.compactMap { Int($0) }.last ?? 1, domain = Bundle.main.bundleIdentifier ?? "", usual = UserDefaults.standard.persistentDomain(forName: domain)
        defer { UserDefaults.standard.setPersistentDomain(usual ?? [:], forName: domain) }
        Key.allow(.claude, false)
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        let cloud = Cloud(store), reading = Reading(store), pulse = Pulse(), begun = CACurrentMediaTime()
        defer { pulse.stop() }
        var dice = AbsurdDice(seed), times: [String: (count: Int, longest: Double, wish: Int)] = [:], deeds: [Deed] = [], said: [String: Int] = [:]
        // What asks an AI, a university or a web page has checks of its own.
        let apart: Set = ["transcribe", "write", "mend", "change", "courses", "fetch", "tidy"]
        let all = Dictionary((Shelf.tools + Shelf.outside + Shelf.hands).compactMap { tool in (tool["name"] as? String).map { ($0, tool["input_schema"] as? [String: Any] ?? [:]) } }) { first, _ in first }.filter { !apart.contains($0.key) }
        let names = all.keys.sorted()
        say("absurd \(seed): " + names.joined(separator: ", "))
        check(names.contains("edit") && names.contains("setup") && names.contains("new"), "tools are missing")
        func book(_ kind: Int) -> UUID {
            if kind == 1 { return store.add("Board", in: nil, board: true).id }
            let book = make(kind == 0 ? 1 : 3, down: kind == 2, wide: kind == 3 ? [1] : []), page = store[book]!.pages[0]
            if kind > 1 { try! Disk.write(grid.dataRepresentation(), to: Disk.ink(book, page)) }
            return book
        }
        for kind in 0..<4 { _ = book(kind) }
        store.addFolder("Waves", in: nil)
        open(store.notebooks[0].id)
        await wait(0.8)

        var wish = 0
        while CACurrentMediaTime() - begun < 200, wrong < 30 {
            wish += 1
            if wish % 12 == 0 || desk.notebook.flatMap({ store[$0] }) == nil {
                while store.notebooks.count > 40 { store.delete(.notebook(dice.one(store.notebooks).id)) }
                let next = store.notebooks.count < 4 || dice.chance(0.3) ? book(dice.up(4)) : dice.one(store.notebooks).id
                open(next)
                await wait(0.25)
            }
            guard let id = desk.notebook, let now = store[id] else { continue }
            var shelf = Shelf(store: store, cloud: cloud, reading: reading, id: dice.chance(0.9) ? id : nil, lasting: dice.chance(0.2))
            let page = dice.chance(0.8) && now.pages.indices.contains(desk.at) ? now.pages[desk.at] : dice.one(now.pages)
            shelf.sight = dice.chance(0.5) ? desk.sight() : Sight(page: page, area: now.area(page), thousand: dice.chance(0.5))
            shelf.did = { deeds.append($0) }
            dice.tags = shelf.tags.all.map(\.tag) + now.things(page).map { "t" + $0.id.uuidString.prefix(6).lowercased() } + now.things(page).map { "t" + $0.id.uuidString.prefix(6).lowercased() }
            let name = dice.chance(0.55) ? "edit" : dice.one(names), made = dice.value(all[name]!.merging(["type": "object"]) { $1 }), input = made as? [String: Any] ?? [:]
            let text = (try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "?"
            print("Z A \(wish) \(name) on \(now.isBoard ? "a board" : "\(now.pages.count) pages"): \(text.prefix(1500))")
            fflush(stdout)
            _ = pulse.take()
            let start = CACurrentMediaTime(), answer = await shelf.act(name, input) { _ in }, took = CACurrentMediaTime() - start
            if took > times[name]?.longest ?? -1 { times[name] = (times[name]?.count ?? 0, took, wish) }
            times[name]!.count += 1
            said[name + ": " + answer.prefix(46).replacingOccurrences(of: "\n", with: " "), default: 0] += 1
            if dice.chance(0.25), let deed = deeds.popLast() { deed.back?() }
            deeds = deeds.suffix(20)
            await wait(0.01)
            // What can't be written down any more would never be saved again.
            if let after = store[id] {
                check((try? JSONEncoder().encode(after)) != nil, "\(wish) \(name): the notebook can't be saved any more")
                check(!after.pages.isEmpty, "\(wish) \(name): no page is left")
                let odd = after.pages.flatMap { after.things($0) }.filter { one in ![one.box.minX, one.box.minY, one.box.width, one.box.height].allSatisfy { $0.isFinite && abs($0) < 200_000 } }
                check(odd.isEmpty, "\(wish) \(name): \(odd.first.map { "a \($0.kind.rawValue) at \($0.box)" } ?? "")")
                if wish % 9 == 0, let some = after.pages.randomElement() {
                    let picture = await Studio.ask { Export.picture(after, some, scale: 0.3) }
                    check(picture.size.width > 0, "\(wish): no picture")
                }
            }
            if wish % 60 == 0 { check((try? JSONEncoder().encode(store.notebooks)) != nil && (try? JSONEncoder().encode(store.folders)) != nil, "\(wish): the library can't be saved any more") }
        }
        for (name, one) in times.sorted(by: { $0.value.longest > $1.value.longest }) { say("\(name): \(one.count) wishes, the longest \(Int(one.longest * 1000)) ms (\(one.wish))") }
        for (text, count) in said.sorted(by: { $0.value > $1.value }).prefix(40) { say("\(count) × \(text)") }
        say("absurd \(seed): \(wish) wishes, \(wrong) things wrong")
    }
}
