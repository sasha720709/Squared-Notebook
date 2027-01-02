import CoreGraphics
import CryptoKit
import PDFKit
import UIKit
import UniformTypeIdentifiers
import os

/// The PDFs that pages came from. Each lies beside its notebook and is never changed.
enum Papers {
    private static let open = NSCache<NSString, Book>()
    private static let opening = NSLock()

    static func file(_ notebook: UUID, _ name: String) -> URL { Disk.folder(notebook).appending(path: name) }

    static func page(_ notebook: UUID, _ print: Print?) -> Leaf? {
        guard let print else { return nil }
        let file = file(notebook, print.file), key = file.path as NSString
        let book = opening.withLock { () -> Book? in
            if let book = open.object(forKey: key) { return book }
            guard let book = Book(file) else { return nil }
            open.setObject(book, forKey: key)
            return book
        }
        return book?.leaf(print.page)
    }

    /// All pages of any file, to read them. What somebody wrote above its pages is drawn with them.
    static func leaves(_ file: URL) -> [Leaf]? {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        // A very large one would have to be in memory as a whole for that.
        guard let book = Book(data.count < 150_000_000 ? Burn.flat(data) ?? data : data) else { return nil }
        return (0..<book.count).compactMap(book.leaf)
    }

    /// Gives back what isn't looked at right now.
    static func slim() {
        open.removeAllObjects()
        Book.slim()
    }

    /// One page of a PDF. It can be asked and drawn from any thread.
    final class Leaf {
        let box: CGRect, angle: Int
        private let paint: (CGContext, () -> Bool) -> Void

        fileprivate init(_ page: CGPDFPage, _ paint: @escaping (CGContext, () -> Bool) -> Void) { (box, angle, self.paint) = (page.getBoxRect(.cropBox), Int(page.rotationAngle), paint) }
        /// Of a document that nobody else has, so it is kept here as long as its page is.
        convenience init(_ page: CGPDFPage) { self.init(page) { [document = page.document] context, _ in withExtendedLifetime(document) { context.drawPDFPage(page) } } }

