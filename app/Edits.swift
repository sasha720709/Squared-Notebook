import PencilKit
import UIKit

/// What an edit of the AI has changed on one page, so that exactly this can be taken back later, whatever was written since.
struct Edit {
    let page: UUID
    /// What was laid there, and what was there before it was changed or taken away.
    var added: Set<UUID> = []
    var old: [(at: Int, thing: Thing)] = []
    /// The ink that went, and where it is now if it was moved.
    var gone: [PKStroke] = []
    var new: [PKStroke] = []

    var empty: Bool { added.isEmpty && old.isEmpty && gone.isEmpty && new.isEmpty }

    /// Lines that are found again by when they were drawn, also after they were saved and read again. Comparing each with
    /// each would take seconds on a full page.
    private struct Known {
        private var all: [Int: [(count: Int, box: CGRect)]] = [:]

        init(_ strokes: [PKStroke]) { for one in strokes { all[Self.date(one), default: []].append((one.path.count, one.renderBounds)) } }

        private static func date(_ one: PKStroke) -> Int { Int((one.path.creationDate.timeIntervalSinceReferenceDate * 100).rounded()) }

        func holds(_ one: PKStroke) -> Bool {
            let date = Self.date(one), near = (-1...1).flatMap { all[date + $0] ?? [] }
            guard !near.isEmpty else { return false }
            let count = one.path.count, box = one.renderBounds
            return near.contains { $0.count == count && abs($0.box.minX - box.minX) < 1.5 && abs($0.box.minY - box.minY) < 1.5 && abs($0.box.maxX - box.maxX) < 1.5 }
        }
    }

    func back(_ drawing: PKDrawing, _ things: [Thing]) -> (ink: PKDrawing?, things: [Thing]?) {
        var all = things.filter { !added.contains($0.id) }
        for (at, thing) in old.sorted(by: { $0.at < $1.at }) {
            if let here = all.firstIndex(where: { $0.id == thing.id }) { all[here] = thing } else { all.insert(thing, at: min(at, all.count)) }
        }
        guard !gone.isEmpty || !new.isEmpty else { return (nil, all == things ? nil : all) }
        let moved = Known(new), strokes = drawing.strokes.filter { !moved.holds($0) }, there = Known(strokes)
        return (PKDrawing(strokes: strokes + gone.filter { !there.holds($0) }), all == things ? nil : all)
    }
}

/// Changes a page, whether it is on the screen, further away in the open notebook, or closed.
@MainActor
enum Editor {
    /// Returns false if somebody writes there all the time, or the page is gone.
    static func change(_ page: UUID, of book: UUID, in store: Store, _ work: (PKDrawing, [Thing]) -> (ink: PKDrawing?, things: [Thing]?)) async -> Bool {
        let desk = Desk.opened.last { $0.notebook == book }
        if desk?.reading == true { return false }
        if let desk, let view = desk.strip.view(page) {
            guard await view.rests(), desk.strip.view(page) === view, view.id == page else { return false }
            view.edit(work)
            desk.flush()
            return true
        }
        desk?.flush()
        guard let now = store[book], now.pages.contains(page) else { return false }
        let new = work(Disk.queue.sync { Disk.drawing(book, page) }, now.things(page))
        if let ink = new.ink {
            guard (try? Disk.queue.sync(execute: { try Disk.write(Ink.fit(ink, dark: false).dataRepresentation(), to: Disk.ink(book, page)) })) != nil else { return false }
        }
        if let things = new.things {
            if let desk { desk.setThings(things, on: page) } else {
                store.update(book) {
                    var all = $0.things ?? [:]
                    all[page.uuidString] = things.isEmpty ? nil : things
                    $0.things = all.isEmpty ? nil : all
                }
            }
        }
        store.touch(book)
        store.settle()
        return true
    }
}

