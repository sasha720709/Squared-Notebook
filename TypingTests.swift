import PencilKit
import UIKit
import XCTest
@testable import SquaredNotebook

// Made of `try/typing.swift` by `tools/typing-tests.py`, both on the branch `symbols`. Changes belong there.

/// A tap that says itself where it was.
private final class SaidTap: UITapGestureRecognizer {
    var at = CGPoint.zero
    override func location(in view: UIView?) -> CGPoint { at }
}

/// Somebody types in a note, in words on the page, in a shape or in a cell of a table, and something else happens while the
/// keyboard is still up: the page is turned, the shape is made larger, the AI changes the table, the notebook is closed.
/// What is typed is a copy until the keyboard goes, so everything that changes the page meanwhile has to get along with it.
/// Nothing may close the app, what was typed has to be there afterwards, and undo and redo have to bring back what they took.
/// It uses nothing private, so that it also works as a test inside the app. What only the newest app has ends with “// 1.1”,
/// and what only the one in the App Store has begins with “// 1.0:”. `tools/typing-tests.py` makes a test for the night of each.
@MainActor
final class Meanwhile {
    /// Where is typed: a note, words on the page, both just laid down, a rectangle, the first and the last cell of a table.
    enum Place: String, CaseIterable {
        case note, words, sticky, fresh, box
        case cell, last
        var table: Bool {
            if self == .cell || self == .last { return true }
            return false
        }
    }
    /// What has to become of the typed words.
    enum After { case kept, gone, either }
    struct Deed {
        let name: String, after: After, work: @MainActor (Meanwhile) async -> Void
        init(_ name: String, _ after: After = .kept, _ work: @escaping @MainActor (Meanwhile) async -> Void) { (self.name, self.after, self.work) = (name, after, work) }
    }

    let store: Store, window: UIView, say: (String) -> Void, check: (Bool, String) -> Void
    /// What is done just now, for the case that the app closes over it.
    let trying: (String) -> Void
    private(set) var desk = Desk()
    private(set) var book = UUID()
    /// The page that is typed on, and the shape.
    private(set) var page = UUID()
    private(set) var thing = UUID()
    private var number = 0
    private var place = Place.note
    private var typed = ""

    init(_ store: Store, in window: UIView, say: @escaping (String) -> Void, check: @escaping (Bool, String) -> Void, trying: @escaping (String) -> Void) {
        (self.store, self.window, self.say, self.check, self.trying) = (store, window, say, check, trying)
        // Fingers don't write: a tap takes things into the hand.
        UserDefaults.standard.set(true, forKey: "pencil")
    }

    private func pause(_ seconds: Double) async {
        ended()
        try? await Task.sleep(for: .seconds(seconds))
        ended()
    }
    /// An event of the system is over: only then an undo manager closes its step. Inside the app that comes by itself. In the
    /// program for the Mac no event ever comes, and the program says here how to close a step.
    static var ends: (UndoManager) -> Void = { _ in }
    private func ended() {
        for one in store[book]?.pages ?? [] { if let view = desk.strip.view(one) { Self.ends(view.canvas.undo) } }
    }
    private func until(_ most: Double = 2, _ right: () -> Bool) async {
        let end = Date.now + most
        while !right(), Date.now < end { await pause(0.01) }
    }

    /// Until nothing glides any more. While a page is turned, the one before it is the open one for half of the way, and then
    /// undo is that of the next.
    private func rests() async {
        let all = desk.strip.subviews.flatMap { [$0] + $0.subviews } + (view.map { [$0.canvas] } ?? []), scrolls = all.compactMap { $0 as? UIScrollView }
        await until(4) { !scrolls.contains { $0.isScrollAnimating || $0.isDecelerating } }
    }

    // MARK: What is there

    private static let spot = CGRect(x: 120, y: 160, width: 260, height: 160)
    private var view: PageView? { desk.strip.view(page) }
    private var things: [Thing] { store[book]?.things(page) ?? [] }
    private func holder() -> Holder? { view?.canvas.subviews.compactMap { $0 as? Holder }.first }
    private func fields() -> [UITextView] { view?.subviews.compactMap { $0 as? UITextView } ?? [] }

    private func kept(_ words: String) -> Bool {
        guard let now = store[book] else { return false }
        // A table has all of its words as one text, too.
        return now.pages.contains { page in now.things(page).contains { $0.words.contains(words) } }
    }