        /// The size of the page the way it is turned.
        var shown: CGSize { angle % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width) }
        fileprivate func draw(in context: CGContext, _ wanted: () -> Bool) { paint(context, wanted) }
    }

    /// A document may not be used in two places at once. So it is open twice: once to look its pages up, which takes no
    /// time, and once to draw them, one after the other. Nobody who only looks waits for a heavy page to be drawn.
    private final class Book {
        /// It stays readable, also once its file was moved.
        private let data: CFData, looked: CGPDFDocument
        private let looking = NSLock(), drawing = NSLock()
        private var drawn: CGPDFDocument?
        /// How much was drawn with it, and when memory was short last. What it has read for its pages it never gives back.
        private var many = 0, age = 0
        private static let most = 200
        private static let ages = OSAllocatedUnfairLock(initialState: 0)

        convenience init?(_ file: URL) {
            guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
            self.init(data)
        }

        init?(_ data: Data) {
            guard let document = Self.open(data as CFData) else { return nil }
            (self.data, looked) = (data as CFData, document)
        }

        private static func open(_ data: CFData) -> CGPDFDocument? {
            guard let source = CGDataProvider(data: data), let document = CGPDFDocument(source) else { return nil }
            if !document.isUnlocked { _ = document.unlockWithPassword("") }
            return document
        }

        static func slim() { ages.withLock { $0 += 1 } }

        /// How many pages it has. None as long as it wants a password.
        var count: Int { looking.withLock { looked.isUnlocked ? looked.numberOfPages : 0 } }

        func leaf(_ index: Int) -> Leaf? {
            looking.withLock {
                looked.page(at: index + 1).map { Leaf($0) { [self] context, wanted in draw(index, in: context, wanted) } }
            }
        }

        private func draw(_ index: Int, in context: CGContext, _ wanted: () -> Bool) {
            drawing.withLock {
                // It may have waited for long.
                guard wanted() else { return }
                let now = Self.ages.withLock { $0 }
                if many >= Self.most || age != now { drawn = nil }
                if drawn == nil { (drawn, many, age) = (Self.open(data), 0, now) }
                many += 1
                if let page = drawn?.page(at: index + 1) { context.drawPDFPage(page) }
            }
        }
    }

    /// What can become pages, for Apple's list of files.
    static let types: [UTType] = [.pdf, .image] + ["presentation", "slideshow", "template", "presentation.macroenabled", "slideshow.macroenabled"].compactMap { UTType("org.openxmlformats.presentationml." + $0) }

    /// Slides from PowerPoint. The old .ppt is something else entirely.
    static func slides(_ url: URL) -> Bool { ["pptx", "ppsx", "potx", "pptm", "ppsm"].contains(url.pathExtension.lowercased()) }

    /// Whether a file can become pages: PDFs, slides and pictures can.
    static func fits(_ url: URL) -> Bool {
        slides(url) || UTType(filenameExtension: url.pathExtension).map { $0.conforms(to: .pdf) || $0.conforms(to: .image) } ?? false
    }

    /// A file as it is, and the name it gets here, which is always the same for the same file.
    static func look(_ url: URL) throws -> (data: Data, name: String) {
        let held = url.startAccessingSecurityScopedResource()
        defer { if held { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        return (data, name(data))
    }

    static func name(_ data: Data) -> String { "paper-" + Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined() + ".pdf" }

    /// The file as a PDF. A picture becomes a page of its own shape, and each slide a page.
    /// Many slides take a moment, so this happens on a thread of its own.
    static func read(_ url: URL) async throws -> (pdf: Data, name: String) { try await Studio.make { Result { try turned(url) } }.get() }

    private static func turned(_ url: URL) throws -> (pdf: Data, name: String) {
        let (data, name) = try look(url)
        if slides(url) {
            do { return (try Slides.pdf(data), name) } catch { throw Trouble(text: "“\(url.lastPathComponent)” can't be opened. \(error.localizedDescription)") }
        }
        guard UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true, let picture = UIImage(data: data), picture.size.width > 0 else { return (Burn.flat(data) ?? data, name) }
        let page = CGRect(x: 0, y: 0, width: Export.sheet.width, height: Export.sheet.width * picture.size.height / picture.size.width)
        return (UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            picture.draw(in: page)
        }, name)
    }

    /// Copies a PDF to a notebook and returns a new page for each of its pages.
    static func take(_ url: URL, into notebook: UUID) async throws -> [(page: UUID, print: Print)] {
        let (data, name) = try await read(url)
        guard let source = CGDataProvider(data: data as CFData), let document = CGPDFDocument(source), document.isUnlocked || document.unlockWithPassword(""), document.numberOfPages > 0 else {
            throw Trouble(text: "“\(url.lastPathComponent)” can't be opened. It may have a password.")
        }
        // A large one takes a moment to write. Nobody who reads a page waits for that.
        let made = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try data.write(to: made)
        defer { try? FileManager.default.removeItem(at: made) }
        try Disk.queue.sync {
            let spot = file(notebook, name)
            try FileManager.default.createDirectory(at: spot.deletingLastPathComponent(), withIntermediateDirectories: true)
            if rename(made.path, spot.path) != 0 { try Disk.write(data, to: spot) }
        }
        return (0..<document.numberOfPages).map { index in
            let size = document.page(at: index + 1).map { Leaf($0).shown } ?? Paper.size
            return (UUID(), Print(file: name, page: index, tall: size.width > 0 && size.height > 0 ? min(max(size.height / size.width, 0.1), 6) : 1.414))
        }
    }

    /// A small picture of a page, to be there at once.
    static func image(_ page: Leaf, _ size: CGSize, wanted: () -> Bool = { true }) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            draw(page, filling: size, in: context.cgContext, wanted: wanted)
        }
    }

    /// A piece of a page: these pixels of it, with so many of them for a point.
    static func piece(_ page: Leaf, _ size: CGSize, _ pixels: CGRect, _ scale: Double, wanted: () -> Bool) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque, format.preferredRange) = (1, true, .standard)
        return UIGraphicsImageRenderer(size: pixels.size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: pixels.size))
            context.cgContext.translateBy(x: -pixels.minX, y: -pixels.minY)
            context.cgContext.scaleBy(x: scale, y: scale)
            draw(page, filling: size, in: context.cgContext, wanted: wanted)
        }.cgImage
    }

    /// What a page of a document looks like, as large as fits into `room`. Not with `thumbnail`: on iPadOS 26 the system looks
    /// through every page that it draws with an AI of its own, and gives the memory for that never back. The page doesn't keep
    /// its document: whoever asks has to.
    static func picture(_ page: PDFPage, within room: CGSize) -> UIImage? {
        guard let leaf = page.pageRef.map(Leaf.init), case let shown = leaf.shown, shown.width > 0, shown.height > 0,
              case let scale = min(room.width / shown.width, room.height / shown.height), scale > 0, scale.isFinite else { return nil }
        return image(leaf, CGSize(width: max((shown.width * scale).rounded(), 1), height: max((shown.height * scale).rounded(), 1)))
    }

    /// How light it is under the ink of a page.
    static func tone(_ notebook: UUID, _ print: Print?, _ pictures: [Picture], _ size: CGSize) -> Tone? {
        func small(_ print: Print) -> UIImage? {
            guard let page = page(notebook, print) else { return nil }
            let shown = page.shown
            return shown.width > 0 ? image(page, CGSize(width: 192, height: 192 * shown.height / shown.width)) : nil
        }
        let all = [(print, CGRect(origin: .zero, size: size))] + pictures.map { ($0.print, $0.box) }
        return Tone(size, all.compactMap { one, box in one.flatMap(small).map { ($0, box) } })
    }

    /// Draws a page so that it fills `size`, with the origin at the top left.
    /// - Parameter wanted: asked when its turn comes, which may be late behind heavy pages.
    static func draw(_ page: Leaf, filling size: CGSize, in context: CGContext, wanted: () -> Bool = { true }) {
        let shown = page.shown
        guard shown.width > 0, shown.height > 0 else { return }
        context.saveGState()
        context.concatenate(turn(page, filling: size))
        context.clip(to: page.box)
        page.draw(in: context, wanted)
        context.restoreGState()
    }

    /// From the paper in the file to a page of this size, with the origin at the top left.
    static func turn(_ page: Leaf, filling size: CGSize) -> CGAffineTransform {
        let box = page.box, shown = page.shown, angle = ((page.angle % 360) + 360) % 360
        let whole = CGAffineTransform(translationX: 0, y: size.height).scaledBy(x: size.width / shown.width, y: -size.height / shown.height)
        let turned = switch angle {
        case 90: whole.translatedBy(x: 0, y: shown.height).rotated(by: -.pi / 2)
        case 180: whole.translatedBy(x: shown.width, y: shown.height).rotated(by: .pi)
        case 270: whole.translatedBy(x: shown.width, y: 0).rotated(by: .pi / 2)
        default: whole
        }
        return turned.translatedBy(x: -box.minX, y: -box.minY)
    }
}

extension PDFDocument {
    /// A page, if there is one with this index. `page(at:)` closes the app when it is asked for another.
    func page(_ index: Int) -> PDFPage? { index >= 0 && index < pageCount ? page(at: index) : nil }
}
