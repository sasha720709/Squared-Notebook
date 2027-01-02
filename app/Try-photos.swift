import PencilKit
import PDFKit
import UIKit
import UniformTypeIdentifiers

/// How much memory the app holds, looked at the whole time.
final class Weight: @unchecked Sendable {
    private let lock = NSLock()
    private var most = 0, runs = true
    static var now: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let done = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return done == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }
    init() {
        Thread.detachNewThread { [self] in
            while lock.withLock({ runs }) {
                let now = Self.now
                lock.withLock { most = max(most, now) }
                usleep(3000)
            }
        }
    }
    /// The most since it was asked last.
    func take() -> Int { lock.withLock { defer { most = 0 }; return most } }
    func stop() { lock.withLock { runs = false } }
}

extension Try {
    /// "pauses photos": photos on a page and a page out of a large PDF. How long does the app stand still, and how much
    /// memory does it take meanwhile?
    func pausesWithPhotos() async {
        let pulse = Pulse(), weight = Weight()
        defer { pulse.stop(); weight.stop() }
        func took(_ name: String, rest: Double = 0.8, _ work: () async -> Void) async {
            await wait(0.4)
            _ = pulse.take()
            _ = weight.take()
            let before = Weight.now
            await work()
            await wait(rest)
            say("\(name): " + pulse.take() + ", up to \((weight.take() - before) / 1_000_000) MB more")
        }
        /// As heavy as a photo: nothing in it can be made smaller.
        func photo(_ width: Int, _ height: Int) -> Data {
            let bytes = NSMutableData(length: width * height * 4)!
            arc4random_buf(bytes.mutableBytes, bytes.length)
            let space = CGColorSpaceCreateDeviceRGB(), info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
            let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space, bitmapInfo: info, provider: CGDataProvider(data: bytes)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
            return UIImage(cgImage: image).jpegData(compressionQuality: 0.6)!
        }
        func inside(_ view: UIView) -> [UIImageView] { view.subviews.flatMap { [$0 as? UIImageView].compactMap { $0 } + inside($0) } }
        /// Photos on the open page that can be seen.
        func seen() -> Int {
            guard let page = strip.page else { return 0 }
            let boxes = page.pictures.map(\.box)
            return inside(page).filter { one in one.image != nil && boxes.contains { abs($0.width - one.bounds.width) < 1 && abs($0.height - one.bounds.height) < 1 } }.count
        }

        let book = make(4, down: false), photos = (0..<5).map { _ in photo(4000, 3000) }
        say("photos of \(photos.map { $0.count / 1000 }) KB")
        open(book)
        await wait(1)
        for (index, data) in photos.enumerated() {
            await took("photo \(index + 1) is laid in", rest: 1.5) { if let image = UIImage(data: data) { desk.insert(image, at: CGPoint(x: 220 + Double(index % 2) * 380, y: 200 + Double(index) * 170)) } }
        }
        check(strip.page?.pictures.count == 5 && seen() == 5, "\(strip.page?.pictures.count ?? 0) photos on the page, \(seen()) can be seen")
        check(store[book]?.pictures(store[book]!.pages[0]).count == 5, "\(store[book]?.pictures(store[book]!.pages[0]).count ?? 0) photos were kept")
        await took("turn to the next page") { desk.go(to: 1) }
        await took("to the last one") { desk.go(to: 3) }
        await took("back to the photos", rest: 1.2) { desk.go(to: 0) }
        check(seen() == 5, "\(seen()) of 5 photos after coming back")
        // One more, and the page is turned at once: it has to lie where it was meant for.
        await took("a photo, and the page is turned at once", rest: 2) {
            if let image = UIImage(data: photos[0]) { desk.insert(image) }
            await wait(0.02)
            desk.go(to: 1)
        }
        let all = store[book]!
        check(all.pictures(all.pages[0]).count == 6 && all.pictures(all.pages[1]).isEmpty, "\(all.pages.map { all.pictures($0).count }) photos on the pages")
        let other = make(2, down: false)
        await took("close it and open it again", rest: 1.5) {
            open(other)
            await wait(0.3)
            open(book)
        }
        desk.go(to: 0)
        await wait(1.5)
        check(seen() == 6, "\(seen()) of 6 photos after opening it again")

        // A PDF of scans. One page of it is copied into another notebook.
        let sheet = CGRect(x: 0, y: 0, width: 595, height: 842)
        let pdf = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for _ in 0..<40 {
                autoreleasepool {
                    context.beginPage()
                    UIImage(data: photo(1700, 1300))!.draw(in: sheet)
                }
            }
        }
        let file = URL.temporaryDirectory.appending(path: "Scans.pdf")
        try! pdf.write(to: file)
        say("a PDF of \(pdf.count / 1_000_000) MB")
        var scans: UUID?
        await took("bring it in", rest: 0.5) { scans = try? await store.importPages(file, in: nil).id }
        guard let scans else { return check(false, "the PDF didn't come in") }
        await took("open it", rest: 1.5) { open(scans) }
        await took("copy a page of it", rest: 1.5) { desk.copyPage() }
        let board = UIPasteboard.general
        check(board.contains(pasteboardTypes: [Copied.type]) && board.contains(pasteboardTypes: [UTType.pdf.identifier]), "other apps get nothing")
        let alone = board.data(forPasteboardType: UTType.pdf.identifier).flatMap { PDFDocument(data: $0) }
        check(alone?.pageCount == 1, "other apps get \(alone?.pageCount ?? 0) pages")
        await took("lay it into the same notebook", rest: 1) { desk.paste() }
        check(store[scans]?.pages.count == 41, "\(store[scans]?.pages.count ?? 0) pages in it now")
        open(other)
        await wait(1)
        await took("lay it into another notebook", rest: 1) { desk.paste() }
        let now = store[other]!, page = now.pages[1]
        check(now.pages.count == 3 && now.print(page).map { Papers.page(other, $0) != nil } == true, "the page isn't there: \(now.pages.count) pages, \(String(describing: now.print(page)))")
        await wait(0.5)
        check(strip.page?.printed != nil, "the page shows nothing")
        // The notebook it came from is gone by now. What was copied is still there as a PDF.
        desk.copyPage()
        await wait(1)
        store.delete(.notebook(other))
        Disk.queue.sync {}
        try! FileManager.default.removeItem(at: Disk.bin.appending(path: other.uuidString))
        open(book)
        await wait(1)
        desk.paste()
        await wait(2)
        check(store[book]?.pages.count == 5, "\(store[book]?.pages.count ?? 0) pages after laying in one of a notebook that is gone, \(desk.trouble ?? "no trouble")")