    private func photo() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
        }
    }

    /// A tap on what is in the hand.
    private func press(_ part: CGPoint) {
        holder()?.tapped(part)
    }

    /// The entries of the menu with the three dots, whatever they are for this shape.
    private func choices() -> [UIAction] {
        func flat(_ one: UIMenuElement) -> [UIAction] { (one as? UIMenu).map { $0.children.flatMap(flat) } ?? [one as? UIAction].compactMap { $0 } }
        return holder()?.choices.map(flat) ?? []
    }

    // MARK: Beginning

    func close() {
        guard desk.notebook != nil else { return }
        desk.close()
        desk.strip.removeFromSuperview()
        if store[book] != nil { store.delete(.notebook(book)) }
    }

    private func show() {
        desk.strip.frame = CGRect(x: 0, y: 0, width: 780, height: 980)
        window.addSubview(desk.strip)
        desk.strip.layoutIfNeeded()
    }

    /// A new notebook with three pages. On the first is what will be typed in, and another note.
    private func fresh(_ place: Place) async -> Bool {
        close()
        number += 1
        self.place = place
        let new = store.add("Typing \(number)", in: nil), box = Self.spot
        (book, page) = (new.id, new.pages[0])
        var one = Thing(place == .note ? .note : place == .words ? .text : .box, from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY), color: place == .note ? "FFD84D" : "2338B8")
        if place != .box { one.words = "Before" }
        one.grow()
        if place.table {
            one.words = ""
            one.table = Cells([["Before", "B"], ["C", "D"], ["E", "F"]], head: true)
            one.arrange()
        }
        var other = Thing(.note, from: CGPoint(x: 420, y: 620), to: CGPoint(x: 560, y: 740), color: "5FE36A")
        other.words = "Another"
        let laid = place == .fresh || place == .sticky ? [other] : [other, one], first = page
        thing = one.id
        store.update(book) {
            $0.pages += [UUID(), UUID()]
            $0.things = [first.uuidString: laid]
        }
        desk = Desk()
        desk.open(book, in: store, reading: false)
        show()
        await until { view?.things.count == laid.count && desk.strip.page === view }
        await pause(0.05)
        return await begin()
    }

    /// Takes it into the hand with a tap and begins to type with a second one. What is new is typed in at once.
    private func begin() async -> Bool {
        guard let view else { return false }
        if fields().isEmpty {
            let new = place == .fresh || place == .sticky, zoom = view.canvas.zoomScale, tap = SaidTap()
            desk.pick(place == .fresh ? .text : place == .sticky ? .note : .pen)
            if holder() == nil {
                let box = things.first { $0.id == thing }?.box ?? Self.spot
                tap.at = CGPoint(x: (new ? box.minX + 20 : box.midX) * zoom, y: (new ? box.minY + 20 : box.midY) * zoom)
                let before = Set(view.things.map(\.id))
                view.perform(NSSelectorFromString("tapped:"), with: tap)
                ended()
                if new, let laid = view.things.first(where: { !before.contains($0.id) }) { thing = laid.id }
                // The finger goes up, and what it laid is a step of its own, before the first letter comes.
                await pause(0.03)
            }
            var part = CGPoint(x: 0.05, y: 0.05)
            if place == .last { part = CGPoint(x: 0.95, y: 0.95) }
            if fields().isEmpty { press(part) }
            ended()
        }
        guard let field = fields().first else { return false }
        return field.isFirstResponder
    }

    /// Types, and says whether there was a place for it.
    private func type(_ words: String) -> Bool {
        guard let view, let field = fields().first, field.isFirstResponder else { return false }
        typed = words
        field.insertText(" " + words)
        view.textViewDidChange(field)
        return true
    }

    // MARK: What has to be right at any time

    private func whole(_ what: String) {
        guard let now = store[book] else { return }
        for one in now.pages {
            for thing in now.things(one) {
                check([thing.box.minX, thing.box.minY, thing.box.width, thing.box.height].allSatisfy { $0.isFinite && abs($0) < 20_000 }, "\(what): a shape lies nowhere, \(thing.box)")
                if let table = thing.table { check(table.cells.count == table.rows && table.cells.allSatisfy { $0.count == table.columns } && table.rows > 0, "\(what): a table of \(table.rows) rows has \(table.cells.map(\.count))") }
            }
            guard let view = desk.strip.view(one) else { continue }
            let fields = view.subviews.compactMap { $0 as? UITextView }
            check(fields.count < 2, "\(what): \(fields.count) places to write on one page")
            check(fields.allSatisfy(\.isFirstResponder), "\(what): a place to write is left, without the keyboard")
            let held = view.canvas.subviews.contains { $0 is Holder }
            check(held || fields.isEmpty, "\(what): typed into what isn't in the hand")
            if fields.isEmpty { check(Set(view.things) == Set(now.things(one)), "\(what): the page shows other things than are kept") }
        }
        check(Set(now.pages.map(\.uuidString)).isSuperset(of: (now.things ?? [:]).keys), "\(what): a page that is gone still has something on it")
    }

    /// The keyboard goes, and the shape out of the hand.
    private func end() async {
        window.endEditing(true)
        view?.letGo()
        await pause(0.02)
    }

    /// Takes everything back and brings it again: each step has to change something that is seen, and the end has to be the same.
    private func back(_ what: String) async {
        await rests()
        guard let view, desk.strip.page === view else { return }
        func seen() -> String { view.things.filter { $0.kind != .text || !$0.words.isEmpty }.map { "\($0.id)\($0.box)\($0.words)\($0.color)" }.joined(separator: "|") + "\(view.pictures.map(\.box))\(view.drawing.strokes.count)\(store[book]?.wide(page) == true)" }
        let all = things, before = seen()
        var steps = 0, idle = 0
        while view.canvas.undo.canUndo, steps < 40 {
            let now = seen()
            desk.undo()
            // Usually at once, but not while something still moves: on a busy Mac that can take seconds.
            await until(4) { view.canvas.undo.canRedo }
            await until(0.3) { seen() != now }
            steps += 1
            if seen() == now { idle += 1 }
        }
        check(steps < 40, "\(what): undo never ends")
        check(idle == 0, "\(what): \(idle) of \(steps) taps on undo do nothing that is seen")
        whole("\(what), all taken back")
        for _ in 0..<steps where view.canvas.undo.canRedo {
            let now = seen()
            desk.redo()
            await until(4) { view.canvas.undo.canUndo }
            await until(0.3) { seen() != now }
        }
        check(seen() == before && Set(things) == Set(all), "\(what): after \(steps) steps back and again the page is another one")
    }

    // MARK: What happens meanwhile

    private func ai(_ work: @escaping ([Thing]) -> [Thing]) async { _ = await Editor.change(page, of: book, in: store) { _, things in (nil, work(things)) } }
    private func move(_ change: (CGRect) -> CGRect) {
        guard let holder = holder() else { return }
        let end = change(holder.frame), half = change(holder.frame.insetBy(dx: 1, dy: 1))
        holder.moved(half, false)
        holder.moved(end, true)
    }
    private func size(_ wide: Double, _ high: Double) {
        desk.strip.frame.size = CGSize(width: wide, height: high)
        desk.strip.layoutIfNeeded()
    }
    private func tell(_ name: Notification.Name) { NotificationCenter.default.post(name: name, object: UIApplication.shared) }

    static let deeds: [Deed] = {
        var all: [Deed] = [
            Deed("nothing") { _ in },
            Deed("undo", .gone) { $0.desk.undo() },
            Deed("undo and redo") { $0.desk.undo(); await $0.pause(0.05); $0.desk.redo() },
            Deed("redo") { $0.desk.redo() },
            Deed("the next page") { $0.desk.go(to: 1) },
            Deed("the last page") { $0.desk.go(to: 2) },
            Deed("glide to the next page") { $0.desk.strip.glide(to: 1) },
            Deed("remove this page", .gone) { $0.desk.removePage() },
            Deed("remove another page") { $0.desk.removePage(2) },
            // Somebody has written on it, so it stays.
            Deed("discard this page") { $0.desk.discard([$0.page]) },
            Deed("another order") { if let now = $0.store[$0.book] { $0.desk.order(now.pages.reversed()) } },
            Deed("wipe the page") { $0.desk.clearPage() },
            Deed("a photo") { $0.desk.insert($0.photo()); await $0.pause(0.4) },
            Deed("a photo at a place") { $0.desk.insert($0.photo(), at: CGPoint(x: 300, y: 300)); await $0.pause(0.4) },
            Deed("copy the page") { $0.desk.copyPage() },
            Deed("other paper") { $0.desk.lay(.dots, .gray) },
            Deed("dark paper everywhere") { $0.desk.lay(.blank, .dark, everywhere: true) },
            Deed("turn the page") { $0.desk.turn(wide: true) },
            Deed("pages below each other") { $0.desk.scroll(down: !$0.desk.strip.down); await $0.pause(0.1) },
            Deed("nearer") { $0.desk.zoom(closer: true); await $0.pause(0.3) },
            Deed("further") { $0.desk.zoom(closer: false); await $0.pause(0.3) },
            Deed("as wide as the window") { $0.desk.fitWidth(); await $0.pause(0.3) },
            Deed("the whole page") { $0.desk.showAll(); await $0.pause(0.3) },
            Deed("ruler") { $0.desk.rule() },
            Deed("only read, and back") { $0.desk.toggleStill(); await $0.pause(0.1); $0.desk.toggleStill() },
            Deed("answers") { $0.desk.togglePanel() },
            Deed("pages view") { $0.desk.toggleOverview() },
            Deed("larger") { $0.move { CGRect(x: $0.minX, y: $0.minY, width: $0.width * 1.6, height: $0.height * 1.4) } },
            Deed("smaller") { $0.move { CGRect(x: $0.minX, y: $0.minY, width: $0.width * 0.3, height: $0.height * 0.3) } },
            Deed("moved") { $0.move { $0.offsetBy(dx: 90, dy: 140) } },
            Deed("moved to the edge") { $0.move { $0.offsetBy(dx: 5000, dy: 5000) } },
            Deed("thrown away", .gone) { $0.holder()?.thrown() },
            Deed("tapped again") { $0.press(CGPoint(x: 0.1, y: 0.1)) },
            Deed("tapped elsewhere in it") { $0.press(CGPoint(x: 0.9, y: 0.9)) },
            Deed("the window turned") { $0.size(980, 700) },
            Deed("a narrow window") { $0.size(375, 700) },
            Deed("memory is short") { $0.tell(UIApplication.didReceiveMemoryWarningNotification) },
            Deed("the app is left") { one in
                let types = !one.fields().isEmpty
                one.desk.flush()
                if types { one.check(one.kept(one.typed), "the app is left while typing in \(one.place.rawValue): the words aren't kept") }
            },
            Deed("closed") { one in
                let types = !one.fields().isEmpty
                one.desk.close()
                if types { one.check(one.kept(one.typed), "closed while typing in \(one.place.rawValue): the words are gone") }
                one.desk.strip.removeFromSuperview()
                one.desk = Desk()
                one.desk.open(one.book, in: one.store, reading: false)
                one.show()
            },
            Deed("closed and shown again") { $0.desk.close(); $0.desk.open($0.book, in: $0.store, reading: false); $0.show() },
            Deed("opened in another window") { one in
                let other = Desk(), types = !one.fields().isEmpty
                other.open(one.book, in: one.store, reading: false)
                if types { one.check(one.kept(one.typed), "opened elsewhere while typing in \(one.place.rawValue): the words aren't there") }
                other.close()
            },
            Deed("the notebook deleted", .either) { $0.store.delete(.notebook($0.book)) },
            Deed("renamed") { one in one.store.update(one.book) { $0.name = "Another name" } },
            Deed("the keyboard goes") { $0.window.endEditing(true) },
            Deed("let go") { $0.view?.letGo() },
            Deed("deselected") { $0.view?.deselect() },
            Deed("the page is left") { $0.view?.leave() },
            Deed("words dropped on the page") { $0.view?.lay(words: "Dropped") },
            Deed("scrolled") { if let canvas = $0.view?.canvas { canvas.setContentOffset(CGPoint(x: canvas.contentOffset.x, y: canvas.contentOffset.y + 120), animated: false) } },
            Deed("the AI adds a note") { await $0.ai { $0 + [Thing(.note, from: CGPoint(x: 60, y: 700), to: CGPoint(x: 200, y: 800), color: "FFD84D")] } },
            Deed("the AI changes the other note") { await $0.ai { $0.map { one in var new = one; if one.words == "Another" { new.words = "From the AI" }; return new } } },
            Deed("the AI takes the other note away") { await $0.ai { $0.filter { $0.words != "Another" } } },
            Deed("the AI writes something else there", .either) { let id = $0.thing; await $0.ai { $0.map { one in
                var new = one
                if one.id == id { if let cells = one.table?.cells { new = one.filled(cells.map { $0.map { _ in "AI" } }) } else { new.words = "From the AI" } }
                return new
            } } },
            Deed("the AI takes it away", .either) { let id = $0.thing; await $0.ai { $0.filter { $0.id != id } } },
            Deed("the AI adds rows") { let id = $0.thing; await $0.ai { $0.map { one in var new = one; if one.id == id { new.addRow(); new.addRow() }; return new } } },
            Deed("the AI makes the table small", .either) { let id = $0.thing; await $0.ai { $0.map { one in
                var new = one
                if one.id == id, one.table != nil { new.table = Cells([["Only one"]], head: false); new.arrange() }
                return new
            } } },
            // Who does this puts down first what is in the hand (Comment.add), and then reads what is there.
            Deed("something is laid beside it") { $0.view?.letGo(); $0.desk.lay($0.things + [Thing(.oval, from: CGPoint(x: 60, y: 700), to: CGPoint(x: 200, y: 800), color: "C42B30")], on: $0.page) },
            Deed("something is laid on another page") { one in if let other = one.store[one.book]?.pages.last { one.desk.lay([Thing(.oval, from: CGPoint(x: 60, y: 700), to: CGPoint(x: 200, y: 800), color: "C42B30")], on: other) } },
            Deed("the AI points at something") { $0.desk.point([Remark(.note, "Look here", near: CGRect(x: 100, y: 100, width: 80, height: 30), page: $0.page, on: PKDrawing())]) },
        ]
        all += [Desk.Spot.after, .before, .last].map { spot in Deed("a page \(spot)") { $0.desk.addPage(spot) } }
        all.append(Deed("a page first") { $0.desk.addPage(.first) })
        let tools: [Tool] = [.pen, .fountain, .liner, .pencil, .brush, .marker, .eraser, .lasso, .shape, .note, .text, .laser]
        all += tools.map { tool in Deed("the tool \(tool.rawValue)") { $0.desk.pick(tool) } }
        all += [Tool.tape, .comment].map { tool in Deed("the tool \(tool.rawValue)") { $0.desk.pick(tool) } }
        // The menu with the three dots: colours first, then what can be done with it.
        all += (0..<20).map { index in Deed("choice \(index)") { let all = $0.choices(); if all.indices.contains(index) { all[index].performWithSender(nil, target: nil) } } }
        return all
    }()

    // MARK: The two checks

    /// Each deed once, while the keyboard is up.
    func each(_ place: Place) async {
        var count = 0
        for deed in Self.deeds {
            guard await fresh(place) else {
                check(false, "\(place.rawValue): nothing can be typed, before “\(deed.name)”")
                continue
            }
            let words = "Typed\(number)"
            var name = "\(place.rawValue), \(deed.name)"
            guard type(words) else {
                check(false, "\(name): the letters go nowhere")
                continue
            }
            check(desk.canUndo, "\(name): the button for undo is gray while there is something to take back")
            await pause(0.03)
            if deed.name.hasPrefix("choice"), let index = Int(deed.name.dropFirst(7)) {
                let all = choices()
                guard all.indices.contains(index) else { continue }
                name += " (\(all[index].title.isEmpty ? "a colour" : all[index].title))"
            }
            trying(name)
            count += 1
            if count == 1 { say("typing \(place.rawValue): \(view?.canvas.undo.groupingLevel ?? -1) steps are still open before the first letter") }
            await deed.work(self)
            await pause(0.05)
            whole(name)
            let still = !fields().isEmpty
            await end()
            whole("\(name), ended")
            guard store[book] != nil else { continue }
            desk.flush()
            if deed.after == .kept { check(kept(words), "\(name): what was typed is gone\(still ? "" : ", and the keyboard went by itself")") }
            if deed.after == .gone { check(!kept(words), "\(name): what was typed is still there") }
            if deed.name == "thrown away", let undo = view?.canvas.undo {
                desk.undo()
                await until(4) { undo.canRedo }
                await pause(0.1)
                check(kept(words), "\(name): one step back doesn't bring the note back with what was typed")
                desk.redo()
                await until(4) { !undo.canRedo }
                await pause(0.1)
                check(!kept(words), "\(name): thrown away again, it is still there")
            }
            await back(name)
        }
        close()
        say("typing \(place.rawValue): \(count) deeds while the keyboard was up")
    }

    /// Typed words are kept without anything else, soon after the last letter.
    func alone(_ place: Place) async {
        guard await fresh(place), type("Alone\(number)") else { return check(false, "\(place.rawValue): nothing can be typed") }
        await pause(1.3)
        check(kept("Alone\(number)"), "\(place.rawValue): a second after the last letter the words aren't kept yet")
        check(!fields().isEmpty, "\(place.rawValue): the keyboard went by itself")
        // For undo it is one step all the same.
        check(type("Later\(number)"), "\(place.rawValue): typing doesn't go on")
        desk.undo()
        await pause(0.05)
        check(!kept("Alone\(number)") && !kept("Later\(number)"), "\(place.rawValue): undo doesn't take back what was typed")
        await end()
        whole("\(place.rawValue), alone")
        close()
    }

    /// A tap with the tool for words, and then none come.
    func begun() async {
        for way in ["the keyboard goes", "undo", "only blanks", "another page", "closed"] {
            guard await fresh(.fresh), let view else { return check(false, "begun: nothing can be typed") }
            check(desk.canUndo, "begun, \(way): undo is gray while a place for words is open")
            switch way {
            case "undo": desk.undo(); await pause(0.05)
            case "only blanks": _ = type("  "); await end()
            case "another page": desk.go(to: 1); await pause(0.3)
            case "closed":
                // As in the app, where its view leaves the window together with it.
                desk.close()
                desk.strip.removeFromSuperview()
                await pause(0.1)
            default: await end()
            }
            check(fields().isEmpty, "begun, \(way): the place for words stays")
            check(things.count == 1, "begun, \(way): \(things.count) things are kept instead of 1")
            check(view.things.count < 2, "begun, \(way): something that nobody sees stays on the page")
            if way != "closed" { check(!view.canvas.undo.canUndo, "begun, \(way): there is a step for nothing") }
        }
        close()
    }

    /// Several deeds in a row, with typing in between, by chance.
    func many(_ seed: Int, _ rounds: Int, _ seconds: Double = 120) async {
        var state = UInt64(seed) &* 0x9E37_79B9_7F4A_7C15
        func up(_ count: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(max(count, 1)))
        }
        let begun = Date.now
        var count = 0
        for round in 1...max(rounds, 1) where Date.now.timeIntervalSince(begun) < seconds {
            let place = Place.allCases[up(Place.allCases.count)]
            guard await fresh(place) else { continue }
            var names: [String] = []
            for _ in 0..<(2 + up(4)) {
                if fields().isEmpty, view != nil, desk.strip.page === view { _ = await begin() }
                _ = type("Typed\(number)")
                let deed = Self.deeds[up(Self.deeds.count)]
                names.append(deed.name)
                trying("round \(round), \(place.rawValue): \(names.joined(separator: ", "))")
                await deed.work(self)
                ended()
                count += 1
                if up(3) == 0 { await pause(0.06) }
                whole("round \(round), \(place.rawValue), \(names.joined(separator: ", "))")
                if store[book] == nil { break }
            }
            await end()
            whole("round \(round), \(place.rawValue), \(names.joined(separator: ", ")), ended")
            if store[book] != nil { await back("round \(round), \(place.rawValue), \(names.joined(separator: ", "))") }
        }
        close()
        say("typing by chance, seed \(seed): \(count) deeds")
    }
}

