import PDFKit
import SwiftUI
import UIKit

extension Try {
    /// "reader": a PDF that lies in the library, read with the app's own view. Pages of many shapes, windows of many sizes, its
    /// links, selected words, heavy pages, one with a password and one that is damaged.
    func reads() async {
        let pulse = Pulse()
        defer { pulse.stop() }
        desk.close()
        desk.strip.removeFromSuperview()
        func file(_ name: String, _ data: Data?) -> URL {
            let url = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: name + ".pdf")
            try! Disk.write(data ?? Data("not a PDF at all".utf8), to: url)
            return url
        }
        func write(_ text: String, _ at: CGPoint, _ size: Double = 14) { (text as NSString).draw(at: at, withAttributes: [.font: UIFont.systemFont(ofSize: size), .foregroundColor: UIColor.black]) }
        // Upright, on its side, a slide, a small one, a very long one.
        let shapes = [CGSize(width: 595, height: 842), CGSize(width: 595, height: 842), CGSize(width: 842, height: 595), CGSize(width: 720, height: 405), CGSize(width: 300, height: 300),
                      CGSize(width: 595, height: 842), CGSize(width: 595, height: 842), CGSize(width: 595, height: 4200), CGSize(width: 595, height: 842), CGSize(width: 595, height: 842)]
        let plain = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: shapes[0])).pdfData { context in
            for (index, shape) in shapes.enumerated() {
                context.beginPage(withBounds: CGRect(origin: .zero, size: shape), pageInfo: [:])
                UIColor.systemBlue.setStroke()
                UIBezierPath(rect: CGRect(origin: .zero, size: shape).insetBy(dx: 6, dy: 6)).stroke()
                write("Page \(index + 1)", CGPoint(x: 40, y: 40), 30)
                for line in 0..<Int((shape.height - 120) / 24) { write("Line \(line) has words that somebody may want to copy.", CGPoint(x: 40, y: 96 + Double(line) * 24)) }
            }
        }
        let made = PDFDocument(data: plain)!
        // One is turned, one is cut.
        made.page(5)?.rotation = 90
        made.page(6)?.setBounds(CGRect(x: 30, y: 300, width: 420, height: 500), for: .cropBox)
        if let first = made.page(0), let goal = made.page(8) {
            let link = PDFAnnotation(bounds: CGRect(x: 40, y: 842 - 96 - 5 * 24 - 20, width: 360, height: 22), forType: .link, withProperties: nil)
            link.action = PDFActionGoTo(destination: PDFDestination(page: goal, at: CGPoint(x: 0, y: 421)))
            first.addAnnotation(link)
            let mark = PDFAnnotation(bounds: CGRect(x: 36, y: 842 - 96 - 10 * 24 - 20, width: 370, height: 22), forType: .highlight, withProperties: nil)
            mark.color = .yellow
            first.addAnnotation(mark)
        }

        var host: UIViewController!
        func put(_ url: URL, _ size: CGSize) async {
            if host != nil {
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
            host = UIHostingController(rootView: DocumentView(url: url))
            host.traitOverrides.activeAppearance = .active
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(1)
        }
        func find<One: UIView>(_ kind: One.Type, _ view: UIView? = nil) -> One? {
            let view = view ?? host.view!
            return view as? One ?? view.subviews.lazy.compactMap { find(kind, $0) }.first
        }
        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        let sizes = [("an iPad on its side", CGSize(width: 1100, height: 760)), ("an upright one", CGSize(width: 760, height: 1000)), ("a narrow window", CGSize(width: 375, height: 760)), ("very low", CGSize(width: 900, height: 330))]

        await put(file("Shapes", made.dataRepresentation()), sizes[0].1)
        guard let reader = find(ReaderView.self), let window = view.window else { return check(false, "the pages aren't there") }
        check(reader.places.count == shapes.count, "\(reader.places.count) pages")
        check(abs(reader.contentOffset.y + reader.adjustedContentInset.top) < 1, "it begins at \(reader.contentOffset.y), the bar is \(reader.adjustedContentInset.top) high")
        check(reader.adjustedContentInset.top > 20, "its beginning lies under the bar: \(reader.adjustedContentInset.top)")
        shot("reader, \(sizes[0].0)")
        // Another window, and it still shows the same place.
        reader.go(to: 6, 0.3)
        await wait(0.6)
        shot("reader, the cut page")
        for (name, size) in sizes + [sizes[0]] {
            host.view.frame = CGRect(origin: .zero, size: size)
            await wait(0.5)
            let at = reader.reading
            check(at.page == 6 && abs(at.part - 0.3) < 0.03, "\(name): page \(at.page + 1), \(at.part)")
            check(abs(reader.sheet.frame.width - reader.bounds.width) < 1, "\(name): \(reader.sheet.frame.width) wide of \(reader.bounds.width)")
            check(reader.near.count <= 9, "\(name): \(reader.near.count) pages are alive")
            shot("reader, \(name)")
        }
        // In small steps, as a window is pulled.
        _ = pulse.take()
        for step in 0..<60 {
            host.view.frame = CGRect(x: 0, y: 0, width: 1100 - step * 10, height: 760 - step * 3)
            await wait(0.016)
        }
        say("the window is pulled smaller: \(pulse.take())")
        check(reader.reading.page == 6, "after that page \(reader.reading.page + 1)")
        host.view.frame = CGRect(origin: .zero, size: sizes[0].1)
        await wait(0.4)
        // To the end, and every page is there once.
        for page in 0..<shapes.count {
            reader.go(to: page)
            await wait(0.15)
            check(reader.near[page]?.superview === reader.sheet, "page \(page + 1) isn't there")
            check(reader.sheet.subviews.count == reader.near.count, "\(reader.sheet.subviews.count) pages lie there, \(reader.near.count) are meant to")
        }
        await wait(0.6)
        shot("reader, the end")
        reader.setZoomScale(reader.fit * 4, animated: false)
        await wait(1)
        shot("reader, from near")
        reader.setZoomScale(reader.minimumZoomScale, animated: false)
        await wait(0.8)
        shot("reader, from far")
        reader.setZoomScale(reader.fit, animated: false)
        reader.go(to: 0)
        await wait(0.5)

        // A finger on the words.
        func place(_ x: Double, _ y: Double, on index: Int = 0) -> CGPoint {
            let page = reader.near[index]!
            return page.convert(CGPoint(x: x / 595 * page.bounds.width, y: y / 842 * page.bounds.height), to: nil)
        }
        func touch(_ from: CGPoint, hold: Double = 0.05, to: CGPoint? = nil, count: Int = 1) async {
            let finger = Finger(from, window, 0)
            finger.tap(count)
            Finger.send([finger])
            await wait(hold)
            if let to {
                for step in 1...10 {
                    finger.be(.moved, CGPoint(x: from.x + (to.x - from.x) * Double(step) / 10, y: from.y + (to.y - from.y) * Double(step) / 10))
                    Finger.send([finger])
                    await wait(0.016)
                }
            }
            finger.be(.ended)
            Finger.send([finger])
        }
        await touch(place(70, 96 + 2 * 24 + 8), hold: 0.9)
        await wait(0.5)
        let one = reader.marked?.chosen.text ?? ""
        check(!one.isEmpty && one.count < 12, "held, it selects “\(one)”")
        shot("reader, a word")
        await touch(place(70, 96 + 2 * 24 + 8), hold: 0.9, to: place(200, 96 + 4 * 24 + 8))
        await wait(0.5)
        let some = reader.marked?.chosen.text ?? "", before = reader.contentOffset
        check(some.count > 60, "pulled on, it selects “\(some)”")
        if let marked = reader.marked {
            let box = marked.chosen.lines.last ?? .zero
            await touch(marked.convert(CGPoint(x: box.maxX, y: box.maxY + 2), to: nil), to: marked.convert(CGPoint(x: box.maxX + 60, y: box.maxY + 120), to: nil))
            await wait(0.5)
            check((reader.marked?.chosen.text ?? "").count > some.count + 30, "the knob was pulled: “\(reader.marked?.chosen.text ?? "")”")
            check(reader.contentOffset == before, "pulling the knob moved the pages")
        }
        shot("reader, words")
        // Held only for a moment, on a page whose words take longer to read: they are chosen a little later, unless something else was done.
        for (name, other) in [("alone", false), ("with a swipe after it", true)] {
            let page = other ? 1 : 2
            reader.go(to: page)
            await wait(0.4)
            check(reader.near[page]?.chosen.looked == false, "a word held for a moment, \(name): the words of page \(page + 1) were known before")
            Task { await Studio.ask { Thread.sleep(forTimeInterval: 0.9) } }
            await wait(0.02)
            let word = reader.near[page]!.convert(CGPoint(x: reader.near[page]!.bounds.width * 0.11, y: reader.near[page]!.bounds.height * (page == 2 ? 0.177 : 0.1267)), to: nil)
            await touch(word, hold: 0.45)
            if other {
                await wait(0.1)
                await play([Glide(from: CGPoint(x: word.x + 300, y: word.y + 300), to: CGPoint(x: word.x + 300, y: word.y + 200), long: 0.1)], steady: true)
            }
            await wait(1.1)
            let text = reader.marked?.chosen.text ?? ""
            check(text.isEmpty == other, "a word held for a moment, \(name): “\(text)” is chosen")
            reader.drop()
        }
        // A throw goes as far as in any other list.
        let usual = UIScrollView(frame: host.view.bounds)
        usual.contentSize = CGSize(width: usual.bounds.width, height: 9000)
        var ways: [Double] = []
        for list in [reader, usual] as [UIScrollView] {
            if list === usual { view.addSubview(usual) } else { reader.go(to: 0) }
            await wait(0.4)
            // The window may be smaller than the view.
            let part = list.convert(window.bounds, from: nil).intersection(list.bounds), from = list.contentOffset.y, at = list.convert(CGPoint(x: part.maxX - 90, y: part.maxY - 120), to: nil), pan = list.panGestureRecognizer
            say("a throw from \(Int(at.x)) \(Int(at.y)) on \(window.hitTest(at, with: nil).map { "\(type(of: $0))" } ?? "nothing"), the list hears touches \(pan.allowedTouchTypes), at least \(pan.minimumNumberOfTouches), scrolls \(list.isScrollEnabled)")
            await play([Glide(from: at, to: CGPoint(x: at.x, y: at.y - 380), long: 0.16, lift: 0.005)], steady: true)
            await wait(3)
            ways.append(list.contentOffset.y - from)
        }
        usual.removeFromSuperview()
        say("a throw goes \(Int(ways[0])) points, in an ordinary list \(Int(ways[1]))")
        check(ways[0] >= ways[1] * 0.75, "a throw in the viewer stops early: \(Int(ways[0])) points instead of \(Int(ways[1]))")
        reader.go(to: 0)
        await wait(0.4)
        await touch(place(70, 96 + 2 * 24 + 8), hold: 0.9, to: place(200, 96 + 4 * 24 + 8))
        await wait(0.5)
        let taps = (reader.gestureRecognizers ?? []).filter { $0 is UITapGestureRecognizer || $0 is UIPanGestureRecognizer }, ear = Ear()
        ear.listen(to: reader)
        // Inside of the window, which is narrower than the view on some of these Macs.
        await touch(place(430, 300))
        await wait(0.7)
        if reader.marked != nil {
            say("heard: \(ear.told.joined(separator: ", ")); \(taps.map { "\(type(of: $0)) \($0.state.rawValue) \($0.isEnabled)" }.joined(separator: ", "))")
            await touch(place(430, 320))
            await wait(0.7)
            say("after a second tap \(reader.marked == nil ? "they are gone" : "they are still selected")")
        }
        check(reader.marked == nil, "the words are still selected")
        await touch(place(120, 96 + 10 * 24 + 8))
        await wait(0.6)
        check(reader.reading.page == 0, "a tap on plain words goes to page \(reader.reading.page + 1)")
        await touch(place(120, 96 + 5 * 24 + 8))
        await wait(1.5)
        let there = reader.reading
        check(there.page == 8 && abs(there.part - 0.5) < 0.05, "the link leads to page \(there.page + 1), \(there.part)")
        reader.go(to: 0)
        await wait(0.4)
        await touch(place(300, 200))
        await wait(0.05)
        await touch(place(300, 200), count: 2)
        await wait(1)
        check(reader.zoomScale > reader.fit * 1.8, "two taps: \(reader.zoomScale / reader.fit)")
        await touch(CGPoint(x: 500, y: 400))
        await wait(0.05)
        await touch(CGPoint(x: 500, y: 400), count: 2)
        await wait(1)
        check(abs(reader.zoomScale - reader.fit) < 0.01, "two taps again: \(reader.zoomScale / reader.fit)")

        // Heavy pages, each with thousands of lines, scrolled quickly.
        let heavy = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: shapes[0])).pdfData { context in
            for page in 0..<40 {
                context.beginPage()
                let path = UIBezierPath()
                for line in 0..<12_000 {
                    path.move(to: CGPoint(x: Double((line * 7919 + page) % 595), y: Double((line * 104_729) % 842)))
                    path.addLine(to: CGPoint(x: Double((line * 1299 + 40) % 595), y: Double((line * 15_485) % 842)))
                }
                path.lineWidth = 0.2
                path.stroke()
                write("Page \(page + 1)", CGPoint(x: 40, y: 40), 40)
            }
        }
        // What this check itself has held up doesn't count.
        await wait(0.04)
        _ = pulse.take()
        await put(file("Heavy", heavy), sizes[0].1)
        say("a heavy one of \(heavy.count / 1_000_000) MB is opened: \(pulse.take())")
        guard let second = find(ReaderView.self) else { return check(false, "the heavy pages aren't there") }
        let weight = Weight.now
        for step in 0..<240 {
            second.contentOffset.y = Double(step) * 200
            if step % 40 == 0 { check(second.near.count <= 9, "\(second.near.count) heavy pages are alive") }
            await wait(0.016)
        }
        say("scrolled through: \(pulse.take()), \((Weight.now - weight) / 1_000_000) MB more, \(second.near.count) pages alive")
        await wait(3)
        shot("reader, heavy")
        say("a moment later: \(pulse.take()), \((Weight.now - weight) / 1_000_000) MB more")

        // With a password Apple's own view asks for it. What isn't a PDF says so.
        let secret = UIGraphicsPDFRendererFormat()
        secret.documentInfo = [kCGPDFContextUserPassword as String: "secret", kCGPDFContextOwnerPassword as String: "secret"]
        await put(file("Secret", UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: shapes[0]), format: secret).pdfData { $0.beginPage(); write("Secret", CGPoint(x: 40, y: 40)) }), sizes[0].1)
        check(find(ReaderView.self) == nil && find(PDFView.self) != nil, "the one with a password")
        shot("reader, a password")
        await put(file("Damaged", nil), sizes[0].1)
        check(find(ReaderView.self) == nil && find(PDFView.self) == nil, "the damaged one")
        shot("reader, damaged")
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }
}
