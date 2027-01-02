import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// The AI works on the page itself: a made-up one calls `edit`. LOOK at the pictures.
    func edits() async {
        Key.allow(.claude, true)
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        let cloud = Cloud(store), reading = Reading(store), stage = Stage()
        Stage.now = stage
        func notes(_ lines: Int) -> PKDrawing {
            var all: [PKStroke] = []
            for line in 0..<lines {
                for word in 0..<(line % 3 + 4) {
                    let x = 60 + Double(word) * 84, y = 90 + Double(line) * 60, wide = 46 + Double((word * 7 + line * 5) % 24)
                    all.append(PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<24).map { step in
                        let part = Double(step) / 23
                        return PKStrokePoint(location: CGPoint(x: x + part * wide, y: y + sin(part * wide / 3.4) * 9), timeOffset: part, size: CGSize(width: 2.8, height: 2.8), opacity: 1, force: 1, azimuth: 0, altitude: 1)
                    }, creationDate: Date(timeIntervalSinceReferenceDate: 700_000_000 + Double(all.count) * 0.7))))
                }
            }
            return PKDrawing(strokes: all)
        }
        func sum(_ drawing: PKDrawing) -> Int { Int(drawing.strokes.reduce(0) { $0 + $1.renderBounds.midX * 3 + $1.renderBounds.midY }) }
        func results() -> [[[String: Any]]] { (stage.heard.last ?? []).flatMap { $0["content"] as? [[String: Any]] ?? [] }.filter { $0["type"] as? String == "tool_result" }.map { $0["content"] as? [[String: Any]] ?? [] } }
        /// One question, with what the AI does for it.
        func ask(_ name: String, _ chat: Chat, _ calls: [(String, [String: Any])]) async {
            guard let book = desk.notebook else { return }
            stage.script = calls.map { ("", [$0]) } + [("Done.", [])]
            let shelf = Shelf(store: store, cloud: cloud, reading: reading, id: book)
            chat.ask(Turn(text: name), page: Task { Data() }, sight: desk.sight(), along: [], shelf: shelf)
            for _ in 0..<160 where chat.busy { await wait(0.25) }
            check(!chat.busy, "\(name): it never ended")
            for result in results() {
                say("\(name): " + (result.first?["text"] as? String ?? "").replacingOccurrences(of: "\n", with: " / ").prefix(900) + ", \(result.count - 1) pictures")
            }
            if let data = (results().last?.last?["source"] as? [String: Any])?["data"] as? String, let picture = Data(base64Encoded: data).flatMap(UIImage.init) { shots.append((name + ", as the AI sees it", small(picture))) }
        }
        func small(_ image: UIImage) -> UIImage {
            let format = UIGraphicsImageRendererFormat(), part = min(1, 1000 / max(image.size.width, image.size.height))
            format.scale = 1
            let size = CGSize(width: image.size.width * part, height: image.size.height * part)
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        }
        func shoot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }))
        }
        func px(_ left: Double, _ top: Double, _ right: Double, _ bottom: Double, _ more: [String: Any] = [:]) -> [String: Any] {
            let box = desk.sight()!.pixels(CGRect(x: left, y: top, width: right - left, height: bottom - top))
            return ["left": Int(box.minX), "top": Int(box.minY), "right": Int(box.maxX), "bottom": Int(box.maxY)].merging(more) { $1 }
        }
        func tag(_ thing: Thing) -> String { "t" + thing.id.uuidString.prefix(6).lowercased() }
        let ink = notes(7)
        func fresh() async -> (UUID, UUID, Chat) {
            let book = make(3, down: true), page = store[book]!.pages[0]
            try! Disk.write(ink.dataRepresentation(), to: Disk.ink(book, page))
            open(book)
            await wait(1.2)
            let chat = Chat()
            chat.open(book, on: desk)
            return (book, page, chat)
        }
        func same(_ name: String, _ page: UUID) {
            guard let now = desk.drawing(page) else { return check(false, "\(name): no page") }
            check(now.strokes.count == ink.strokes.count && abs(sum(now) - sum(ink)) < 60, "\(name): \(now.strokes.count) strokes, \(sum(now)) and not \(ink.strokes.count), \(sum(ink))")
            check(desk.things(page).isEmpty, "\(name): \(desk.things(page).count) things are left")
        }

        let week: [[String]] = [["Day", "Task", "Done"], ["Sunday", "Read chapter 3 and write down every question that is still open", ""], ["Monday", "Solve $\\frac{x^2}{2}$", ""], ["Tuesday", "", ""]]
        if CommandLine.arguments.contains("full") {
            await full(week, cloud, reading, px)
            return say("edits full: \(wrong) wrong")
        }

        // Everything at once.
        var (book, page, chat) = await fresh()
        await ask("add", chat, [("edit", ["add": [
            px(60, 300, 560, 420, ["kind": "table", "rows": week, "head": true]),
            px(60, 420, 400, 450, ["kind": "text", "words": "Three things to remember for the exam, which is so long that it has to go on in another line", "colour": "blue"]),
            px(500, 700, 780, 730, ["kind": "text", "words": "לזכור לבדוק את הסימן", "size": "large"]),
            px(144, 80, 200, 100, ["kind": "circle"]), px(60, 140, 380, 160, ["kind": "box", "colour": "green"]),
            px(228, 80, 290, 100, ["kind": "comment", "words": "Why does this hold?"]),
            px(600, 900, 760, 1000, ["kind": "note", "words": "Ask about this on Monday", "colour": "green"]),
            px(600, 300, 420, 200, ["kind": "arrow", "left": Int(desk.sight()!.pixels(CGRect(x: 640, y: 300, width: 1, height: 1)).minX), "right": Int(desk.sight()!.pixels(CGRect(x: 500, y: 300, width: 1, height: 1)).minX)]),
            px(300, 900, 420, 980, ["kind": "circle", "words": "Start", "colour": "purple"]),
        ]])])
        await wait(0.6)
        shoot("add")
        var things = desk.things(page)
        check(things.count == 9 && chat.deeds.count == 1, "\(things.count) of 9 things, \(chat.deeds.count) deeds")
        if let table = things.first(where: { $0.table != nil }) {
            check(!ink.strokes.contains { $0.renderBounds.intersects(table.box.insetBy(dx: 4, dy: 4)) }, "the table lies over ink: \(table.box)")
            check(table.box.minX.truncatingRemainder(dividingBy: 20) == 0 && table.box.minY.truncatingRemainder(dividingBy: 20) == 0, "the table isn't on the squares: \(table.box)")
            // Writing in a cell by hand.
            strip.page?.hold(table.id)
            strip.page?.write(table, 11)
            await wait(0.3)
            if let field = strip.page?.writing?.field { field.text = "Yes, and much more than fits into one line"; strip.page?.textViewDidChange(field); await wait(0.2); shoot("in a cell"); strip.page?.textViewDidEndEditing(field) }
            strip.page?.letGo()
            await wait(0.3)
            shoot("the cell is done")
            let now = desk.things(page).first { $0.id == table.id }
            check(now?.table?.heights.allSatisfy { abs(($0 * now!.box.height).remainder(dividingBy: 20)) < 0.01 } == true, "the rows aren't whole squares any more: \(now?.table?.heights.map { $0 * now!.box.height } ?? [])")
            check(now.map { $0.box.height < table.box.height + 130 } == true, "the narrow column didn't get wider: \(now?.box.height ?? 0) high instead of \(table.box.height)")
            check(now?.table?.cells[3][2].hasPrefix("Yes") == true, "the cell is \(now?.table?.cells[3] ?? [])")
            check(now.map { $0.box.height > table.box.height - 1 } == true, "the row didn't grow")
        }
        // Kept and read again.
        desk.flush()
        if let data = try? JSONEncoder().encode(store[book]!), let again = try? JSONDecoder().decode(Notebook.self, from: data) { check(again.things(page) == desk.things(page), "it isn't the same once it was kept") }
        things = desk.things(page)
        // The AI changes, removes, corrects a word and makes room.
        let table = things.first { $0.table != nil }!, text = things.first { $0.kind == .text }!
        check(Shelf.laid(things, desk.sight()!).contains(tag(table)), "the AI isn't told of the table")
        say(Shelf.laid(things, desk.sight()!).replacingOccurrences(of: "\n", with: " / "))
        await ask("change", chat, [("edit", [
            "change": [["item": tag(table), "rows": [["A", "B"], ["1", "2"], ["3", "4"]]], ["item": tag(text), "words": "Shorter now", "colour": "red"]],
            "remove": [tag(things.first { $0.kind == .note && $0.comment == nil }!), "tnothing"],
            "erase": [px(60, 200, 110, 222)], "move": [px(40, 250, 700, 470, ["across": 0, "down": 100])],
            "add": [px(60, 198, 120, 222, ["kind": "text", "words": "right"])],
        ]), ("edit", ["change": [["item": tag(text), "words": "Shorter still"]]])])
        await wait(0.6)
        shoot("change")
        check(chat.deeds.count == 1, "\(chat.deeds.count) deeds after two steps")
        check(desk.drawing(page)?.strokes.count == ink.strokes.count - 1, "\(desk.drawing(page)?.strokes.count ?? 0) strokes after one word was erased")
        // Something is written in between: it has to stay.
        if let deed = chat.deeds.first { chat.takeBack(deed) }
        await wait(1.2)
        check(desk.things(page).map(\.id) == things.map(\.id) && desk.things(page) == things, "Undo didn't bring back the things")
        check(desk.drawing(page)?.strokes.count == ink.strokes.count && abs(sum(desk.drawing(page)!) - sum(ink)) < 60, "Undo didn't bring back the ink")

        // The undo of the page itself.
        (book, page, chat) = await fresh()
        await ask("undo", chat, [("edit", ["erase": [px(40, 60, 700, 180)], "add": [px(60, 90, 400, 120, ["kind": "text", "words": "Instead"])]])])
        check(desk.things(page).count == 1 && (desk.drawing(page)?.strokes.count ?? 99) < ink.strokes.count, "nothing was erased")
        desk.undo()
        await wait(0.8)
        same("one undo", page)
        desk.redo()
        await wait(0.8)
        check(desk.things(page).count == 1, "redo did nothing")

        // No room, and a page of its own.
        (book, page, chat) = await fresh()
        await ask("new page", chat, [("edit", ["add": [px(60, 500, 800, 1100, ["kind": "table", "rows": (0..<40).map { ["\($0)", "x", "y"] }])]]), ("edit", ["new_page": true, "add": [px(60, 60, 700, 300, ["kind": "table", "rows": [["שם", "ציון"], ["דנה", "95"]]])]])])
        await wait(0.8)
        shoot("new page")
        check(store[book]!.pages.count == 4 && desk.at == 1, "\(store[book]!.pages.count) pages, page \(desk.at) open")
        if let deed = chat.deeds.first { chat.takeBack(deed) }
        await wait(1.5)
        check(store[book]!.pages.count == 3 && desk.count == 3, "Undo left \(store[book]!.pages.count) pages")
        same("new page taken back", page)

        // A worksheet.
        (book, page, chat) = await fresh()
        let sheet = "\\section*{Worksheet: fractions}\n\\begin{enumerate}\n\\item $\\frac{1}{2}+\\frac{1}{3}=$\\vspace{3cm}\n\\item $\\frac{3}{4}-\\frac{1}{8}=$\\vspace{3cm}\n\\end{enumerate}\n\\newpage\nSecond page"
        await ask("worksheet", chat, [("write", ["name": "Fractions", "text": sheet, "pages": true]), ("mend", ["item": "pages", "edits": [["old": "Second page", "new": "The second page"]]])])
        await wait(1)
        shoot("worksheet")
        check(store[book]!.pages.count == 5 && desk.count == 5 && desk.at == 1 && store.documents.filter { $0.name.hasPrefix("Fractions") }.isEmpty, "\(store[book]!.pages.count) pages and not 5, page \(desk.at) open")
        check(store[book]!.pages.first == page, "the open page isn't the first any more")
        check(chat.deeds.count == 1, "\(chat.deeds.count) deeds")
        if let deed = chat.deeds.first { chat.takeBack(deed) }
        await wait(1.5)
        check(store[book]!.pages.count == 3 && desk.count == 3, "Undo left \(store[book]!.pages.count) pages")

        // On dark paper, on a whiteboard, and after the notebook was closed.
        (book, page, chat) = await fresh()
        desk.lay(.squares, .dark)
        await wait(0.6)
        await ask("dark", chat, [("edit", ["erase": [px(60, 80, 110, 100)], "add": [px(60, 560, 600, 700, ["kind": "table", "rows": week]), px(60, 800, 600, 830, ["kind": "text", "words": "On dark paper"])]])])
        await wait(0.6)
        shoot("dark")
        let board = store.add("Board", in: nil, board: true).id
        open(board)
        await wait(1)
        let boards = Chat()
        boards.open(board, on: desk)
        let middle = desk.sight()!.area
        await ask("board", boards, [("edit", ["add": [px(middle.minX + 100, middle.minY + 100, middle.minX + 600, middle.minY + 300, ["kind": "table", "rows": week]), px(middle.minX + 100, middle.minY + 450, middle.minX + 250, middle.minY + 520, ["kind": "box", "words": "Idea"])]])])
        await wait(0.6)
        shoot("board")
        check(desk.things(store[board]!.pages[0]).count == 2, "\(desk.things(store[board]!.pages[0]).count) things on the whiteboard")

        (book, page, chat) = await fresh()
        var shelf = Shelf(store: store, cloud: cloud, reading: reading, id: book)
        (shelf.sight, shelf.proofs) = (desk.sight(), Proofs())
        var deed: Deed?
        shelf.did = { deed = $0 }
        let calls = ["erase": [px(40, 60, 700, 180)], "add": [px(60, 90, 400, 120, ["kind": "text", "words": "Instead"])]]
        desk.close()
        desk.strip.removeFromSuperview()
        desk = Desk()
        await wait(0.3)
        say("closed: " + (await shelf.act("edit", calls) { _ in }).replacingOccurrences(of: "\n", with: " / "))
        check(store[book]!.things(page).count == 1 && Disk.queue.sync { Disk.drawing(book, page) }.strokes.count < ink.strokes.count, "nothing was changed in the closed notebook")
        deed?.back?()
        await wait(0.8)
        check(store[book]!.things(page).isEmpty && Disk.queue.sync { Disk.drawing(book, page) }.strokes.count == ink.strokes.count, "Undo did nothing in the closed notebook")
        // What was laid is never glued to what was there.
        say("edits: \(wrong) wrong")
    }

    /// How long the app stands still when the page is full of ink, and while one types in a large table. Lines with "full"
    /// are built with -O, as the app is.
    private func full(_ week: [[String]], _ cloud: Cloud, _ reading: Reading, _ px: (Double, Double, Double, Double, [String: Any]) -> [String: Any]) async {
        func line(_ x: Double, _ y: Double, _ wide: Double, _ high: Double, _ points: Int, _ number: Int) -> PKStroke {
            PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<points).map { step -> PKStrokePoint in
                let part = Double(step) / Double(points - 1)
                return PKStrokePoint(location: CGPoint(x: x + part * wide, y: y + sin(part * 9) * high), timeOffset: part, size: CGSize(width: 2.6, height: 2.6), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }, creationDate: Date(timeIntervalSinceReferenceDate: 700_000_000 + Double(number) * 0.7)))
        }
        var all: [PKStroke] = []
        for row in 0..<44 { for column in 0..<46 { all.append(line(14 + Double(column) * 17.4, 24 + Double(row) * 25.6, 15, 9, 30, all.count)) } }
        for row in 0..<40 { all.append(line(20, 36 + Double(row) * 28, 760, 3, 200, all.count)) }
        let ink = PKDrawing(strokes: all), book = make(2, down: false), page = store[book]!.pages[0], other = store[book]!.pages[1]
        try! Disk.write(ink.dataRepresentation(), to: Disk.ink(book, page))
        open(book)
        await wait(2.5)
        func timed(_ name: String, _ most: Double, _ work: () async -> Void) async {
            let still = Still(), from = CACurrentMediaTime()
            still.start()
            await work()
            let took = CACurrentMediaTime() - from
            await wait(0.4)
            still.stop()
            say("FULL \(name): \(Int(took * 1000)) ms, longest stops \(still.longest) ms")
            check((still.gaps.max() ?? 0) < most, "\(name): the app stood still for \(Int(still.gaps.max() ?? 0)) ms")
        }
        var shelf = Shelf(store: store, cloud: cloud, reading: reading, id: book), deed: Deed?
        (shelf.sight, shelf.proofs) = (desk.sight(), Proofs())
        shelf.did = { deed = $0 }
        say("FULL: \(all.count) lines, \(desk.drawing(page)?.strokes.count ?? 0) on the page")
        await timed("nothing free", 400) { say(await shelf.act("edit", ["add": [px(60, 300, 500, 420, ["kind": "table", "rows": week]), px(60, 300, 500, 420, ["kind": "text", "words": "No room"])]]) { _ in }.prefix(300).description) }
        await timed("moved", 700) { say(await shelf.act("edit", ["move": [px(0, 0, 820, 600, ["across": 0, "down": 40])]]) { _ in }.prefix(300).description) }
        check(desk.drawing(page)?.strokes.count == all.count, "\(desk.drawing(page)?.strokes.count ?? 0) lines after moving")
        await timed("taken back", 700) { deed?.back?(); await wait(1) }
        let now = desk.drawing(page)?.strokes ?? []
        check(now.count == all.count && abs(now.reduce(0) { $0 + $1.renderBounds.midY } - all.reduce(0) { $0 + $1.renderBounds.midY }) < 200, "\(now.count) lines after Undo, \(Int(now.reduce(0) { $0 + $1.renderBounds.midY })) and not \(Int(all.reduce(0) { $0 + $1.renderBounds.midY }))")
        // A large table.
        let rows = (0..<24).map { row in (0..<12).map { row == 0 ? "No. \($0)" : "\(row * $0)" } }
        let table = Thing(Cells(rows, head: true)!, at: CGPoint(x: 20, y: 20), wide: nil, most: 790, letters: 15, color: "000000")
        desk.go(to: 1)
        await wait(1)
        desk.lay([table], on: other)
        await wait(0.6)
        strip.page?.hold(table.id)
        strip.page?.write(table, 100)
        await wait(0.6)
        check(strip.page?.writing != nil, "nothing is written in the large table")
        await timed("typed in a table of \(rows.count) x \(rows[0].count)", 100) {
            for _ in 0..<12 {
                guard let field = strip.page?.writing?.field else { break }
                field.text += "a"
                strip.page?.textViewDidChange(field)
                await wait(0.05)
            }
        }
        if let field = strip.page?.writing?.field { strip.page?.textViewDidEndEditing(field) }
        strip.page?.letGo()
        check(desk.things(other).first?.table?.cells[8][4].hasSuffix("aaaa") == true, "the cell is \(desk.things(other).first?.table?.cells[8] ?? [])")
        // A table keeps its direction, whatever is typed into it later.
        var names = Cells([["", "ציון"], ["דנה", "95"]], head: true)!, empty = Cells([["", ""], ["", ""]], head: false)!
        check(names.right && !empty.right, "directions: \(names.right), \(empty.right)")
        names.cells[0][0] = "Name"
        names.turn()
        empty.cells[0][0] = "שם"
        empty.turn()
        check(names.right && empty.right, "directions after typing: \(names.right), \(empty.right)")
        check((try? JSONDecoder().decode(Cells.self, from: JSONEncoder().encode(names))) == names, "a table isn't the same once it was kept")
    }
}
