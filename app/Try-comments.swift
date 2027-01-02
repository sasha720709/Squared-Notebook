import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// Comments: made, opened, written in, carried, taken back, brought from outside.
    func comments() async {
        let kept = UserDefaults.standard
        kept.set(true, forKey: "welcomed")
        kept.set(News.updates.count, forKey: "news")
        First.shared.done()
        Key.allow(.claude, true)
        high = true
        for key in Setup.here.keys { kept.removeObject(forKey: key) }
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), tabs = Tabs()
        let book = make(2, down: true)
        store.update(book) { $0.name = "Algorithms" }
        let page = store[book]!.pages[0], second = store[book]!.pages[1]
        let pretty = CommandLine.arguments.contains("picture")
        try! Disk.write((pretty ? Eigen.drawing : PKDrawing(strokes: Array(grid.strokes.prefix(21)))).dataRepresentation(), to: Disk.ink(book, page))
        var one = Shelf(store: store, cloud: cloud, reading: reading, id: book)
        one.did = { _ in }
        say(await one.act("customize", ["buttons": [["button": "comment", "do": "put"]]]) { _ in }.replacingOccurrences(of: "\n", with: " / "))
        check(TopBar.Zone.allCases.contains { TopBar.kept(.book)[$0].contains { $0.item == .comment } }, "no comment in the bar")
        check(!TopBar.Zone.allCases.contains { TopBar.usual[$0].contains { $0.item == .comment } }, "it is in the usual bar")

        let host = UIHostingController(rootView: AnyView(NavigationStack { NotebookView(id: book, path: .constant([.notebook(book)])) }
            .environment(store).environment(cloud).environment(icloud).environment(reading).environment(tabs).environment(\.scenePhase, .active)))
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = .regular
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        await wait(2)
        guard let open = Desk.opened.last, let sheet = open.strip.page else { return check(false, "nothing is open") }
        desk = open
        var card: CommentWindow? {
            var top: UIViewController? = view.window?.rootViewController
            while let next = top?.presentedViewController { top = next }
            return top as? CommentWindow
        }
        var under: CGRect?
        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: view.bounds.width, height: min(view.bounds.height, pretty ? 760 : 620)), format: format).image { _ in
                view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
                // On a Mac the card is a window of its own: it is drawn below its sign here.
                guard let part = card?.view, let under else { return }
                let at = CGRect(x: min(under.minX - 24, view.bounds.width - part.bounds.width - 12), y: under.maxY + 12, width: part.bounds.width, height: part.bounds.height), shape = UIBezierPath(roundedRect: at, cornerRadius: 24), context = UIGraphicsGetCurrentContext()!
                context.saveGState()
                context.setShadow(offset: CGSize(width: 0, height: 6), blur: 24, color: UIColor.black.withAlphaComponent(0.25).cgColor)
                UIColor.white.setFill()
                shape.fill()
                context.restoreGState()
                context.saveGState()
                shape.addClip()
                part.drawHierarchy(in: at, afterScreenUpdates: false)
                context.restoreGState()
            }))
        }
        func place(_ at: CGPoint) -> CGPoint {
            let all = sheet.whole(in: strip), near = all.width / sheet.size.width
            return strip.convert(CGPoint(x: all.minX + at.x * near, y: all.minY + at.y * near), to: nil)
        }
        func go(_ from: CGPoint, _ to: CGPoint, _ long: Double = 0.3, _ kind: UITouch.TouchType = .pencil) async {
            Finger.kind = kind
            await play([Glide(from: place(from), to: place(to), long: long)])
            await wait(0.8)
        }
        func tap(_ at: CGPoint, _ kind: UITouch.TouchType = .pencil) async { await go(at, at, 0.03, kind) }
        func close(_ words: String?) async {
            guard let card else { return check(false, "no card to close") }
            if let words { card.words = words }
            card.dismiss(animated: false)
            await wait(0.8)
        }
        func middle(_ one: Thing) -> CGPoint { CGPoint(x: one.tip.x + 15, y: one.tip.y - 15) }
        var all: [Thing] { sheet.things.filter { $0.comment != nil } }

        if pretty {
            open.pick(.comment)
            await wait(0.4)
            await tap(CGPoint(x: 352, y: 502))
            await close("Why minus 1? Ask in class.")
            Comment.add([Comment.New(words: "Show how you get this determinant.", date: .now - 2 * 86400, place: (page, CGPoint(x: 596, y: 402)))], by: .teacher, to: book, in: store)
            await wait(1)
            shot("closed")
            for (name, one) in zip(["mine", "teacher"], all) {
                under = sheet.pinViews[one.id].map { $0.convert($0.bounds, to: view) }
                await wait(0.5)
                await tap(middle(one), .direct)
                shot(name)
                await close(nil)
            }
            return say("comments picture: done")
        }
        for pencil in [true, false] {
            kept.set(pencil, forKey: "pencil")
            let kind = pencil ? UITouch.TouchType.pencil : .direct, name = pencil ? "Pencil" : "finger"
            await wait(0.3)
            let ink = sheet.drawing.strokes.count, old = all.count, y = pencil ? 250.0 : 450
            open.pick(.comment)
            await wait(0.4)
            // One without words leaves nothing.
            await tap(CGPoint(x: 400, y: y), kind)
            check(card != nil && all.count == old && sheet.pinViews.count == old + 1, "\(name): no new comment, \(card == nil ? "no card" : "card"), \(sheet.pinViews.count) signs")
            await close(nil)
            check(all.count == old && sheet.pinViews.count == old, "\(name): an empty one stays")
            await wait(0.5)
            await tap(CGPoint(x: 400, y: y), kind)
            await close("Ask about this step")
            check(all.count == old + 1 && all.last?.words == "Ask about this step" && all.last?.comment?.teacher == false, "\(name): \(all.count - old) new, “\(all.last?.words ?? "")”")
            guard let made = all.last else { continue }
            check(hypot(made.tip.x - 400, made.tip.y - y) < 3, "\(name): it points at \(made.tip)")
            check(store[book]!.things(page).contains { $0.id == made.id && $0.comment != nil }, "\(name): it isn't kept")
            // Carried with its tool.
            await go(middle(made), CGPoint(x: middle(made).x + 150, y: middle(made).y + 60), 0.4, kind)
            check(card == nil && hypot((all.last?.tip.x ?? 0) - 550, (all.last?.tip.y ?? 0) - y - 60) < 6, "\(name): carried to \(all.last?.tip ?? .zero), \(card == nil ? "" : "card open")")
            // With a pen: a dot on it opens it, and leaves no ink. So does a finger.
            open.pick(.pen)
            await wait(0.4)
            for touch in [kind, .direct] {
                await wait(0.6)
                guard let now = all.last else { break }
                await tap(middle(now), touch)
                check(card != nil && sheet.drawing.strokes.count == ink, "\(name): a tap with the pen \(card == nil ? "opens nothing" : "opens it"), \(sheet.drawing.strokes.count - ink) new strokes")
                if card != nil { await close("Ask about this step again") }
            }
            check(all.last?.words == "Ask about this step again", "\(name): the new words are lost: \(all.last?.words ?? "")")
            // A line over it is writing.
            await go(CGPoint(x: 500, y: y + 20), CGPoint(x: 640, y: y + 70), 0.3, kind)
            check(sheet.drawing.strokes.count == ink + 1 && card == nil, "\(name): a line over it: \(sheet.drawing.strokes.count - ink) new strokes")
            open.undo()
            await wait(0.4)
        }
        kept.set(true, forKey: "pencil")

        // The teacher's, twice the same, on both pages and one about all of it.
        let before = all.count, id = UUID()
        let news = [Comment.New(id: id, words: "Wrong case of the Master theorem, there is no log factor here.", place: (page, CGPoint(x: 430, y: 130))),
                    Comment.New(words: "Good work, but explain your steps more."),
                    Comment.New(words: "הוכחה חסרה", place: (second, CGPoint(x: 300, y: 300)))]
        Comment.add(news, by: .teacher, to: book, in: store)
        Comment.add([news[0]], by: .teacher, to: book, in: store)
        await wait(0.6)
        check(all.count == before + 2 && store[book]!.things(second).count == 1, "from outside: \(all.count - before) and \(store[book]!.things(second).count)")
        open.undo()
        await wait(0.4)
        say("after one undo \(all.count - before) of them are left on the first page")
        open.redo()
        await wait(0.4)
        check(all.count == before + 2, "redo brings \(all.count - before)")
        shot("closed")
        if let theirs = all.first(where: { $0.id == id }) {
            open.pick(.pen)
            await tap(middle(theirs), .direct)
            shot("the teacher's, open")
            check(card != nil, "the teacher's doesn't open")
            await close("changed")
            check(all.first { $0.id == id }?.words == news[0].words, "the teacher's words were changed")
        }
        if let mine = all.first(where: { $0.comment?.teacher == false }) {
            await wait(0.5)
            await tap(middle(mine), .direct)
            shot("my own, open")
            await close(nil)
        }
        // As large at every zoom, and under the finger there.
        for zoom in [2.0, 1.0] {
            sheet.canvas.zoomScale = sheet.canvas.minimumZoomScale * zoom
            await wait(0.4)
            if let view = sheet.pinViews[id] { say("at \(short(sheet.canvas.zoomScale)) a sign is \(short(view.convert(view.bounds, to: nil).width)) wide") }
        }
        // Not on what leaves the app.
        open.flush()
        await wait(0.4)
        var bare = store[book]!
        bare.things = nil
        check(Export.picture(store[book]!, page, scale: 1, shown: true).pngData() == Export.picture(bare, page, scale: 1, shown: true).pngData(), "a comment is on the exported page")
        // Kept and read again; a version before comments reads a note.
        struct Past: Codable { var id: UUID; var kind: Thing.Kind; var box: CGRect; var color: String; var words: String; var letters: Double; var from: CGPoint; var to: CGPoint; var bare: Bool? }
        let data = try! JSONEncoder().encode(all), again = try! JSONDecoder().decode([Thing].self, from: data), past = try? JSONDecoder().decode([Past].self, from: data)
        check(again == all, "they come back changed")
        check(past?.count == all.count && past?.allSatisfy { $0.kind == .note } == true, "an older version can't read them")
        if let past { let back = try! JSONDecoder().decode([Thing].self, from: JSONEncoder().encode(past)); check(back.map(\.words) == all.map(\.words), "the words are lost in an older version") }
        // An AI and the search know what they say, though no picture shows them.
        let along = one.along(at: 0).texts, look = await one.look("look", ["item": "this", "page": 1]), read = (await one.look("read", ["item": "this"]).first?["text"] as? String) ?? ""
        say("COMMENTS for the AI: " + store[book]!.comments(page).replacingOccurrences(of: "\n", with: " / "))
        say("COMMENTS read: " + read.replacingOccurrences(of: "\n", with: " / "))
        check(along.count < 4 && along.last?.contains("Wrong case of the Master theorem") == true && along.last?.contains("הוכחה חסרה") == true && along.last?.contains("# Page 2 of this notebook") == true, "what goes along doesn't say them: \(along.last ?? "nothing")")
        check(along.last?.contains("- The teacher, \(Int(430 / store[book]!.size(page).width * 100)) % from the left") == true && along.last?.contains("- The user, ") == true && along.last?.contains("- The teacher: Good work, but explain your steps more.") == true, "who said it, or where, is wrong")
        check(look.map { $0["type"] as? String } == ["text", "image"] && (look.first?["text"] as? String)?.contains("Master theorem") == true, "a look at the page doesn't tell them")
        check(read.contains("Wrong case of the Master theorem") && read.contains("הוכחה חסרה"), "reading the notebook leaves them out")
        check(store[book]!.comments(UUID()).isEmpty, "a page without any has some")
        let hits = await Finder(store: store, reading: reading).named("Master theorem")
        check(hits.contains { $0.kind == .page(book, 0) }, "the search doesn't find one: \(hits.map(\.title))")
        // A page isn't read again because of one, but it is because of a note.
        let stage = Stage()
        Stage.now = stage
        stage.plain = "Sorting | merge sort\nSome words"
        await reading.read(book)
        let first = stage.plains
        Comment.add([Comment.New(words: "One more", place: (page, CGPoint(x: 200, y: 700)))], by: .me, to: book, in: store)
        open.flush()
        await wait(0.6)
        await reading.read(book)
        check(first > 0 && stage.plains == first, "an AI reads the page again because of a comment: \(first), then \(stage.plains)")
        let empty = store.add("Empty", in: nil).id
        Comment.add([Comment.New(words: "Nothing was handed in")], by: .teacher, to: empty, in: store)
        await reading.read(empty)
        check(stage.plains == first && reading.texts[empty]?.isEmpty != false, "a page with nothing but a comment was read")
        check(await Finder(store: store, reading: reading).named("handed in").contains { $0.kind == .page(empty, 0) }, "the search doesn't find a comment on a page that was never read")
        var note = Thing(.note, from: CGPoint(x: 100, y: 700), to: CGPoint(x: 260, y: 800), color: Ink.lights[0])
        note.words = "A note"
        open.lay(sheet.things + [note], on: page)
        open.flush()
        await wait(0.6)
        await reading.read(book)
        check(stage.plains > first, "a note isn't read")
        say("COMMENTS the page was read \(first) times at first, \(stage.plains) in all")
        Stage.now = nil
        open.lay(.squares, .dark)
        await wait(0.8)
        shot("dark paper")
        say("comments: \(wrong) things wrong")
    }
}
