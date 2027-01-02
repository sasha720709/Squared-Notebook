import PDFKit
import PencilKit
import SwiftUI
import UIKit
import WebKit

/// What was on the screen and should be gone by now.
@MainActor final class Ghosts {
    private final class One {
        weak var thing: AnyObject?
        let name: String, round: Int
        init(_ thing: AnyObject, _ name: String, _ round: Int) { (self.thing, self.name, self.round) = (thing, name, round) }
    }
    private var all: [One] = []
    var round = 0

    func watch(_ thing: AnyObject, _ name: String) { if !all.contains(where: { $0.thing === thing }) { all.append(One(thing, name, round)) } }
    func watch(in view: UIView?) {
        guard let view else { return }
        switch view {
        case is StripView: watch(view, "strips")
        case is PageView: watch(view, "pages")
        case is PKCanvasView: watch(view, "canvases")
        case is WKWebView: watch(view, "web views")
        case is PDFView: watch(view, "Apple's viewers")
        case is ReaderView: watch(view, "viewers")
        case is PrintView: watch(view, "printed pages")
        default: break
        }
        for one in view.subviews { watch(in: one) }
    }
    var alive: Int { all.filter { $0.thing != nil }.count }
    /// How many of each are there, of how many that there were, and from which rounds.
    var said: String {
        var names: [String] = []
        for one in all where !names.contains(one.name) { names.append(one.name) }
        return names.map { name in
            let these = all.filter { $0.name == name }, left = these.filter { $0.thing != nil }
            return "\(name) \(left.count) of \(these.count)" + (left.isEmpty ? "" : " (rounds \(Set(left.map(\.round)).sorted().map(String.init).joined(separator: " ")))")
        }.joined(separator: ", ")
    }
}

/// How many threads the app has.
private var threads: Int {
    var list: thread_act_array_t?, count = mach_msg_type_number_t(0)
    guard task_threads(mach_task_self_, &list, &count) == KERN_SUCCESS, let list else { return 0 }
    vm_deallocate(mach_task_self_, vm_address_t(bitPattern: list), vm_size_t(Int(count) * MemoryLayout<thread_t>.stride))
    return Int(count)
}

extension Try {
    private func megabytes() -> Int { Weight.now / 1_000_000 }

    /// A PDF with words, a table, a photo and a drawing on each page, turned and cut in different ways.
    private func paper(_ count: Int, turned: Bool = false) -> Data {
        let sheet = CGRect(x: 0, y: 0, width: 595, height: 842)
        let bytes = NSMutableData(length: 900 * 600 * 4)!
        arc4random_buf(bytes.mutableBytes, bytes.length)
        let photo = UIImage(cgImage: CGImage(width: 900, height: 600, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 3600, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                             provider: CGDataProvider(data: bytes)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!)
        let data = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for page in 0..<count {
                context.beginPage()
                let words = (0..<14).map { "Page \(page + 1), line \($0 + 1): the sum of all eigenvalues is the trace of the matrix." }.joined(separator: "\n")
                (words as NSString).draw(in: CGRect(x: 50, y: 50, width: 495, height: 260), withAttributes: [.font: UIFont.systemFont(ofSize: 12)])
                for row in 0..<8 {
                    for column in 0..<5 {
                        let cell = CGRect(x: 50 + column * 99, y: 320 + row * 24, width: 99, height: 24)
                        UIColor.darkGray.setStroke()
                        UIBezierPath(rect: cell).stroke()
                        ("\(row * column + page)" as NSString).draw(at: CGPoint(x: cell.minX + 6, y: cell.minY + 5), withAttributes: [.font: UIFont.systemFont(ofSize: 11)])
                    }
                }
                photo.draw(in: CGRect(x: 50, y: 540, width: 240, height: 160))
                UIColor.systemRed.setFill()
                UIBezierPath(ovalIn: CGRect(x: 360, y: 560, width: 120, height: 90)).fill()
            }
        }
        guard turned, let whole = PDFDocument(data: data) else { return data }
        for index in 0..<whole.pageCount {
            guard let page = whole.page(index) else { continue }
            page.rotation = index % 4 * 90
            if index >= 4 { page.setBounds(CGRect(x: 40, y: 120, width: 400, height: 600), for: .cropBox) }
        }
        return whole.dataRepresentation() ?? data
    }