extension Shelf {
    nonisolated static let edits: [String: Any] = {
        func number(_ about: String) -> [String: Any] { ["type": "integer", "description": about] }
        func text(_ about: String) -> [String: Any] { ["type": "string", "description": about] }
        func list(_ about: String, _ properties: [String: Any], _ required: [String]) -> [String: Any] {
            ["type": "array", "description": about, "items": ["type": "object", "properties": properties, "required": required] as [String: Any]]
        }
        let rows: [String: Any] = ["type": "array", "items": ["type": "array", "items": ["type": "string"]] as [String: Any], "description": "For a table: its rows from the top, each with all of its cells. \"\" is an empty cell, for the user to fill in"]
        let place: [String: Any] = [
            "left": number("The left edge, in pixels of the newest picture of the page"), "top": number("Its upper edge"), "right": number("Its right edge"), "bottom": number("Its lower edge"),
        ]
        let looks: [String: Any] = [
            "words": text("What it says. Plain text without LaTeX or Markdown: write formulas like x²/2 or √2"), "rows": rows,
            "head": ["type": "boolean", "description": "For a table: whether its first row names the columns"] as [String: Any],
            "size": ["type": "string", "enum": Size.allCases.map(\.rawValue), "description": "How large the words are. normal is as large as handwriting"] as [String: Any],
            "colour": ["type": "string", "enum": Dye.allCases.map(\.rawValue), "description": "Leave it out for the usual one"] as [String: Any],
        ]
        return ["name": "edit", "description": "Changes the open page itself: adds texts, tables, comments, notes and shapes, changes or removes what lies there, and erases or moves handwriting. Everything for one wish in one call. Afterwards you see the page as it has become.", "input_schema": ["type": "object", "properties": [
            "add": list("New things. The app moves texts, tables and notes a little if something is written there already. Shapes, arrows and comments go exactly where you say.", [
                "kind": ["type": "string", "enum": Laid.allCases.filter { $0 != .handwriting || !Edition.store }.map(\.rawValue), "description": "text is words on the page;\(Edition.store ? "" : " handwriting is the same in the user's own hand, as ink, only where they ask for their handwriting;") comment a small sign that opens when it is tapped; note a coloured sheet; circle, box and diamond are outlines, around something or with words in them"] as [String: Any],
            ].merging(place) { $1 }.merging(looks) { $1 }.merging(["left": number("The left edge, in pixels of the newest picture of the page. An arrow or a line begins at left and top, and ends at right and bottom")]) { $1 }, ["kind", "left", "top", "right", "bottom"]),
            "change": list("Things that are there already, by their tag. Say only what becomes different.", ["item": text("Its tag, such as t3f2a")].merging(place) { $1 }.merging(looks) { $1 }, ["item"]),
            "remove": ["type": "array", "items": ["type": "string"], "description": "The tags of things to take away"] as [String: Any],
            "erase": list("Places whose handwriting goes away: the strokes that lie in there. As narrow as possible.", place, ["left", "top", "right", "bottom"]),
            "move": list("Places whose handwriting and things are moved, such as to make room.", place.merging(["across": number("By how many pixels to the right. Below zero to the left"), "down": number("By how many pixels down. Below zero up")]) { $1 }, ["left", "top", "right", "bottom", "across", "down"]),
            "new_page": ["type": "boolean", "description": "Makes an empty page behind the present one and adds everything there, if it doesn't fit here or the user wants it. Its places count as on this page"] as [String: Any],
        ] as [String: Any]] as [String: Any]]
    }()

    enum Laid: String, CaseIterable { case text, handwriting, table, comment, note, circle, box, diamond, arrow, line }
    enum Size: String, CaseIterable {
        case small, normal, large
        var letters: Double { switch self { case .small: 15; case .normal: 20; case .large: 30 } }
    }
    enum Dye: String, CaseIterable {
        case black, blue, red, green, orange, purple, gray
        var hex: String { switch self { case .black: "000000"; case .blue: "2338B8"; case .red: "C42B30"; case .green: "1E8A4C"; case .orange: "E07A10"; case .purple: "7A3EB1"; case .gray: "6B7280" } }
        /// For a note: the paper, not the words.
        var light: String { switch self { case .green: "5FE36A"; case .red, .purple: "FF7AB8"; case .blue, .gray: "5CC8FF"; case .orange: "FFA23A"; case .black: Ink.lights[0] } }
    }

    nonisolated private static func tag(_ thing: Thing) -> String { "t" + thing.id.uuidString.prefix(6).lowercased() }

    /// What can be changed on a page besides the handwriting, for the AI. Empty if there is nothing.
    static func laid(_ things: [Thing], _ sight: Sight) -> String {
        let lines = things.filter { $0.tape == nil }.prefix(60).map { one -> String in
            let kind = one.comment.map { "comment by " + ($0.teacher ? "the teacher" : $0.writer.lowercased()) } ?? (one.table != nil ? "table" : one.kind == .oval ? "circle" : one.kind.rawValue)
            let box = sight.pixels(one.box), words = one.words.prefix(one.table == nil ? 300 : 1500)
            return "[\(tag(one))] \(kind), left \(Int(box.minX)), top \(Int(box.minY)), right \(Int(box.maxX)), bottom \(Int(box.maxY))" + (words.isEmpty ? "" : ":\n\(words)")
        }
        return lines.isEmpty ? "" : "What lies on this page besides the handwriting, with the tags for edit:\n" + lines.joined(separator: "\n")
    }

    /// The page that it was shown last, and what lies on it.
    var seenNow: Sight? { proofs?.sight ?? sight }

    /// For the question: nothing if it can't change the page.
    var onPage: String {
        guard !Phone.here, let sight, let book = id.flatMap({ store[$0] }), book.pages.contains(sight.page) else { return "" }
        return Self.laid(book.things(sight.page), sight)
    }

    // MARK: Doing it

    func edit(_ input: [String: Any]) async -> String {
        guard !Phone.here else { return "On an iPhone the pages are only read." }
        guard var sight = seenNow, let id, let book = store[id], book.pages.contains(sight.page) else { return "This page isn't there any more." }
        let desk = Desk.opened.last { $0.notebook == id }
        func all(_ key: String) -> [[String: Any]] { input[key] as? [[String: Any]] ?? [] }
        func edges(_ one: [String: Any]) -> [Double]? {
            let found = ["left", "top", "right", "bottom"].compactMap { (one[$0] as? NSNumber)?.doubleValue }
            return found.count == 4 ? found : nil
        }
        func spot(_ one: [String: Any]) -> CGRect? { edges(one).flatMap { sight.place(left: $0[0], top: $0[1], right: $0[2], bottom: $0[3]) } }
        var fresh: UUID?
        if input["new_page"] as? Bool == true {
            guard let desk, !book.isBoard else { return "No page can be added here." }
            guard !all("add").isEmpty else { return "Say what to add to the new page." }
            desk.addPage(.after)
            guard let now = store[id], let new = now.pages.first(where: { !book.pages.contains($0) }) else { return "No page could be added." }
            fresh = new
            sight = Sight(page: new, area: now.area(new), size: sight.size)
            await settled()
        }
        if OwnHand.offered, all("add").contains(where: { $0["kind"] as? String == Laid.handwriting.rawValue }) {
            await OwnHand.shared.ready()
            await desk?.meet()
        }
        let page = sight.page, size = book.size(page), part = book.isBoard ? max(sight.area.width / Paper.size.width, 0.3) : 1
        let shade = desk?.shade ?? Ink.all[0], squared = !book.isBoard && !book.isCanvas && book.print(page) == nil && book.sheet(page) == .squares
        let tone = desk?.strip.view(page)?.tone
        var edit = Edit(page: page), said: [String] = []
        let done = await Editor.change(page, of: id, in: store) { drawing, before in
            // It may be tried only once: what was said before doesn't count.
            (edit, said) = (Edit(page: page), [])
            var strokes = drawing.strokes, things = before
            // How far each line reaches, and where a long one runs: asked for a thousand places, and looked up only once.
            var bounds = strokes.map(\.renderBounds), trails: [Int: [CGPoint]] = [:]
            let pictures = fresh == nil ? book.pictures(page).map(\.box) : []

            func inside(_ box: CGRect) -> [Int] {
                let wide = box.insetBy(dx: -4, dy: -4)
                return bounds.indices.filter { wide.contains(bounds[$0].middle) && bounds[$0].width < box.width * 1.5 + 14 && bounds[$0].height < box.height * 1.5 + 14 }
            }
            func keep(_ at: Int) {
                let thing = things[at]
                guard !edit.added.contains(thing.id), !edit.old.contains(where: { $0.thing.id == thing.id }) else { return }
                edit.old.append((before.firstIndex { $0.id == thing.id } ?? at, thing))
            }
            func find(_ tag: Any?) -> Int? {
                let tag = Self.words(tag).trimmingCharacters(in: CharacterSet(charactersIn: "[] ")).lowercased()
                return things.firstIndex { Self.tag($0) == tag }
            }

            for one in all("erase") {
                guard let box = spot(one) else { said.append("Not erased: the place is outside of the picture."); continue }
                let here = Set(inside(box)), rest = strokes.indices.filter { !here.contains($0) }
                edit.gone += here.sorted().map { strokes[$0] }
                (strokes, bounds) = (rest.map { strokes[$0] }, rest.map { bounds[$0] })
                said.append(here.isEmpty ? "Nothing is written by hand where you wanted to erase." : "Erased: \(here.count) strokes.")
            }
            /// What was moved, as it was before. It may be moved more than once.
            var still: [Int: PKStroke] = [:]
            for one in all("move") {
                guard let box = spot(one), let across = (one["across"] as? NSNumber)?.doubleValue, let down = (one["down"] as? NSNumber)?.doubleValue else { said.append("Not moved: a place inside the picture, across and down are needed."); continue }
                let here = inside(box), on = things.indices.filter { things[$0].tape == nil && box.contains(things[$0].box.middle) }
                let whole = (here.map { bounds[$0] } + on.map { things[$0].box }).reduce(CGRect.null) { $0.union($1) }
                guard !whole.isNull else { said.append("Nothing is there to be moved."); continue }
                // All of it stays on the page.
                let by = sight.step(across, down), x = min(max(by.x, -whole.minX), max(size.width - whole.maxX, 0)), y = min(max(by.y, -whole.minY), max(size.height - whole.maxY, 0))
                for at in here {
                    if still[at] == nil { still[at] = strokes[at] }
                    strokes[at].transform = strokes[at].transform.concatenating(CGAffineTransform(translationX: x, y: y))
                    bounds[at] = bounds[at].offsetBy(dx: x, dy: y)
                }
                for at in on {
                    keep(at)
                    things[at].box = things[at].box.offsetBy(dx: x, dy: y)
                }
                said.append("Moved: \(here.count) strokes and \(on.count) things." + (abs(x - by.x) + abs(y - by.y) > 2 ? " Not as far as you said: the page ends there." : ""))
            }
            for (at, was) in still.sorted(by: { $0.key < $1.key }) {
                edit.gone.append(was)
                edit.new.append(strokes[at])
            }
            for tag in input["remove"] as? [Any] ?? [] {
                guard let at = find(tag) else { said.append("\(Self.words(tag)): not removed, nothing has this tag."); continue }
                keep(at)
                edit.added.remove(things[at].id)
                things.remove(at: at)
                said.append("\(Self.words(tag)): removed.")
            }

            /// Whether nothing is written or lies there. A large line, such as a frame around it all, doesn't count inside.
            /// - Parameter air: how far from handwriting it stays.
            func free(_ box: CGRect, but own: UUID? = nil, air: Double, printed: Bool) -> Bool {
                let round = box.insetBy(dx: -8 * part, dy: -8 * part), box = box.insetBy(dx: -air, dy: -air)
                if things.contains(where: { $0.id != own && $0.comment == nil && !($0.bare == true && $0.table == nil && $0.box.contains(box)) && $0.box.intersects(round) }) { return false }
                if pictures.contains(where: { $0.intersects(box) }) { return false }
                if printed, let tone, !tone.empty(box) { return false }
                return !bounds.indices.contains { at in
                    guard bounds[at].intersects(box) else { return false }
                    if bounds[at].width < 30, bounds[at].height < 30 { return true }
                    let trail = trails[at] ?? strokes[at].path.interpolatedPoints(by: .distance(6)).map { $0.location.applying(strokes[at].transform) }
                    trails[at] = trail
                    return trail.contains { box.contains($0) }
                }
            }
            /// The nearest place where it hides nothing.
            func settle(_ thing: inout Thing, printed: Bool) -> Bool {
                let room = book.isBoard ? CGRect(origin: .zero, size: size) : CGRect(origin: .zero, size: size).insetBy(dx: 12, dy: 12), step = 20 * part, box = thing.box
                guard box.width <= room.width, box.height <= room.height else { return false }
                func within(_ at: CGPoint) -> CGPoint { CGPoint(x: min(max(at.x, room.minX), room.maxX - box.width), y: min(max(at.y, room.minY), room.maxY - box.height)) }
                let start = within(box.origin)
                var ways = (-60...60).flatMap { y in [0, -2, 2, -5, 5, -10, 10, -16, 16].map { CGPoint(x: Double($0) * step, y: Double(y) * step) } }
                ways.sort { hypot($0.x * 1.5, $0.y) < hypot($1.x * 1.5, $1.y) }
                for way in ways {
                    let at = within(CGPoint(x: start.x + way.x, y: start.y + way.y))
                    if free(CGRect(origin: at, size: box.size), but: thing.id, air: thing.kind == .text ? -3 : 10 * part, printed: printed) {
                        thing.box.origin = at
                        return true
                    }
                }
                return false
            }
            func letters(_ one: [String: Any]) -> Double? { (one["size"] as? String).flatMap(Size.init).map { $0.letters * part } }
            func colour(_ one: [String: Any]) -> Dye? { (one["colour"] as? String).flatMap(Dye.init) }
            func rows(_ one: [String: Any]) -> [[String]]? {
                (one["rows"] as? [[Any]]).map { $0.map { $0.map { Plain.words(Self.words($0 as? String ?? ($0 as? NSNumber)?.stringValue)) } } }.flatMap { $0.contains { !$0.isEmpty } ? $0 : nil }
            }
            func place(_ thing: Thing) -> String {
                let box = sight.pixels(thing.box)
                return "left \(Int(box.minX)), top \(Int(box.minY)), right \(Int(box.maxX)), bottom \(Int(box.maxY))"
            }
            func square(_ thing: inout Thing) {
                guard squared else { return }
                thing.square()
                thing.box.origin = CGPoint(x: (thing.box.minX / 20).rounded() * 20, y: (thing.box.minY / 20).rounded() * 20)
            }

            for one in all("change") {
                let tag = Self.words(one["item"])
                guard let at = find(one["item"]) else { said.append("\(tag): not changed, nothing has this tag."); continue }
                guard things[at].comment?.teacher != true else { said.append("\(tag): what the teacher wrote can't be changed."); continue }
                var new = things[at]
                let to = spot(one), words = (one["words"] as? String).map { Plain.words($0) }
                if let dye = colour(one) { new.color = new.kind == .note ? dye.light : dye.hex }
                if let letters = letters(one) { new.letters = letters }
                if new.table != nil {
                    let cells = rows(one) ?? new.table?.cells ?? [], head = one["head"] as? Bool ?? new.table?.head ?? true
                    if let table = Cells(cells, head: head) {
                        let other = Thing(table, at: to?.origin ?? new.box.origin, wide: to?.width ?? new.box.width, most: size.width - 24, letters: new.letters, color: new.color)
                        (new.table, new.words, new.box) = (other.table, other.words, other.box)
                        square(&new)
                    }
                } else if new.kind == .text {
                    if let to { new.box.origin = to.origin }
                    if words != nil || one["size"] != nil {
                        new.words = Self.wrapped(words ?? new.words, to.map { max($0.width, 60 * part) } ?? max(new.box.width, 200 * part), new.letters)
                        new.grow()
                    }
                } else {
                    if let words { new.words = words }
                    if let to, new.comment != nil { new.box.origin = CGPoint(x: to.minX, y: to.maxY - new.box.height) } else if let to, !new.kind.thin { new.box = to } else if let ends = edges(one) {
                        let a = sight.point(ends[0], ends[1]), b = sight.point(ends[2], ends[3]), other = Thing(new.kind, from: a, to: b, color: new.color)
                        (new.box, new.from, new.to) = (other.box, other.from, other.to)
                    }
                }
                // All of it stays on the page.
                new.box.origin = CGPoint(x: min(max(new.box.minX, 0), max(size.width - new.box.width, 0)), y: min(max(new.box.minY, 0), max(size.height - new.box.height, 0)))
                guard new != things[at] else { said.append("\(tag): it is so already."); continue }
                keep(at)
                things[at] = new
                said.append("\(tag): changed, now \(place(new)).")
            }

            for one in all("add").prefix(60) {
                guard let kind = (one["kind"] as? String).flatMap(Laid.init), let ends = edges(one) else { said.append("Something wasn't added: it needs kind, left, top, right and bottom."); continue }
                let words = Plain.words(Self.words(one["words"])), hex = colour(one)?.hex
                guard let box = spot(one) ?? (kind == .line || kind == .arrow ? CGRect.zero : nil) else { said.append("A \(kind.rawValue) wasn't added: its place is outside of the picture of \(sight.words) pixels."); continue }
                var new: Thing, settles = false, printed = false
                switch kind {
                case .handwriting:
                    guard !words.isEmpty else { said.append("Handwriting without words wasn't added."); continue }
                    guard OwnHand.offered, let hand = OwnHand.shared.hand(for: words, in: id) else { said.append("Not written: the app doesn't know the user's handwriting yet. It learns it from a few lines that they have written in a notebook. Tell them."); continue }
                    let missing = hand.missing(words)
                    guard missing.isEmpty else { said.append("Not written: these signs can't be written by hand here: \(missing.joined(separator: " ")). Say it without them."); continue }
                    let tall = hand.usual * part * ((one["size"] as? String) == "small" ? 0.8 : (one["size"] as? String) == "large" ? 1.5 : 1), gap = Hand.gap(tall / part) * part
                    let ink = hand.ink(words, within: min(max(box.width, 120 * part), size.width - 24), tall: tall, gap: gap, pen: Pen.width(.pen) * part, color: Ink.color(hex ?? shade))
                    guard ink.lines > 0 else { continue }
                    // Its place is looked for as that of a text.
                    var thing = Thing(.text, from: box.origin, to: CGPoint(x: box.minX + ink.width, y: box.minY + Double(ink.lines) * gap + tall), color: shade)
                    thing.box = CGRect(x: box.minX, y: box.minY, width: ink.width, height: Double(ink.lines) * gap + tall)
                    if Hand.isRight(words) { thing.box.origin.x = box.maxX - ink.width }
                    if squared { thing.box.origin.y = (thing.box.minY / 20).rounded() * 20 }
                    let wanted = thing.box.origin
                    guard settle(&thing, printed: true) else {
                        let need = sight.pixels(thing.box)
                        said.append("Not written: there is no free place of \(Int(need.width)) × \(Int(need.height)) pixels on this page. Use new_page, or make it smaller.")
                        continue
                    }
                    let new = ink.strokes.map { stroke in
                        var stroke = stroke
                        stroke.transform = CGAffineTransform(translationX: thing.box.minX, y: thing.box.minY + gap)
                        return stroke
                    }
                    edit.new += new
                    strokes += new
                    bounds += new.map(\.renderBounds)
                    said.append("Written by hand, \(place(thing))." + (hypot(thing.box.minX - wanted.x, thing.box.minY - wanted.y) > 24 * part ? " It was moved to where nothing is written." : ""))
                    continue
                case .text:
                    guard !words.isEmpty else { said.append("A text without words wasn't added."); continue }
                    new = Thing(.text, from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY), color: hex ?? shade)
                    new.letters = letters(one) ?? Size.normal.letters * part
                    new.words = Self.wrapped(words, min(max(box.width, 60 * part), size.width - 24), new.letters)
                    new.grow()
                    // Hebrew and Arabic end where they were meant to begin.
                    if new.side == .right { new.box.origin.x = box.maxX - new.box.width }
                    settles = true
                case .table:
                    guard let table = rows(one).flatMap({ Cells($0, head: one["head"] as? Bool ?? true) }) else { said.append("A table without rows wasn't added."); continue }
                    new = Thing(table, at: box.origin, wide: box.width > 60 * part ? box.width : nil, most: size.width - 24, letters: letters(one) ?? Size.normal.letters * part, color: hex ?? shade)
                    square(&new)
                    (settles, printed) = (true, true)
                case .comment:
                    guard !words.isEmpty else { said.append("A comment without words wasn't added."); continue }
                    let sign = Thing.pin * part
                    var tip = Thing.tip(CGPoint(x: box.maxX, y: box.minY + sign / 2), on: size)
                    while tip.x < size.width - 2 * sign, things.contains(where: { $0.comment != nil && hypot($0.tip.x - tip.x, $0.tip.y - tip.y) < sign * 0.7 }) { tip.x += sign + 4 }
                    new = Thing(Comment(by: .ai), words, at: tip, size: sign)
                case .note:
                    guard !words.isEmpty else { said.append("A note without words wasn't added."); continue }
                    new = Thing(.note, from: box.origin, to: CGPoint(x: box.minX + max(box.width, 120 * part), y: box.minY + max(box.height, 80 * part)), color: colour(one)?.light ?? Ink.lights[0])
                    new.letters = letters(one) ?? 18 * part
                    (new.words, settles, printed) = (words, true, true)
                case .circle, .box, .diamond:
                    var box = box
                    if words.isEmpty {
                        // Around what is written there, and not through it.
                        let here = inside(box).map { bounds[$0] }.reduce(CGRect.null) { $0.union($1) }
                        if !here.isNull { box = kind == .box ? here.insetBy(dx: -8, dy: -8) : here.insetBy(dx: -here.width * 0.16 - 10, dy: -here.height * 0.16 - 8) }
                    }
                    new = Thing(kind == .circle ? .oval : kind == .box ? .box : .diamond, from: box.origin, to: CGPoint(x: box.maxX, y: box.maxY), color: hex ?? (words.isEmpty ? Dye.red.hex : shade), bare: true)
                    (new.words, new.letters) = (words, letters(one) ?? Size.normal.letters * part)
                case .arrow, .line:
                    new = Thing(kind == .arrow ? .arrow : .line, from: sight.point(ends[0], ends[1]), to: sight.point(ends[2], ends[3]), color: hex ?? shade)
                }
                let wanted = new.box.origin
                if settles, !settle(&new, printed: printed) {
                    let need = sight.pixels(new.box)
                    said.append("A \(kind.rawValue) wasn't added: there is no free place of \(Int(need.width)) × \(Int(need.height)) pixels on this page. Use new_page, or make it smaller.")
                    continue
                }
                edit.added.insert(new.id)
                things.append(new)
                said.append("[\(Self.tag(new))] \(kind.rawValue) added, \(place(new))." + (hypot(new.box.minX - wanted.x, new.box.minY - wanted.y) > 24 * part ? " It was moved to where nothing is written." : ""))
            }
            return (edit.gone.isEmpty && edit.new.isEmpty ? nil : PKDrawing(strokes: strokes), things == before ? nil : things)
        }
        let all = said.joined(separator: "\n")
        guard done, !edit.empty else {
            if let fresh { desk?.discard([fresh]) }
            return done ? (all.isEmpty ? "Nothing was asked for." : all) : "Nothing was changed: the user is writing there right now. Try it once more."
        }
        tell([edit], fresh.map { [$0] } ?? [], id)
        return await all + shows(page, id, sight)
    }

