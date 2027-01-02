import PencilKit
import UIKit

/// Asks the main thread the whole time whether it still answers, and keeps the longest time it didn't.
final class Pulse: @unchecked Sendable {
    private let lock = NSLock()
    private var longest = 0.0, runs = true, slow = 0, busy = 0.0, free = 0.0
    init() {
        Thread.detachNewThread { [self] in
            while lock.withLock({ runs }) {
                let asked = CACurrentMediaTime(), done = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { done.signal() }
                done.wait()
                let took = CACurrentMediaTime() - asked
                lock.withLock {
                    longest = max(longest, took)
                    if took > 0.25 { slow += 1 }
                    busy += took
                    free += 0.004
                }
                usleep(4000)
            }
        }
    }
    func take() -> String { lock.withLock { defer { (longest, slow) = (0, 0) }; return "the longest pause was \(Int(longest * 1000)) ms, \(slow) above 250 ms" } }
    /// For how much of the time since the last question the main thread had something to do, in percent.
    func share() -> Int { lock.withLock { defer { (busy, free) = (0, 0) }; return Int((busy / max(busy + free, 0.001) * 100).rounded()) } }
    func stop() { lock.withLock { runs = false } }
}

extension Try {
    /// Heavy things, as somebody with a whole semester in the app has them: how long does it stand still?
    func stress() async {
        func free() -> Int { Int(clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1_000_000) }
        let pulse = Pulse()
        defer { pulse.stop() }
        // Forty pages, each with many lines, like a scan of drawings.
        let begun = free(), sheet = CGRect(x: 0, y: 0, width: 595, height: 842)
        let pdf = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for page in 0..<14 {
                context.beginPage()
                for line in 0..<6_000 {
                    let path = UIBezierPath()
                    path.lineWidth = 0.2
                    let a = Double(line * 37 + page), b = Double(line * 91 + page * 7)
                    path.move(to: CGPoint(x: 20 + a.truncatingRemainder(dividingBy: 550), y: 20 + b.truncatingRemainder(dividingBy: 800)))
                    path.addCurve(to: CGPoint(x: 20 + b.truncatingRemainder(dividingBy: 550), y: 20 + a.truncatingRemainder(dividingBy: 800)), controlPoint1: CGPoint(x: 300, y: 100), controlPoint2: CGPoint(x: 100, y: 700))
                    path.stroke()
                }
            }
        }
        say("made \(pdf.count / 1000) KB in \(free() - begun) ms")
        let file = URL.temporaryDirectory.appending(path: "Heavy.pdf")
        try! pdf.write(to: file)
        let book = try! await store.importPages(file, in: nil)
        _ = pulse.take()
        store.update(book.id) { $0.down = nil }
        open(book.id)
        await wait(0.5)
        say("opened: " + pulse.take())
        // The overview draws every page, the app reads them, and somebody turns the pages.
        let all = Task.detached { for page in book.pages { _ = await Studio.picture(book, page, scale: 0.42) } }
        let others = (0..<3).map { part in
            Thread.detachedLoop(400) { at in
                let page = book.pages[(at * (part + 3)) % book.pages.count]
                if let leaf = Papers.page(book.id, book.print(page)) { _ = Papers.turn(leaf, filling: CGSize(width: 840, height: 1188)) }
            }
        }
        for index in [1, 2, 3, 9, 12, 13, 5] {
            desk.go(to: index)
            await wait(0.35)
        }
        say("turned pages of a heavy PDF: " + pulse.take())
        // A picture that is pasted meanwhile.
        let small = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200)).image { UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 200, height: 200)) }
        desk.insert(small)
        await wait(0.5)
        say("laid in a picture meanwhile: " + pulse.take())
        let waited = free()
        await all.value
        for one in others { while !one.isFinished { await wait(0.05) } }
        say("everything was drawn after \(free() - waited) ms more")
        // Opened and closed again at once, while its first pictures are still being drawn. "WRONG" comes from the page itself.
        let light = make(2, down: false)
        for turn in 0..<10 {
            open(book.id)
            await wait(0.02 + Double(turn % 5) * 0.05)
            desk.go(to: turn + 1)
            await wait(0.03)
            open(light)
            await wait(0.03)
        }
        await wait(2)
        say("opened a heavy PDF and closed it at once: " + pulse.take())
        // A large file that may be here already.
        let large = URL.temporaryDirectory.appending(path: "Large.pdf")
        try! Data(count: 200_000_000).write(to: large)
        await wait(0.1)
        _ = pulse.take()
        _ = await store.twin(of: large)
        await wait(0.1)
        say("looked for a file of 200 MB: " + pulse.take())
        // A page full of writing, and an eraser for whole strokes.
        Finger.kind = .pencil
        for many in [500, 5000] {
            let full = PKDrawing(strokes: (0..<many).map { one in
                let x = 30 + Double(one % 50) * 15.5, y = 60 + Double(one / 50) * (many > 1000 ? 9 : 40)
                return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<14).map { step in
                    PKStrokePoint(location: CGPoint(x: x + Double(step) * 0.8, y: y + sin(Double(step)) * 3), timeOffset: Double(step) * 0.01, size: CGSize(width: 2, height: 2), opacity: 1, force: 1, azimuth: 0, altitude: 1)
                }, creationDate: .now))
            })
            let written = store.add("Full", in: nil).id
            try! Disk.write(full.dataRepresentation(), to: Disk.ink(written, store[written]!.pages[0]))
            open(written)
            await wait(1.5)
            Eraser.kind = .stroke
            desk.pick(.eraser)
            await wait(0.3)
            _ = pulse.take()
            guard let page = strip.page, let window = view.window else { return check(false, "no page") }
            let whole = page.whole(in: strip), near = whole.width / page.size.width
            func seen(_ x: Double, _ y: Double) -> CGPoint { strip.convert(CGPoint(x: whole.minX + x * near, y: whole.minY + y * near), to: nil) }
            let finger = Finger(seen(40, 150), window, 0), start = CACurrentMediaTime()
            Finger.send([finger])
            var moves = 0
            while CACurrentMediaTime() - start < 2 {
                try? await Task.sleep(for: .milliseconds(7))
                let part = min((CACurrentMediaTime() - start) / 1.9, 1)
                finger.be(.moved, seen(40 + 700 * part, 150 + 120 * sin(part * 9)))
                Finger.send([finger])
                moves += 1
            }
            finger.be(.ended)
            Finger.send([finger])
            await wait(0.5)
            let left = strip.page?.drawing.strokes.count ?? -1
            say("erased \(many - left) of \(many) strokes with \(moves) moves in 2 s: " + pulse.take())
            check(left < many - 20, "the eraser took nothing away")
            strip.page?.canvas.undo.undo()
            await wait(0.3)
            check(strip.page?.drawing.strokes.count == many, "undo brings back \(strip.page?.drawing.strokes.count ?? -1) of \(many)")
        }
        // A window that is lower than its bars.
        for high in [70.0, 30, 84, 400] {
            desk.strip.frame.size.height = high
            desk.strip.layoutIfNeeded()
            await wait(0.1)
        }
        // A notebook that came without pages.
        var broken = Notebook(name: "Broken")
        (broken.pages, broken.open) = ([], -3)
        store.adopt(broken)
        open(broken.id)
        await wait(0.3)
        desk.copyPage()
        check(strip.page != nil, "the damaged notebook shows no page")
        say("low windows and a damaged notebook are fine")
    }
}

extension Thread {
    static func detachedLoop(_ times: Int, _ work: @escaping (Int) -> Void) -> Thread {
        let one = Thread { for at in 0..<times { autoreleasepool { work(at) } } }
        one.start()
        return one
    }
}