        // What another app has copied, and strokes: the clipboard is asked beside the main thread.
        desk.go(to: 2)
        await wait(1)
        let none = strip.page?.pictures.count ?? 0
        Desk.clip = []
        board.image = UIImage(data: photo(800, 600))
        await took("a photo that another app has copied", rest: 1.5) { desk.paste() }
        check(strip.page?.pictures.count == none + 1, "\(strip.page?.pictures.count ?? 0) photos after \(none), and one from another app")
        var points: [PKStrokePoint] = []
        for step in 0..<20 {
            let place = CGPoint(x: 200 + Double(step) * 10, y: 300)
            points.append(PKStrokePoint(location: place, timeOffset: Double(step) / 60, size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2))
        }
        let lines = strip.page?.drawing.strokes.count ?? 0
        Desk.clip = [PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))]
        Desk.clipped = board.changeCount
        await took("strokes that were copied") { desk.paste() }
        check(strip.page?.drawing.strokes.count == lines + 1, "\(strip.page?.drawing.strokes.count ?? 0) lines after \(lines), and one that was copied")
        Desk.clip = []

        // A page that was copied only a moment ago lies on a whiteboard as a picture, never as a second page.
        let flat = store.add("Board", in: nil, board: true).id
        open(scans)
        await wait(1)
        desk.copyPage()
        open(flat)
        await wait(0.2)
        desk.paste()
        await wait(3)
        check(store[flat]?.pages.count == 1 && strip.page?.pictures.count == 1, "\(store[flat]?.pages.count ?? 0) pages and \(strip.page?.pictures.count ?? 0) pictures on the whiteboard, \(desk.trouble ?? "no trouble")")
        say("pauses photos: \(wrong) things wrong")
    }
}
