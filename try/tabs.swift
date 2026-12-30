import PencilKit
import SwiftUI
import UIKit

/// Stands in for the windows of an iPad: which one a strip is in.
@MainActor enum Windows {
    static var of: [ObjectIdentifier: AnyObject] = [:]
}
extension StripView {
    var pane: AnyObject? { Windows.of[ObjectIdentifier(self)] ?? window?.windowScene }
}

@MainActor @Observable private final class Ways { var path: [Route] = [] }

/// A window of the app: a folder and the notebook that lies over it.
private struct Desktop: View {
    @Bindable var ways: Ways
    let tabs: Tabs
    var body: some View {
        NavigationStack(path: $ways.path) {
            Color.gray.navigationDestination(for: Route.self) { route in if case .notebook(let id) = route { NotebookView(id: id, path: $ways.path).id(id) } }
        }
        .environment(tabs)
    }
}

/// How long each frame took.
private final class Pace: NSObject {
    var frames: [Double] = []
    private var link: CADisplayLink?, last = 0.0
    func start() { frames = []; last = 0; link = CADisplayLink(target: self, selector: #selector(step)); link?.add(to: .main, forMode: .common) }
    func stop() { link?.invalidate() }
    @objc func step(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        if last > 0 { frames.append((now - last) * 1000) }
        last = now
    }
}

extension Try {
    private func stroke(_ at: CGPoint) -> PKStroke {
        PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: (0..<6).map { step in
            PKStrokePoint(location: CGPoint(x: at.x + Double(step) * 12, y: at.y), timeOffset: Double(step) * 0.01, size: CGSize(width: 7, height: 7), opacity: 1, force: 1, azimuth: 0, altitude: 1)
        }, creationDate: .now))
    }

    private func write(_ desk: Desk, _ at: CGPoint) {
        guard let canvas = desk.strip.page?.canvas else { return check(false, "no page to write on") }
        canvas.drawing = PKDrawing(strokes: canvas.drawing.strokes + [stroke(at)])
    }

    /// As NotebookView does it: the header says how high it is before the notebook is opened, or after it.
    private func put(_ id: UUID, bar: [Double] = [60], side: Double = 0, scene: AnyObject? = nil) -> Desk {
        let desk = Desk()
        if let scene { Windows.of[ObjectIdentifier(desk.strip)] = scene }
        desk.bar = bar[0]
        desk.open(id, in: store, reading: false)
        desk.strip.frame = view.bounds
        view.addSubview(desk.strip)
        desk.strip.layoutIfNeeded()
        for more in bar.dropFirst() { desk.bar = more }
        if side > 0 { desk.side = side }
        desk.strip.layoutIfNeeded()
        return desk
    }

    private func away(_ desk: Desk) {
        desk.close()
        desk.strip.removeFromSuperview()
        Windows.of[ObjectIdentifier(desk.strip)] = nil
    }

