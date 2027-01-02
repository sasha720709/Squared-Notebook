import PDFKit
import PencilKit
import SwiftUI
import UIKit
import os

/// How pages of PDFs were drawn until build 238, with Apple's own tiles. Only to compare with it: "apple" on the line.
final class OldPrint: PrintView {
    private var tiles: Tiled?

    override func show(_ page: Papers.Leaf?, _ size: CGSize) {
        tiles?.removeFromSuperview()
        if let tiles { Tiled.leave(tiles) }
        tiles = nil
        frame = CGRect(origin: .zero, size: size)
        guard let page else { return }
        let new = Tiled(page, size)
        addSubview(new)
        tiles = new
    }

    deinit { if let tiles { Tiled.leave(tiles) } }

    private final class Tiled: UIView {
        private final class Tiles: CATiledLayer {
            override class func fadeDuration() -> CFTimeInterval { 0.1 }
        }

        private struct State {
            var page: Papers.Leaf?
            var busy = 0
        }

        override class var layerClass: AnyClass { Tiles.self }
        private let state: OSAllocatedUnfairLock<State>
        private let size: CGSize
        private static let leaving = OSAllocatedUnfairLock<[ObjectIdentifier: Tiled]>(uncheckedState: [:])
        static let drawn = OSAllocatedUnfairLock(initialState: 0)

        init(_ page: Papers.Leaf, _ size: CGSize) {
            (state, self.size) = (OSAllocatedUnfairLock(uncheckedState: State(page: page)), size)
            super.init(frame: CGRect(origin: .zero, size: size))
            backgroundColor = .clear
            isOpaque = false
            isUserInteractionEnabled = false
            guard let tiles = layer as? CATiledLayer else { return }
            tiles.tileSize = CGSize(width: 1024, height: 1024)
            tiles.levelsOfDetail = 5
            tiles.levelsOfDetailBias = 4
        }

        required init?(coder: NSCoder) { fatalError("not from a storyboard") }

        nonisolated static func leave(_ one: Tiled) {
            one.state.withLockUnchecked { $0.page = nil }
            leaving.withLockUnchecked { $0[ObjectIdentifier(one)] = one }
            one.done(0)
        }

        private nonisolated func done(_ tiles: Int) {
            let over = state.withLockUnchecked { state in
                state.busy -= tiles
                return state.page == nil && state.busy == 0
            }
            guard over, let one = Self.leaving.withLockUnchecked({ $0.removeValue(forKey: ObjectIdentifier(self)) }) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { withExtendedLifetime(one) {} }
        }

        override func draw(_ rect: CGRect) {}

        override func draw(_ layer: CALayer, in context: CGContext) {
            let page = state.withLockUnchecked { state in
                if state.page != nil { state.busy += 1 }
                return state.page
            }
            guard let page else { return }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(context.boundingBoxOfClipPath)
            Papers.draw(page, filling: size, in: context) { state.withLockUnchecked { $0.page != nil } }
            Self.drawn.withLock { $0 += 1 }
            done(1)
        }
    }

    static var drawn: Int { Tiled.drawn.withLock { $0 } }
}

/// Something in the same window that SwiftUI has to lay out anew at every frame.
@Observable final class Ticker { var count = 0 }

private struct Restless: View {
    let ticker: Ticker
    var body: some View {
        HStack(spacing: CGFloat(ticker.count % 5)) {
            ForEach(0..<(ticker.count % 6 + 2), id: \.self) { at in Text("\(ticker.count * (at + 7))").font(.system(size: 9 + CGFloat((ticker.count + at) % 9))).padding(CGFloat(ticker.count % 4)) }
        }
        .background(.regularMaterial, in: Capsule())
    }
}

private struct Viewer: View {
    let url: URL, ticker: Ticker
    var body: some View {
        NavigationStack {
            DocumentView(url: url)
                .navigationTitle("Page \(ticker.count)")
                .toolbar { if ticker.count % 3 > 0 { Button("\(ticker.count)") {} } }
        }
        .overlay(alignment: .bottom) { Restless(ticker: ticker) }
    }
}

extension Try {
    private func write(_ text: String, _ at: CGPoint, _ size: Double = 14) { (text as NSString).draw(at: at, withAttributes: [.font: UIFont.systemFont(ofSize: size), .foregroundColor: UIColor.black]) }

