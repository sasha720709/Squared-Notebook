import PencilKit
import SwiftUI
import UIKit

extension Try {
    /// Tape, stickers, what was said, and the timer.
    func extras() async {
        let kept = UserDefaults.standard
        kept.set(true, forKey: "welcomed")
        kept.set(News.updates.count, forKey: "news")
        First.shared.done()
        Key.allow(.claude, true)
        high = true
        for key in Array(Setup.here.keys) + ["timer", "timer.minutes", Pen.key(.tape)] { kept.removeObject(forKey: key) }
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), tabs = Tabs()
        let book = make(2, down: true)
        store.update(book) { $0.name = "Biology" }
        let page = store[book]!.pages[0]
        try! Disk.write(PKDrawing(strokes: Array(grid.strokes.prefix(21))).dataRepresentation(), to: Disk.ink(book, page))

        // The buttons, put there by asking.
        var one = Shelf(store: store, cloud: cloud, reading: reading, id: book)
        one.did = { _ in }
        let said = await one.act("customize", ["buttons": ["tape", "stickers", "timer", "speech_to_text"].map { ["button": $0, "do": "put"] }, "tools": [["tool": "tape", "width": 8, "colour": "BFE3B4"]]]) { _ in }
        say(said.replacingOccurrences(of: "\n", with: " / "))
        let bar = TopBar.kept(.book), row = TopBar.Zone.allCases.flatMap { bar[$0].map(\.item) }
        for item in [BarItem.tape, .sticker, .timer, .speech] { check(row.contains(item), "no \(item) in the bar") }
        check(Set(TopBar.Zone.allCases.flatMap { TopBar.usual[$0].map(\.item) }).isDisjoint(with: [.tape, .sticker, .timer, .speech]), "one of the new ones is in the usual bar")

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
        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: view.bounds.width, height: min(view.bounds.height, 620)), format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }))
        }
        func place(_ at: CGPoint) -> CGPoint {
            let all = sheet.whole(in: strip), near = all.width / sheet.size.width
            return strip.convert(CGPoint(x: all.minX + at.x * near, y: all.minY + at.y * near), to: nil)
        }
        func go(_ from: CGPoint, _ to: CGPoint, _ long: Double = 0.3, _ kind: UITouch.TouchType = .pencil) async {
            Finger.kind = kind
            await play([Glide(from: place(from), to: place(to), long: long)])
            await wait(0.5)
        }
        func tap(_ at: CGPoint, _ kind: UITouch.TouchType = .pencil) async { await go(at, at, 0.03, kind) }
        var strips: [Thing] { sheet.things.filter { $0.tape != nil } }
        /// How dark the page is at a place, as it is seen or as it goes out.
        func dark(_ image: UIImage, _ at: CGPoint, half: Double = 8) -> Int {
            guard let picture = image.cgImage else { return -1 }
            let k = Double(picture.width) / sheet.size.width, wide = Int(half * 2 * k)
            var bytes = [UInt8](repeating: 0, count: wide * wide * 4)
            let context = CGContext(data: &bytes, width: wide, height: wide, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(picture, in: CGRect(x: -(at.x - half) * k, y: Double(wide) - Double(picture.height) * k * 0 - Double(picture.height) + (at.y - half) * k, width: Double(picture.width), height: Double(picture.height)))
            return stride(from: 0, to: bytes.count, by: 4).filter { bytes[$0] < 90 && bytes[$0 + 2] < 90 }.count
        }
        func out(_ shown: Bool) async -> UIImage {
            open.flush()
            await wait(0.4)
            return Export.picture(store[book]!, page, scale: 1, shown: shown)
        }
        // Ink of the grid lies at 60, 180, 300 and so on.
        let under = CGPoint(x: 180, y: 300)
        for pencil in [true, false] {
            kept.set(pencil, forKey: "pencil")
            let kind = pencil ? UITouch.TouchType.pencil : .direct, name = pencil ? "Pencil" : "finger"
            await wait(0.3)
            let ink = sheet.drawing.strokes.count
            open.pick(.tape)
            await wait(0.3)
            await go(CGPoint(x: 120, y: 296), CGPoint(x: 330, y: 304), 0.3, kind)
            check(strips.count == 1 && sheet.drawing.strokes.count == ink, "\(name): \(strips.count) strips, \(sheet.drawing.strokes.count - ink) new strokes")
            guard let strip = strips.first else { continue }
            await wait(0.6)
            say("\(name): tape \(short(strip.tape ?? 0)) wide, box \(strip.box)")
            check(abs(strip.box.height - (strip.tape ?? 0)) < 0.01, "\(name): it doesn't lie straight")
            check(strip.color == "BFE3B4", "\(name): it is \(strip.color)")
            let shown = await out(true), seen = await out(false)
            check(dark(shown, under) == 0 && dark(seen, under) > 3 && dark(shown, CGPoint(x: 180, y: 420)) > 3, "\(name): dark points under it: \(dark(shown, under)) as shown, \(dark(seen, under)) for the AI, \(dark(shown, CGPoint(x: 180, y: 420))) beside it")
            if pencil { shot("tape, laid") }
            // Its own tool takes it into the hand.
            await tap(CGPoint(x: 250, y: 300), kind)
            check(sheet.held == strip.id && strips.count == 1, "\(name): not in the hand, \(strips.count) strips")
            if pencil { shot("tape in the hand") }
            sheet.letGo()
            // The pen lifts it with a dot, a finger with a tap.
            open.pick(.pen)
            await wait(0.4)
            for (step, touch, up) in [("a dot", kind, true), ("another", kind, false), ("a finger", .direct, true), ("a finger again", .direct, false)] {
                await wait(1.7)
                await tap(CGPoint(x: 250, y: 300), touch)
                await wait(0.4)
                check(sheet.raised.contains(strip.id) == up && sheet.drawing.strokes.count == ink, "\(name): \(step): \(up ? "still lies" : "still lifted"), \(sheet.drawing.strokes.count - ink) new strokes")
                if pencil, step == "a dot" { shot("tape, lifted") }
            }
            // A line over it is writing.
            await go(CGPoint(x: 200, y: 280), CGPoint(x: 260, y: 330), 0.3, kind)
            check(sheet.drawing.strokes.count == ink + 1 && !sheet.raised.contains(strip.id), "\(name): a line over it: \(sheet.drawing.strokes.count - ink) new strokes, lifted \(sheet.raised.contains(strip.id))")
            open.undo()
            await wait(0.4)
            say("\(name): after undo of the line \(strips.count) strips, \(sheet.drawing.strokes.count - ink) new strokes")
            // Made-up touches don't end a group of undo.
            if strips.isEmpty { open.redo(); await wait(0.5) }
            // Only read.
            open.toggleStill()
            await wait(0.8)
            await tap(CGPoint(x: 250, y: 300), .direct)
            check(sheet.raised.contains(strip.id), "\(name): it can't be lifted while only reading")
            say("\(name): still only reading: \(open.still)")
            if open.still { open.toggleStill() }
            await wait(0.8)
            open.undo()
            await wait(0.6)
            check(strips.isEmpty && sheet.drawing.strokes.count == ink, "\(name): undo leaves \(strips.count) strips and \(sheet.drawing.strokes.count - ink) more strokes")
            if !strips.isEmpty { open.undo(); await wait(0.4) }
        }
        kept.set(true, forKey: "pencil")

        // Tape in what the lasso holds: a tap lifts it, and what is circled stays circled, with its dashes.
        open.pick(.tape)
        await wait(0.3)
        await go(CGPoint(x: 120, y: 296), CGPoint(x: 330, y: 304))
        await wait(1.7)
        for free in [false, true] {
            open.lasso(free: free)
            await wait(0.4)
            let round = (0...24).map { (step: Int) -> CGPoint in
                let far = Double(step), turn = far / 12 * Double.pi, x: Double, y: Double
                if free { (x, y) = (225 - cos(turn) * 165, 300 - sin(turn) * 90) } else { (x, y) = (60 + far * 14, 210 + far * 7.5) }
                return place(CGPoint(x: x, y: y))
            }
            await play([Glide(from: round[0], to: round[24], by: Array(round[1..<24]), long: 0.6)])
            await wait(0.6)
            let kind = free ? "the drawn lasso" : "the lasso"
            check((sheet.picked?.path.bounds.width ?? 0) > 300 && sheet.line.path != nil, "\(kind) holds nothing: \(sheet.picked?.path.bounds ?? .zero)")
            if let strip = strips.first {
                for up in [true, false] {
                    await tap(CGPoint(x: 250, y: 300))
                    await wait(0.4)
                    check(sheet.raised.contains(strip.id) == up, "a tap on the tape in \(kind): \(up ? "still lies" : "still lifted")")
                    check(sheet.picked != nil && sheet.line.path != nil, "the tap takes the dashes of \(kind) away, picked: \(sheet.picked != nil)")
                    if free { shot("tape in the lasso, \(up ? "lifted" : "down again")") }
                }
            }
            // A tap beside it lets go.
            await tap(CGPoint(x: 600, y: 120))
            await wait(0.4)
            check(sheet.picked == nil && sheet.line.path == nil, "\(kind) still holds it after a tap beside it")
        }
        open.lasso(free: false)
        open.pick(.pen)
        await wait(0.3)
        check(sheet.picked == nil && sheet.line.path == nil, "the dashes stay behind")
        for _ in 0..<4 where !strips.isEmpty { open.undo(); await wait(0.4) }
        check(strips.isEmpty, "undo leaves the tape")

        // Written down and read again, by this version, and as a line by those before.
        let slant = Thing(tape: 30, from: CGPoint(x: 100, y: 500), to: CGPoint(x: 300, y: 600), color: "FFD98A"), again = try! JSONDecoder().decode(Thing.self, from: JSONEncoder().encode(slant))
        check(again.tape == 30 && again.kind == .line && again.box == slant.box, "it comes back as \(again)")

        // Stickers.
        open.pick(.pen)
        let missing = Sticker.allCases.filter { $0.image == nil }
        check(missing.isEmpty, "no picture of \(missing)")
        open.stick(.star)
        await wait(0.6)
        open.stick(.cat)
        await wait(0.8)
        check(Set(sheet.pictures.map { "\($0.box)" }).count == 2 && open.trouble == nil, "\(sheet.pictures.count) stickers, \(open.trouble ?? "no trouble")")
        say("stickers at \(sheet.pictures.map(\.box))")
        shot("stickers")
        let files = Set(sheet.pictures.map(\.file))
        open.flush()
        await wait(0.5)
        for file in files { check(FileManager.default.fileExists(atPath: Papers.file(book, file).path), "\(file) isn't there") }
        sheet.letGo()

        // Words that were said.
        sheet.lay(words: "The powerhouse of the cell is the mitochondrion, and it has its own DNA. This was said and not written.")
        await wait(0.8)
        let words = sheet.things.last
        check(words?.kind == .text && sheet.held == words?.id, "no words in the hand")
        if let box = words?.box {
            say("words at \(box)")
            check(CGRect(origin: .zero, size: sheet.size).contains(box), "they reach over the page")
            check(!sheet.pictures.contains { $0.box.intersects(box) } && !sheet.drawing.strokes.contains { $0.renderBounds.intersects(box) }, "they lie over something")
        }
        shot("words that were said")
        sheet.letGo()

        // The timer.
        let timer = Countdown.shared
        timer.start(minutes: 25)
        await wait(1.3)
        check(timer.run?.text(.now) == "24:59", "it says \(timer.run?.text(.now) ?? "nothing")")
        shot("the timer runs")
        timer.pause()
        let still = timer.run?.text(.now)
        await wait(1.2)
        check(timer.run?.text(.now) == still, "it goes on while it pauses")
        timer.goOn()
        await wait(1.1)
        check(timer.run?.text(.now) != still, "it doesn't go on")
        timer.stop()
        check(timer.run == nil && kept.data(forKey: "timer") == nil, "it is still there")
        timer.start(minutes: 0)
        await wait(0.6)
        check(timer.rings, "it doesn't say when the time is up")
        shot("the time is up")
        timer.stop()
        for (run, after, text) in [(Countdown.Run(whole: 3600, began: .now), 0.0, "1:00:00"), (Countdown.Run(whole: 60, began: .now), 59.5, "0:01"), (Countdown.Run(whole: nil, began: .now), 75, "1:15")] {
            let told = run.text(run.began! + after)
            check(told == text, "\(told) and not \(text)")
        }

        // What hangs from the buttons.
        func hang(_ content: some View, _ size: CGSize) async -> UIImage {
            let host = UIHostingController(rootView: AnyView(content.background(Color(.systemBackground)).environment(store)))
            host.traitOverrides.activeAppearance = .active
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(0.8)
            defer { host.view.removeFromSuperview(); host.removeFromParent() }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }
        }
        let parts = [await hang(StickerChoices { _ in }, CGSize(width: 430, height: 300)), await hang(TapeChoices(desk: open), CGSize(width: 320, height: 300)), await hang(TimerChoices {}, CGSize(width: 320, height: 300))]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        shots.append(("what hangs from them", UIGraphicsImageRenderer(size: CGSize(width: 1090, height: 300), format: format).image { _ in
            var x = 0.0
            for part in parts { part.draw(at: CGPoint(x: x, y: 0)); x += part.size.width + 10 }
        }))
        say("extras: \(wrong) things wrong")
    }
}
