import PencilKit
import SwiftUI
import UIKit

/// Views that may be gone by now.
private final class ShellView {
    weak var view: UIView?
    init(_ view: UIView) { self.view = view }
}

extension Try {
    /// "shell": something keeps a closed notebook alive, as iPadOS does where a menu or the keyboard was open in it. Two
    /// seconds later none of its pages may be left. A notebook that lies under another one is closed as well: shown again,
    /// it has to be as it was, with what has changed meanwhile, and one can write in it.
    func shell() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), tabs = Tabs(), way = Walk()
        UserDefaults.standard.set(true, forKey: "welcomed")
        for key in [Tabs.key, "tabs.open"] { UserDefaults.standard.removeObject(forKey: key) }
        desk.close()
        desk.strip.removeFromSuperview()
        guard let window = view.window else { return check(false, "no window") }

        let sheet = CGRect(x: 0, y: 0, width: 595, height: 842)
        let pdf = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for page in 0..<9 {
                context.beginPage()
                for line in 0..<30 { ("Page \(page + 1), line \(line + 1): every matrix is a map." as NSString).draw(at: CGPoint(x: 50, y: 50 + line * 24), withAttributes: [.font: UIFont.systemFont(ofSize: 14)]) }
            }
        }
        let host = UIHostingController(rootView: AnyView(Books(way: way).environment(tabs).environment(store).environment(cloud).environment(icloud).environment(reading)))
        host.traitOverrides.horizontalSizeClass = .regular
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)

        func go(_ books: [UUID]) { withTransaction(Transaction(animation: nil)) { way.path = books.map { .notebook($0) } } }
        func open(_ book: UUID) -> Desk? { Desk.opened.last { $0.notebook == book } }
        func pages(_ root: UIView) -> [ShellView] {
            (root is PageView || root is PKCanvasView || root is PrintView ? [ShellView(root)] : []) + root.subviews.flatMap(pages)
        }
        func left(_ all: [ShellView]) -> Int { all.filter { $0.view != nil }.count }
        func picture() -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: true) }
        }

        /// The Pencil writes a short line on the open page.
        func write(_ desk: Desk) async {
            desk.pick(.pen)
            await wait(0.7)
            Finger.kind = .pencil
            let finger = Finger(CGPoint(x: 420, y: 430), window, 0)
            Finger.send([finger])
            for step in 1...12 {
                await wait(0.016)
                finger.be(.moved, CGPoint(x: 420 + Double(step) * 8, y: 430 + Double(step % 3) * 2))
                Finger.send([finger])
            }
            finger.be(.ended)
            Finger.send([finger])
            await wait(2.5)
        }
        /// Whether the button to take it back is there.
        func steps(_ desk: Desk, _ name: String) async {
            let undo = desk.strip.undoes?.canvas.undo, own = UndoManager(), open = undo?.groupingLevel ?? -1
            // A step is closed with the next event of the system, and here none comes along: that is so with every undo manager.
            own.registerUndo(withTarget: self) { _ in }
            await wait(0.5)
            let before = own.groupingLevel
            Meanwhile.turn()
            await wait(0.1)
            say("\(name): the button \(desk.canUndo), the page \(undo?.canUndo ?? false), groups open \(open), in an undo manager of its own \(before), after a turn of the loop \(undo?.groupingLevel ?? -1) and \(own.groupingLevel)")
            // Then the button can't know of it yet, but the page does.
            check(before > 0 ? undo?.canUndo == true : desk.canUndo, "\(name): nothing to take back after writing")
        }

        for (round, down) in [false, true].enumerated() {
            let name = down ? "below each other" : "side by side"
            let file = URL.temporaryDirectory.appending(path: "Shell \(round).pdf")
            try! pdf.write(to: file)
            guard let book = try? await store.importPages(file, in: nil).id, let all = store[book]?.pages else { return check(false, "the PDF didn't come in") }
            if down { store.update(book) { $0.down = true } }
            for page in all { try! Disk.write(grid.dataRepresentation(), to: Disk.ink(book, page)) }
            let other = make(3, down: down)

            // Closed, and something keeps it.
            go([book])
            await wait(1)
            guard let kept = open(book) else { return check(false, "\(name): it didn't open") }
            kept.go(to: 4)
            await wait(0.8)
            kept.zoom(closer: true)
            await wait(0.6)
            await write(kept)
            await steps(kept, "\(name), the first time")
            kept.undo()
            await wait(0.6)
            check(!kept.canUndo, "\(name), the first time: there is still something to take back")
            let seen = pages(kept.strip), full = Weight.now / 1_000_000
            check(seen.count >= 6, "\(name): only \(seen.count) views at the beginning")
            go([])
            await wait(1)
            let soon = left(seen)
            await wait(3)
            say("\(name): of \(seen.count) views of its pages \(soon) are there a second after closing, \(left(seen)) after four; \(full) MB, then \(Weight.now / 1_000_000)")
            check(left(seen) == 0, "\(name): \(left(seen)) views of a closed notebook are still there")
            check(Desk.opened.isEmpty, "\(name): it still counts as open")

            // A new one of the same notebook has nothing to do with it.
            go([book])
            await wait(1)
            check(open(book) !== kept && open(book)?.strip.page?.canvas.drawing.strokes.count == 49, "\(name): the new one is not as it should be")

            // Another notebook comes over it.
            guard let low = open(book) else { return check(false, "\(name): it didn't open again") }
            low.go(to: 5)
            await wait(0.8)
            low.zoom(closer: true)
            await wait(0.6)
            let before = low.strip.look, was = pages(low.strip), zoom = low.zoom
            shots.append(("\(name), before", picture()))
            go([book, other])
            await wait(1)
            check(open(other) != nil, "\(name): the other one didn't open")
            await wait(3)
            say("\(name): under another one \(left(was)) of \(was.count) views are left")
            check(left(was) == 0, "\(name): \(left(was)) views under another notebook are still there")
            check(low.strip.desk == nil, "\(name): its strip wasn't emptied")
            // Meanwhile another device, or the AI, writes one more line on its page.
            let more = PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<6).map { step in
                PKStrokePoint(location: CGPoint(x: 400 + Double(step) * 6, y: 420), timeOffset: Double(step) * 0.01, size: CGSize(width: 7, height: 7), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }, creationDate: .now))
            let wrote = await Editor.change(all[5], of: book, in: store) { ink, _ in (PKDrawing(strokes: ink.strokes + [more]), nil) }
            check(wrote, "\(name): nothing could be written on a closed page")

            go([book])
            await wait(1.5)
            guard open(book) === low else {
                say("\(name): SwiftUI has made it anew, so nothing came back")
                continue
            }
            let now = low.strip.look
            say("\(name): back on page \(low.at + 1), zoom \(low.zoom) after \(zoom), \(low.strip.page?.canvas.drawing.strokes.count ?? -1) lines, corner \(now.map { "\($0.corner)" } ?? "-") after \(before.map { "\($0.corner)" } ?? "-")")
            check(low.at == 5, "\(name): page \(low.at + 1) is open and not 6")
            check(low.strip.page?.canvas.drawing.strokes.count == 50, "\(name): not the ink that is on the disk")
            check(abs(low.zoom - zoom) <= 2, "\(name): another zoom")
            if let now, let before { check(hypot(now.corner.x - before.corner.x, now.corner.y - before.corner.y) < 12, "\(name): another place of the page") }
            check(pages(low.strip).contains { $0.view is PrintView }, "\(name): nothing is printed")
            shots.append(("\(name), again", picture()))

            // One can write in it, and that is kept.
            await write(low)
            await steps(low, "\(name), again")
            low.flush()
            let disk = Disk.queue.sync { Disk.drawing(book, all[5]) }.strokes.count
            check(disk == 51, "\(name): \(disk) lines on the disk and not 51")
            low.undo()
            await wait(0.6)
            low.flush()
            let undone = Disk.queue.sync { Disk.drawing(book, all[5]) }.strokes.count
            check(undone == 50, "\(name): \(undone) lines after undo and not 50")
            low.go(to: 2)
            await wait(1)
            check(low.strip.page?.canvas.drawing.strokes.count == 49, "\(name): the third page isn't there")

            // There and back within a second: nothing has gone by then.
            go([book, other])
            await wait(0.6)
            go([book])
            await wait(3.5)
            if open(book) === low {
                check(low.strip.page != nil && low.strip.desk === low, "\(name): a quick way there and back left an empty strip")
                check(low.at == 2, "\(name): after a quick way back page \(low.at + 1) is open")
            }
            go([])
            await wait(1)

            // The whole window is closed, the last thing here. SwiftUI says nothing of it, so the pages have to hear it.
            guard down, StripView.instancesRespond(to: NSSelectorFromString("closed:")) else { continue }
            go([book])
            await wait(1)
            guard let gone = open(book), let scene = window.windowScene else { return check(false, "\(name): no notebook or no window to close") }
            check(Qwen.around.withLock { $0.open }, "an open notebook doesn't hold the private model back")
            await write(gone)
            NotificationCenter.default.post(name: UIScene.didDisconnectNotification, object: NSObject())
            check(!Desk.opened.isEmpty, "another window was closed, and the notebook in this one went with it")
            NotificationCenter.default.post(name: UIScene.didDisconnectNotification, object: scene)
            check(Desk.opened.isEmpty && store.inUse.isEmpty, "a notebook whose window was closed still counts as open")
            check(!Qwen.around.withLock { $0.open }, "a notebook whose window was closed holds the private model back")
            let last = Disk.queue.sync { Disk.drawing(book, all[gone.at]) }.strokes.count
            say("the window was closed: \(last) lines of page \(gone.at + 1) are on the disk, \(gone.strip.page?.canvas.drawing.strokes.count ?? -1) on the screen")
            check(last == gone.strip.page?.canvas.drawing.strokes.count, "what was written last in a window that was closed isn't kept")
            // Here the window is still there, and nobody may lose the pages in front of them.
            await wait(3)
            check(gone.strip.page != nil, "a page that can be seen was taken away")
            go([])
            await wait(1)
        }
    }
}