    /// - Parameter lines: how many lines are drawn on each page, to make it heavy.
    private func sheets(_ count: Int, lines: Int = 0) -> URL {
        let sheet = CGRect(x: 0, y: 0, width: 595, height: 842)
        let data = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for page in 0..<count {
                context.beginPage()
                UIColor.systemBlue.setStroke()
                UIBezierPath(rect: sheet.insetBy(dx: 6, dy: 6)).stroke()
                write("Page \(page + 1)", CGPoint(x: 40, y: 30), 30)
                for line in 0..<30 { write("Line \(line) of page \(page + 1) has words that somebody wants to read sharply.", CGPoint(x: 40, y: 80 + Double(line) * 24)) }
                UIColor.gray.setStroke()
                for line in 0..<lines {
                    let path = UIBezierPath(), a = Double(line * 37 + page), b = Double(line * 91 + page * 7)
                    path.lineWidth = 0.2
                    path.move(to: CGPoint(x: 20 + a.truncatingRemainder(dividingBy: 550), y: 20 + b.truncatingRemainder(dividingBy: 800)))
                    path.addLine(to: CGPoint(x: 20 + b.truncatingRemainder(dividingBy: 550), y: 20 + a.truncatingRemainder(dividingBy: 800)))
                    path.stroke()
                }
            }
        }
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "Sheets.pdf")
        try! Disk.write(data, to: file)
        return file
    }

    /// "pieces": a page of a PDF becomes sharp wherever one goes and however near one comes, nothing stands still meanwhile, and
    /// no piece is kept for nothing. "pieces race": see below.
    func pieces() async {
        if CommandLine.arguments.contains("race") { return await race() }
        let pulse = Pulse(), apple = CommandLine.arguments.contains("apple")
        defer { pulse.stop() }
        func now() -> Double { CACurrentMediaTime() * 1000 }
        /// Waits until what is seen of the open page is sharp.
        func sharp(_ what: String, within most: Double = 1500, far: Bool = false) async {
            let begun = now()
            if apple { await wait(1) } else { while strip.page?.leaf.sharp != true, now() - begun < most + 1000 { await wait(0.004) } }
            let took = now() - begun, paused = pulse.take()
            // The last one comes gently, and a page far away fades in.
            await wait(far ? 0.45 : 0.15)
            let (off, crisp) = off()
            say("\(what): sharp after \(Int(took)) ms, \(strip.page?.leaf.parts ?? -1) pieces, differs by \(short(off)), its edges are \(Int(crisp * 100))% as hard, \(paused)")
            if !apple { check(took < most, "\(what): not sharp after \(Int(took)) ms") }
            check(off < 12, "\(what): it isn't the page that should be there, it differs by \(short(off))")
            await rest()
        }
        /// What this check itself has held up doesn't count.
        func rest() async {
            await wait(0.04)
            _ = pulse.take()
        }
        /// How much the page on the screen differs from the page as it is, from 0 to 255, and how hard its edges are beside those.
        func off() -> (Double, Double) {
            guard let page = strip.page, let window = view.window, let book = desk.notebook.flatMap({ store[$0] }), let leaf = Papers.page(book.id, book.print(page.id)) else { return (255, 0) }
            let all = page.leaf.convert(page.leaf.bounds, to: window).intersection(strip.convert(strip.bounds, to: window)).insetBy(dx: 12, dy: 12)
            let box = CGRect(x: all.midX.rounded() - min(all.width / 2, 200).rounded(), y: all.midY.rounded() - min(all.height / 2, 200).rounded(), width: 2 * min(all.width / 2, 200).rounded(), height: 2 * min(all.height / 2, 200).rounded())
            guard box.width > 20, box.height > 20 else { return (255, 0) }
            let format = UIGraphicsImageRendererFormat()
            format.scale = window.traitCollection.displayScale
            format.opaque = true
            let real = UIGraphicsImageRenderer(size: box.size, format: format).image { _ in window.drawHierarchy(in: window.bounds.offsetBy(dx: -box.minX, dy: -box.minY), afterScreenUpdates: false) }
            let spot = page.leaf.convert(box, from: window), near = box.width * format.scale / spot.width
            guard let meant = Papers.piece(leaf, page.leaf.bounds.size, CGRect(x: spot.minX * near, y: spot.minY * near, width: box.width * format.scale, height: box.height * format.scale), near, wanted: { true }), let seen = real.cgImage else { return (255, 0) }
            let wide = meant.width, high = meant.height
            func gray(_ image: CGImage) -> [UInt8] {
                var all = [UInt8](repeating: 0, count: wide * high)
                all.withUnsafeMutableBytes { bytes in
                    let context = CGContext(data: bytes.baseAddress, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
                    context?.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: high))
                }
                return all
            }
            let a = gray(seen), b = gray(meant)
            var sum = 0, hard = 0, meantHard = 0
            for at in 1..<a.count {
                sum += abs(Int(a[at]) - Int(b[at]))
                let one = Int(a[at]) - Int(a[at - 1]), two = Int(b[at]) - Int(b[at - 1])
                (hard, meantHard) = (hard + one * one, meantHard + two * two)
            }
            return (Double(sum) / Double(a.count), Double(hard) / Double(max(meantHard, 1)))
        }
        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }))
        }

        let light = try! await store.importPages(sheets(12), in: nil)
        store.update(light.id) { $0.down = nil }
        await rest()
        open(light.id)
        await sharp("opened")
        shot("pieces, opened")
        for page in [1, 2, 3, 7, 11, 4] {
            desk.go(to: page)
            await wait(0.02)
            await sharp("page \(page + 1)", far: true)
        }
        desk.go(to: 5)
        await wait(0.02)
        if !apple, strip.page?.leaf.sharp == false {
            let (off, crisp) = off()
            say("before it is sharp it differs by \(short(off)), its edges are \(Int(crisp * 100))% as hard")
        }
        await sharp("page 6", far: true)
        // From far and from near.
        guard let canvas = strip.page?.canvas else { return check(false, "no page") }
        let fit = canvas.zoomScale
        for near in [1.25, 2, 3.7, 7, 1.1, 1] {
            canvas.setZoomScale(min(max(fit * near, canvas.minimumZoomScale), canvas.maximumZoomScale), animated: false)
            await wait(0.02)
            await sharp("\(near) times as near")
            if near == 3.7 || near == 2 { shot("pieces, \(near) times as near") }
        }
        // Slowly, as between two fingers.
        for step in 0...90 {
            canvas.setZoomScale(min(fit * pow(5, Double(step) / 90), canvas.maximumZoomScale), animated: false)
            await wait(0.011)
        }
        say("came nearer in 90 steps: \(pulse.take()), \(strip.page?.leaf.parts ?? -1) pieces at its end")
        await sharp("after that")
        // Around on it.
        var most = 0
        for step in 0..<240 {
            let way = Double(step) / 240 * 4 * .pi, room = CGSize(width: max(canvas.contentSize.width - canvas.bounds.width, 0), height: max(canvas.contentSize.height - canvas.bounds.height, 0))
            canvas.contentOffset = CGPoint(x: room.width * (0.5 + 0.5 * sin(way)), y: room.height * (0.5 - 0.5 * cos(way * 0.5)))
            most = max(most, strip.page?.leaf.parts ?? 0)
            await wait(0.008)
        }
        say("moved around on it: \(pulse.take()), at most \(most) pieces")
        if !apple { check(most <= 40, "\(most) pieces at once") }
        await sharp("after that")
        canvas.setZoomScale(fit, animated: false)
        await sharp("as it was")
        if !apple {
            // Memory is short: what is seen stays.
            canvas.setZoomScale(min(fit * 3, canvas.maximumZoomScale), animated: false)
            await sharp("3 times as near")
            await wait(0.3)
            let before = strip.page?.leaf.parts ?? 0
            PrintView.slim()
            say("memory is short: \(before) pieces become \(strip.page?.leaf.parts ?? -1)")
            check(strip.page?.leaf.sharp == true, "what is seen went away too")
            canvas.setZoomScale(fit, animated: false)
            await sharp("as it was")
            // Something covers it all for a while.
            let strip = strip
            strip.removeFromSuperview()
            await wait(2.6)
            check(strip.page.map { $0.leaf.parts > 0 } == true, "covered, it lost its pieces")
            view.addSubview(strip)
            await wait(0.05)
            check(strip.page?.leaf.sharp == true, "uncovered, it isn't sharp at once")
            // Pages that nobody sees keep nothing.
            desk.go(to: 6)
            await wait(3)
            let others = alive().filter { $0.view !== strip.page }.map(\.view.leaf.parts)
            check(others.allSatisfy { $0 == 0 }, "pages that nobody sees have \(others) pieces")
        }
        // Windows of other sizes.
        for size in [CGSize(width: 500, height: 800), CGSize(width: 840, height: 400), CGSize(width: 300, height: 860), view.bounds.size] {
            strip.frame = CGRect(origin: .zero, size: size)
            strip.layoutIfNeeded()
            await wait(0.02)
            await sharp("\(Int(size.width)) x \(Int(size.height))")
        }
        // One below the other.
        store.update(light.id) { $0.down = true }
        open(light.id)
        await sharp("below each other")
        shot("pieces, below each other")
        let roller = Roller()
        func scrolled(_ view: UIView) -> UIScrollView? { (view as? UIScrollView).flatMap { $0 is PKCanvasView ? nil : $0 } ?? view.subviews.lazy.compactMap(scrolled).first }
        roller.canvas = scrolled(strip)
        roller.start()
        // Not beyond the last page.
        for _ in 0..<150 { if let all = roller.canvas, all.contentOffset.y < all.contentSize.height - all.bounds.height * 1.3 { await wait(0.01) } }
        roller.stop()
        say("thrown downwards: \(pulse.take()), \(alive().map { "\($0.index + 1): \($0.view.leaf.parts)" }.joined(separator: ", "))")
        await wait(1)
        if !apple { for one in alive() where one.place.intersects(strip.bounds.insetBy(dx: 0, dy: 20)) { check(one.view.leaf.sharp, "page \(one.index + 1) isn't sharp, at \(one.place)") } }
        shot("pieces, after it was thrown")
        // Heavy pages, turned quickly.
        let heavy = try! await store.importPages(sheets(16, lines: 12_000), in: nil)
        store.update(heavy.id) { $0.down = nil }
        await rest()
        open(heavy.id)
        await sharp("a heavy one opened", within: 6000)
        for page in [1, 2, 3, 4, 5, 9, 10, 11, 12, 15] {
            desk.go(to: page)
            await wait(0.12)
        }
        say("heavy pages turned: \(pulse.take())")
        await sharp("the last of them", within: 6000)
        shot("pieces, heavy")
        desk.close()
        desk.strip.removeFromSuperview()
        desk = Desk()
        await wait(1.5)
        say("closed: \(PrintView.living) views for printed pages are left, \(short(Double(Weight.now) / 1e6)) MB")
    }

    /// "pieces race": pieces are drawn without an end, while SwiftUI has to lay out the same window at every frame. On iPadOS 26 and
    /// macOS 26 the threads of Apple's tiles ("apple") may then lay it out themselves, which closes the app. "viewer": in the library.
    private func race() async {
        let apple = CommandLine.arguments.contains("apple"), viewer = CommandLine.arguments.contains("viewer")
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), tabs = Tabs(), ticker = Ticker(), way = Walk()
        UserDefaults.standard.set(true, forKey: "welcomed")
        tabs.begin()
        desk.close()
        desk.strip.removeFromSuperview()
        let file = sheets(40, lines: 300), book = try! await store.importPages(file, in: nil)
        store.update(book.id) { $0.down = nil }
        let host: UIViewController
        if viewer {
            host = UIHostingController(rootView: Viewer(url: file, ticker: ticker))
        } else {
            host = UIHostingController(rootView: Books(way: way).overlay(alignment: .bottom) { Restless(ticker: ticker) }.environment(tabs).environment(store).environment(cloud).environment(icloud).environment(reading))
        }
        host.traitOverrides.activeAppearance = .active
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        withTransaction(Transaction(animation: nil)) { way.path = [.notebook(book.id)] }
        await wait(1.5)
        func find<One: UIView>(_ kind: One.Type, _ view: UIView) -> One? { view as? One ?? view.subviews.lazy.compactMap { find(kind, $0) }.first }
        let begun = CACurrentMediaTime(), pulse = Pulse()
        defer { pulse.stop() }
        var turns = 0
        while CACurrentMediaTime() - begun < 45 {
            turns += 1
            if viewer, let reader = find(ReaderView.self, host.view) {
                if turns % 3 == 0 { reader.setZoomScale(reader.fit * [1, 2.2, 1.4, 5, 3, 1.1][turns / 3 % 6], animated: false) }
                reader.contentOffset = CGPoint(x: max(reader.contentSize.width - reader.bounds.width, 0) * Double(turns * 7 % 10) / 10, y: max(reader.contentSize.height - reader.bounds.height, 0) * Double(turns * 13 % 97) / 97)
            } else if let strip = find(StripView.self, host.view), let desk = strip.desk {
                if turns % 4 == 0 { desk.go(to: turns / 4 % 40) }
                if let canvas = strip.page?.canvas { canvas.setZoomScale(min(max(canvas.minimumZoomScale * [1, 2, 3.3, 1.5][turns % 4], canvas.minimumZoomScale), canvas.maximumZoomScale), animated: false) }
            } else { return check(false, "nothing is open") }
            // A change, and then the main thread has something to do before it lays it out.
            for _ in 0..<3 {
                ticker.count += 1
                usleep(6000)
                await wait(0.004)
            }
        }
        say("\(turns) times elsewhere, \(ticker.count) changes, \(apple ? "\(OldPrint.drawn) tiles by Apple, " : "")\(pulse.take())")
        shots.append(("race" + (viewer ? ", viewer" : ""), UIGraphicsImageRenderer(size: host.view.bounds.size).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
    }
}