    /// "leaks": what stays in memory after a notebook, a document or the answers were closed. An app that runs out of memory
    /// is closed without a crash report. "leaks apple" also shows what Apple's own drawing of PDFs keeps.
    func leaks() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), tabs = Tabs(), ghosts = Ghosts(), way = Walk()
        UserDefaults.standard.set(true, forKey: "welcomed")
        for key in [Tabs.key, "tabs.open"] { UserDefaults.standard.removeObject(forKey: key) }
        desk.close()
        desk.strip.removeFromSuperview()

        let file = URL.temporaryDirectory.appending(path: "Lecture.pdf")
        try! paper(24).write(to: file)
        guard let lecture = try? await store.importPages(file, in: nil).id else { return check(false, "the PDF didn't come in") }
        let written = make(8, down: true), empty = make(1, down: false)
        for (index, page) in (store[lecture]?.pages ?? []).enumerated() where index % 2 == 0 { try! Disk.write(grid.dataRepresentation(), to: Disk.ink(lecture, page)) }
        let board = store.add("Board", in: nil, board: true).id

        let host = UIHostingController(rootView: AnyView(Books(way: way).environment(tabs).environment(store).environment(cloud).environment(icloud).environment(reading)))
        host.traitOverrides.horizontalSizeClass = .regular
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        func go(_ book: UUID?) { withTransaction(Transaction(animation: nil)) { way.path = book.map { [.notebook($0)] } ?? [] } }
        func visit(_ book: UUID, _ work: (Desk) async -> Void) async {
            go(book)
            await wait(0.8)
            if let desk = Desk.opened.last(where: { $0.notebook == book }) {
                ghosts.watch(desk, "desks")
                ghosts.watch(in: view.window)
                await work(desk)
                ghosts.watch(in: view.window)
            } else { check(false, "it didn't open") }
            go(nil)
            await wait(1.2)
        }
        /// The same thing again and again. It may take memory the first times, and then no more.
        func again(_ name: String, _ times: Int, most: Double = 4, _ work: () async -> Void) async {
            var all: [Int] = []
            let before = (threads, megabytes())
            for round in 1...times {
                ghosts.round = round
                await work()
                all.append(megabytes())
            }
            await wait(2)
            // Something else is open for a moment: now nothing has a reason to stay.
            await visit(empty) { _ in }
            await wait(1.5)
            all.append(megabytes())
            let half = times / 2, grows = Double(all[times - 1] - all[half - 1]) / Double(times - half)
            say("\(name): MB before \(before.1), then \(all.map(String.init).joined(separator: " ")); \(before.0) threads, then \(threads)")
            say("\(name): still there: \(ghosts.said)")
            check(ghosts.alive <= 12, "\(name): \(ghosts.alive) things are still alive")
            check(grows < most, "\(name): \(String(format: "%.1f", grows)) MB more every time")
        }

        await again("a PDF with ink", 12) {
            await visit(lecture) { desk in
                for at in [3, 9, 15, 23, 2] {
                    desk.go(to: at)
                    await wait(0.3)
                }
            }
        }
        await again("handwriting, seen from near", 10) {
            await visit(written) { desk in
                for _ in 0..<5 { desk.zoom(closer: true); await wait(0.1) }
                for at in [3, 6, 1] {
                    desk.go(to: at)
                    await wait(0.3)
                }
                desk.fitWidth()
                await wait(0.2)
            }
        }
        await again("the answers", 8) {
            await visit(written) { desk in
                desk.togglePanel()
                await wait(1)
                ghosts.watch(in: self.view.window)
                desk.togglePanel()
                await wait(0.5)
            }
        }
        await again("a whiteboard", 8) {
            await visit(board) { desk in
                for _ in 0..<4 { desk.zoom(closer: true); await wait(0.1) }
                for _ in 0..<8 { desk.zoom(closer: false); await wait(0.1) }
            }
        }
        // From one notebook to the other, without the home screen in between.
        await again("one after the other", 12) {
            for book in [lecture, written, board] {
                go(book)
                await wait(0.5)
                if let desk = Desk.opened.last(where: { $0.notebook == book }) { ghosts.watch(desk, "desks") }
                ghosts.watch(in: self.view.window)
            }
            go(nil)
            await wait(0.8)
        }

        func read(_ count: Int, _ page: some View) async {
            let one = UIHostingController(rootView: AnyView(page.environment(store).environment(cloud)))
            addChild(one)
            one.view.frame = view.bounds
            view.addSubview(one.view)
            one.didMove(toParent: self)
            await wait(1)
            ghosts.watch(in: one.view)
            one.willMove(toParent: nil)
            one.view.removeFromSuperview()
            one.removeFromParent()
            await wait(0.5)
        }
        await again("a document, read", 12) { await read(0, DocumentView(url: file)) }
        await again("a typed document", 6, most: 8) {
            let made = try? await Typeset.whole("Try", front: true, "Waves", "A line", "\\section{Waves}\nSome text with $x^2$.\n\\begin{tabular}{ll} a & b \\\\ c & d \\end{tabular}", ink: nil)
            check((made?.document.pageCount ?? 0) > 0, "nothing was typed")
        }

        // Pictures of pages: the way it is now, and the way it was, each time of a document that was opened anew.
        let data = paper(3)
        await again("pictures of a PDF", 12) {
            for index in 0..<3 {
                _ = await Studio.make { () -> Int in
                    guard let document = PDFDocument(data: data), let page = document.page(index) else { return 0 }
                    return withExtendedLifetime(document) { Int(Papers.picture(page, within: CGSize(width: 1500, height: 1500))?.size.width ?? 0) }
                }
            }
            await wait(0.3)
        }
        if CommandLine.arguments.contains("apple") {
            var all: [Int] = []
            let before = threads
            for _ in 0..<12 {
                for index in 0..<3 {
                    _ = await Studio.make { () -> Int in
                        guard let document = PDFDocument(data: data), let page = document.page(index) else { return 0 }
                        return withExtendedLifetime(document) { Int(page.thumbnail(of: CGSize(width: 1060, height: 1500), for: .cropBox).size.width) }
                    }
                }
                await wait(0.3)
                all.append(megabytes())
            }
            say("pictures by Apple's PDFKit: MB \(all.map(String.init).joined(separator: " ")); \(before) threads, then \(threads)")
        }

        // They look the same: also of pages that are turned, and of those that are cut.
        guard let turned = PDFDocument(data: paper(8, turned: true)) else { return check(false, "no turned pages") }
        for index in 0..<turned.pageCount {
            guard let page = turned.page(index), let new = Papers.picture(page, within: CGSize(width: 900, height: 900)) else { check(false, "no picture of page \(index + 1)"); continue }
            let old = page.thumbnail(of: CGSize(width: 900, height: 900), for: .cropBox)
            let far = differs(new, old)
            say("page \(index + 1), turned by \(page.rotation): \(Int(new.size.width)) × \(Int(new.size.height)), by Apple \(Int(old.size.width * old.scale)) × \(Int(old.size.height * old.scale)) at \(old.scale), differs by \(String(format: "%.1f", far))")
            check(abs(new.size.width / new.size.height - old.size.width / old.size.height) < 0.02, "page \(index + 1) has another shape")
            check(far < 12, "page \(index + 1) looks different")
            if index < 6 { shots.append(("page \(index + 1), ours", new)) }
        }
    }

    /// How far two pictures are from each other, of 255.
    private func differs(_ one: UIImage, _ other: UIImage) -> Double {
        let size = CGSize(width: 180, height: 180)
        func dots(_ image: UIImage) -> [UInt8] {
            var all = [UInt8](repeating: 255, count: 180 * 180 * 4)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            guard let small = small.cgImage else { return all }
            CGContext(data: &all, width: 180, height: 180, bitsPerComponent: 8, bytesPerRow: 720, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.draw(small, in: CGRect(origin: .zero, size: size))
            return all
        }
        let a = dots(one), b = dots(other)
        return zip(a, b).reduce(0.0) { $0 + Double(abs(Int($1.0) - Int($1.1))) } / Double(a.count)
    }
}