    /// A page that has just been made comes in from the side.
    private func settled() async { try? await Task.sleep(for: .seconds(0.6)) }

    /// One line below the answer, for everything that was changed on the pages for it. It takes all of that back.
    func tell(_ edits: [Edit], _ pages: [UUID], _ book: UUID) {
        let edits = (proofs?.edits ?? []) + edits, pages = (proofs?.fresh ?? []) + pages, store = store
        let deed = Deed(sign: "square.and.pencil", text: String(localized: "Changed the page"), instead: proofs?.edited) {
            Task { @MainActor in
                for edit in edits.reversed() { _ = await Editor.change(edit.page, of: book, in: store) { edit.back($0, $1) } }
                Desk.opened.last { $0.notebook == book }?.discard(pages)
            }
        }
        if let proofs { (proofs.edits, proofs.fresh, proofs.edited) = (edits, pages, deed.id) }
        did(deed)
    }

    /// The page as it is now goes along with the answer of the tool, so that it can put right what went wrong.
    private func shows(_ page: UUID, _ id: UUID, _ sight: Sight) async -> String {
        guard let proofs, let book = store[id] else { return "" }
        let now = Sight(page: page, area: book.area(page), thousand: sight.size == CGSize(width: 1000, height: 1000)), area = now.area, scale = Sight.scale(area)
        proofs.sight = now
        proofs.looks += 1
        guard proofs.looks <= 4 else { return "\nYou have looked at it often enough. Answer now." }
        proofs.add(await Studio.ask {
            let size = CGSize(width: area.width * scale, height: area.height * scale), picture = Export.picture(book, page, scale: scale)
            return Desk.render(size) { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
        })
        return "\nYou see the page as it is now, \(now.words) pixels. If something overlaps, is cut off or in the wrong place, put it right with edit. Otherwise answer now, in one short sentence."
    }

    /// Breaks lines so that none is wider than this. Words that were broken by hand stay so.
    nonisolated static func wrapped(_ words: String, _ wide: Double, _ letters: Double) -> String {
        let font = UIFont.systemFont(ofSize: letters)
        func long(_ text: String) -> Double { (text as NSString).size(withAttributes: [.font: font]).width }
        return words.components(separatedBy: "\n").map { line in
            guard long(line) > wide else { return line }
            var lines: [String] = [], now = ""
            for word in line.split(separator: " ", omittingEmptySubsequences: false) {
                let next = now.isEmpty ? String(word) : now + " " + word
                if !now.isEmpty, long(next) > wide { lines.append(now); now = String(word) } else { now = next }
            }
            return (lines + [now]).joined(separator: "\n")
        }.joined(separator: "\n")
    }

    // MARK: Whole pages, such as a worksheet

    /// Lays what was typed into the open notebook, as pages to write on.
    func lay(_ typed: Typed, _ set: Typeset.Made, behind last: UUID? = nil) async throws -> [UUID] {
        guard let id, store[id] != nil else { throw Trouble(text: "This page isn't there any more.") }
        let new = try await Papers.take(set.pdf, into: id)
        if let desk = Desk.opened.last(where: { $0.notebook == id }) { desk.add(new, behind: last) } else {
            store.update(id) {
                let at = last.flatMap($0.pages.firstIndex) ?? min(max($0.open, 0), $0.pages.count - 1)
                $0.lay(new, at: at + 1)
            }
        }
        return new.map(\.page)
    }
}

extension Sight {
    /// A place on the page as one in the picture.
    func pixels(_ box: CGRect) -> CGRect {
        let across = size.width / area.width, down = size.height / area.height
        return CGRect(x: (box.minX - area.minX) * across, y: (box.minY - area.minY) * down, width: box.width * across, height: box.height * down)
    }

    /// A point of the picture as one on the page, which it never leaves.
    func point(_ x: Double, _ y: Double) -> CGPoint {
        let by = step(x, y)
        return CGPoint(x: min(max(area.minX + by.x, area.minX + 4), area.maxX - 4), y: min(max(area.minY + by.y, area.minY + 4), area.maxY - 4))
    }

    /// So far in the picture, and so far on the page.
    func step(_ across: Double, _ down: Double) -> CGPoint { CGPoint(x: across * area.width / size.width, y: down * area.height / size.height) }
}

private extension CGRect {
    var middle: CGPoint { CGPoint(x: midX, y: midY) }
}