@MainActor
final class TypingTests: NightCase {
    private func run(_ work: (Meanwhile) async -> Void) async throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "an iPhone only shows notebooks")
        empty()
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first)
        var told = 0
        await work(Meanwhile(Store(), in: window, say: { Night.note($0) }, check: { right, what in
            guard !right else { return }
            told += 1
            if told < 40 { XCTFail(what) }
        }, trying: { Night.trying($0) }))
    }

    func testTypingInANote() async throws { try await run { await $0.alone(.note); await $0.each(.note) } }
    func testTypingWords() async throws { try await run { await $0.alone(.words); await $0.each(.words) } }
    func testTypingInANewNote() async throws { try await run { await $0.alone(.sticky); await $0.each(.sticky) } }
    func testTypingNewWords() async throws { try await run { await $0.begun(); await $0.alone(.fresh); await $0.each(.fresh) } }
    func testTypingInARectangle() async throws { try await run { await $0.alone(.box); await $0.each(.box) } }
    func testTypingInATable() async throws { try await run { await $0.alone(.cell); await $0.each(.cell) } }
    func testTypingInTheLastCell() async throws { try await run { await $0.alone(.last); await $0.each(.last) } }
    func testTypingByChance() async throws { try await run { await $0.many(Int(Night.seed % 100_000), 400, 180) } }
}