    private func picture() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }
    }

    /// How different two pictures are: the part of their dots that isn't the same.
    private func apart(_ one: UIImage, _ two: UIImage) -> Double {
        func bytes(_ image: UIImage) -> [UInt8] {
            guard let picture = image.cgImage else { return [] }
            var all = [UInt8](repeating: 0, count: picture.width * picture.height * 4)
            CGContext(data: &all, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
            return all
        }
        let first = bytes(one), second = bytes(two)
        guard first.count == second.count, !first.isEmpty else { return 1 }
        return Double(stride(from: 0, to: first.count, by: 4).count { abs(Int(first[$0]) - Int(second[$0])) > 60 }) / Double(first.count / 4)
    }

    func tabs() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        for key in ["bar", "bar.board", "bar.canvas", "dock", "bar.solid", "bar.glass", "tabs", "tabs.low", "tabs.size", "tabs.open", "answers.beside", "answers.width"] { UserDefaults.standard.removeObject(forKey: key) }
        UserDefaults.standard.set("pen", forKey: "tool")
        let side = make(5, down: false, wide: [2]), long = make(7, down: true, wide: [4]), other = make(2, down: false)
        let board = store.add("Board", in: nil, board: true).id
        try! Disk.write(grid.dataRepresentation(), to: Disk.ink(board, store[board]!.pages[0]))
        let middle = store.add("Middle", in: nil).id
        store.update(middle) { $0.canvas = true }

        say("— ink that was written a moment ago")
        for book in [side, long] {
            let first = put(book)
            await wait(0.6)
            write(first, CGPoint(x: 100, y: 1000))
            check(first.strip.page?.drawing.strokes.count == spots.count + 1, "the line isn't on the page")
            // The other one opens before this one has saved, as when a notebook is closed and opened again at once.
            let second = put(book)
            check(second.strip.page?.drawing.strokes.count == spots.count + 1, "opened again: \(second.strip.page?.drawing.strokes.count ?? -1) lines")
            check(!first.gone && !second.gone, "in the same window one of them left")
            away(first)
            check(store.inUse == [book], "after the first one closed, \(store.inUse.count) are open")
            // A page that was shown a moment ago is still taking its ink.
            await wait(0.3)
            write(second, CGPoint(x: 100, y: 1040))
            away(second)
            check(store.inUse.isEmpty, "after both closed, \(store.inUse.count) are open")
            let page = store[book]!.pages[0]
            check(Disk.queue.sync { Disk.drawing(book, page) }.strokes.count == spots.count + 2, "\(Disk.drawing(book, page).strokes.count) lines on the disk")
        }

        say("— the same notebook in two windows")
        let here = NSObject(), there = NSObject()
        do {
            let first = put(side, scene: here), beside = put(other, scene: there)
            await wait(0.6)
            write(first, CGPoint(x: 300, y: 1000))
            let second = put(side, scene: there)
            check(first.gone, "the first window still has it")
            check(!second.gone && !beside.gone, "the wrong one left")
            check(second.strip.page?.drawing.strokes.count == spots.count + 3, "the second window: \(second.strip.page?.drawing.strokes.count ?? -1) lines")
            // What still comes there counts no more.
            await wait(0.3)
            write(first, CGPoint(x: 300, y: 1040))
            write(second, CGPoint(x: 300, y: 1080))
            await wait(1.2)
            away(first)
            check(store.inUse == [side, other], "\(store.inUse.count) are open and not two")
            check(!second.gone, "the second window left too")
            let page = store[side]!.pages[0], kept = Disk.queue.sync { Disk.drawing(side, page) }
            check(kept.strokes.count == spots.count + 4, "\(kept.strokes.count) lines on the disk")
            check(kept.strokes.contains { abs($0.renderBounds.midY - 1080) < 4 } && !kept.strokes.contains { abs($0.renderBounds.midY - 1040) < 4 && $0.renderBounds.minX > 250 }, "the ink of the wrong window")
            // And back again.
            let third = put(side, scene: here)
            check(second.gone && !third.gone, "it didn't come back")
            away(second); away(third); away(beside)
            check(store.inUse.isEmpty, "\(store.inUse.count) are still open")
        }

        say("— canvas and notebook: whose tools are out")
        do {
            let first = put(middle)
            check(Kit.canvas, "a canvas has the tools of a notebook")
            let second = put(other)
            check(!Kit.canvas, "a notebook has the tools of a canvas")
            away(first)
            check(!Kit.canvas, "closing the canvas took the tools of the notebook")
            let third = put(middle)
            away(second)
            check(Kit.canvas, "closing the notebook took the tools of the canvas")
            away(third)
            check(!Kit.canvas, "the tools of the canvas are still out")
        }

        say("— a tab comes back as it was left")
        for (name, book, page) in [("side by side", side, 1), ("on its long side", side, 2), ("below each other", long, 3), ("whiteboard", board, 0), ("canvas", middle, 0)] {
            for (sort, bars, column) in [("", [100.0], 0.0), (", header grows", [48, 60, 100], 0), (", with the answers", [60, 100], 372)] {
                let first = put(book, bar: [100], side: column)
                if page > 0 { first.go(to: page) }
                await wait(1.2)
                guard let view = first.strip.page else { check(false, "\(name): no page"); continue }
                view.canvas.setZoomScale(view.canvas.zoomScale * 1.7, animated: false)
                await wait(0.2)
                view.canvas.contentOffset = CGPoint(x: view.canvas.contentOffset.x + 90, y: view.canvas.contentOffset.y + 130)
                await wait(0.9)
                let left = first.strip.look, seen = picture()
                let second = put(other)
                away(first)
                await wait(0.5)
                let again = put(book, bar: bars, side: column)
                away(second)
                let soon = again.strip.look
                await wait(1.4)
                let look = again.strip.look, now = picture()
                let far = left.flatMap { left in look.map { hypot($0.corner.x - left.corner.x, $0.corner.y - left.corner.y) } } ?? 999
                say("\(name)\(sort): page \(again.at), zoom \(short(left?.near ?? 0)) and \(short(look?.near ?? 0)), \(short(far)) points away, at once \(short(soon?.near ?? 0)); \(String(format: "%.2f", apart(seen, now) * 100)) % of the picture differs")
                check(again.at == page && look?.page == left?.page, "\(name)\(sort): page \(again.at) and not \(page)")
                check(abs((look?.near ?? 0) - (left?.near ?? 9)) < 0.02 && far < 1.5, "\(name)\(sort): not as it was left")
                check(abs((soon?.near ?? 0) - (left?.near ?? 9)) < 0.02, "\(name)\(sort): at first it looked different")
                check(apart(seen, now) < 0.01, "\(name)\(sort): the picture is another one")
                if sort.isEmpty || column > 0 { shots.append(("\(name)\(sort), left", seen)); shots.append(("\(name)\(sort), back", now)) }
                // A finger ends it: turned later, the page is laid out as always. From the folder it begins anew.
                away(again)
                let fresh = put(book, bar: [100])
                await wait(0.4)
                if book != board { check(abs((fresh.strip.look?.near ?? 0) - 1) < 0.02, "\(name)\(sort): from the folder it isn't as wide as the window") }
                away(fresh)
            }
        }

        say("— answers")
        do {
            let page = store[other]!.pages[0], lines = Disk.queue.sync { Disk.drawing(other, page) }.strokes.count
            let first = put(other), chat = Chat.of(other)
            chat.open(other, on: first)
            chat.draft = "half a quest"
            var finish: CheckedContinuation<Void, Never>?
            chat.ask(Turn(text: "What is this?"), page: Task { await withCheckedContinuation { finish = $0 }; return Data() }, along: [])
            await wait(0.2)
            check(chat.busy && Chat.of(other) === chat, "the answer that is coming isn't known")
            let web = chat.answers.web
            view.addSubview(web)
            let second = put(side)
            away(first)
            chat.close(first)
            check(web.superview == nil, "the answers stayed in the window")
            let again = put(other), same = Chat.of(other)
            same.open(other, on: again)
            check(same === chat && same.busy && same.turns.count == 1, "back again, the question is gone")
            check(same.draft == "half a quest", "what was typed is gone")
            view.addSubview(web)
            chat.close(first)
            check(web.superview != nil, "whoever had it before took the answers away")
            chat.close(again)
            away(again)
            // Deleted while the answer comes, and brought back afterwards.
            store.delete(.notebook(other))
            await wait(0.2)
            finish?.resume()
            await wait(1.5)
            check(!chat.busy, "the answer never ended")
            check(Chat.of(other) !== chat, "an answer that has ended is still coming")
            check(!FileManager.default.fileExists(atPath: Disk.root.appending(path: other.uuidString).path), "a folder came back for a deleted notebook")
            store.putBack(other)
            check(Disk.queue.sync { Disk.drawing(other, page) }.strokes.count == lines, "taken out of the trash, its ink is gone")
            let later = Chat.of(other)
            later.open(other)
            check(later.turns.count == 1, "the question wasn't kept: \(later.turns.count)")
            check(later.draft == "half a quest", "what was typed is gone")
            later.draft = ""
            let last = Chat.of(other)
            last.open(other)
            check(last.draft.isEmpty, "what was asked is typed once more")
            away(second)
        }

        say("— deleted in another window")
        do {
            let gone = make(2, down: false), first = put(gone, scene: here)
            await wait(0.5)
            write(first, CGPoint(x: 100, y: 1000))
            let page = store[gone]!.pages[0]
            store.delete(.notebook(gone))
            check(first.gone, "it is still open")
            write(first, CGPoint(x: 100, y: 1040))
            await wait(1)
            away(first)
            check(!FileManager.default.fileExists(atPath: Disk.root.appending(path: gone.uuidString).path), "a folder came back")
            store.putBack(gone)
            check(Disk.queue.sync { Disk.drawing(gone, page) }.strokes.count == spots.count + 1, "the last line is gone")
        }

        say("— whole windows")
        let ways = Ways(), tabs = Tabs()
        tabs.begin()
        let host = UIHostingController(rootView: Desktop(ways: ways, tabs: tabs).environment(store).environment(cloud).environment(icloud).environment(reading))
        host.traitOverrides.activeAppearance = .active
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        await wait(0.5)
        store.update(side) { $0.name = "Linear algebra" }
        store.update(long) { $0.name = "Exercise sheet 4" }
        ways.path = [.notebook(side)]
        await wait(1.8)
        check(tabs.open.count == 1, "\(tabs.open.count) tabs and not 1")
        shots.append(("one notebook", picture()))
        final class Weak { weak var desk: Desk?; init(_ desk: Desk?) { self.desk = desk } }
        var all: [Weak] = [Weak(Desk.opened.last)]
        let pace = Pace()
        var slow: [Double] = []
        func go(_ id: UUID, _ rest: Double = 1.6) async {
            pace.start()
            let start = CACurrentMediaTime()
            var plain = Transaction()
            plain.disablesAnimations = true
            withTransaction(plain) { ways.path = [.notebook(id)] }
            var there = 0.0
            while CACurrentMediaTime() - start < 2, there == 0 {
                await wait(0.004)
                if let desk = Desk.opened.last, desk.notebook == id, desk.strip.window != nil, desk.strip.page != nil { there = CACurrentMediaTime() - start }
            }
            await wait(rest)
            pace.stop()
            slow.append(pace.frames.max() ?? 0)
            all.append(Weak(Desk.opened.last))
            say("to \(store[id]?.name ?? ""): there after \(Int(there * 1000)) ms, longest frames \(pace.frames.sorted(by: >).prefix(4).map { String(Int($0)) }.joined(separator: " ")) ms, open \(Desk.opened.count), alive \(all.count { $0.desk != nil })")
        }
        await go(long)
        check(tabs.open.count == 2, "\(tabs.open.count) tabs and not 2")
        shots.append(("two notebooks", picture()))
        // The window of the AI is out in one of them, with something typed.
        Desk.opened.last?.togglePanel()
        await wait(1.2)
        Desk.opened.last?.go(to: 2)
        await wait(1.2)
        Desk.opened.last?.strip.page?.zoom(by: 1.5)
        await wait(1.2)
        let before = picture()
        shots.append(("with the AI beside it", before))
        await go(side)
        check(Desk.opened.last?.panel == false, "the AI came along to the other tab")
        await go(long, 0.05)
        shots.append(("back, right away", picture()))
        await wait(1.8)
        check(Desk.opened.last?.panel == true, "the AI is gone from its tab")
        let after = picture()
        shots.append(("back", after))
        say("back: \(String(format: "%.2f", apart(before, after) * 100)) % of the window differs")
        check(apart(before, after) < 0.02, "the tab came back different")
        for round in 0..<8 { await go([side, long, board, other][round % 4], round < 4 ? 1.3 : 0.15) }
        await wait(1.5)
        check(Desk.opened.count == 1, "\(Desk.opened.count) are open")
        let alive = all.count { $0.desk != nil }
        say("\(all.count) were opened, \(alive) are still in memory")
        check(alive <= 2, "\(alive) desks are still in memory")
        ways.path = []
        await wait(1.5)
        check(Desk.opened.isEmpty && store.inUse.isEmpty, "at home something is still open")
        shots.append(("home", picture()))
        say("tabs: \(wrong) things wrong")
    }
}
