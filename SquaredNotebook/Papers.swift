import CoreGraphics
import CryptoKit
import UIKit
import UniformTypeIdentifiers

/// The PDFs that pages came from. Each lies beside its notebook and is never changed.
enum Papers {
    private static let open = NSCache<NSString, CGPDFDocument>()
    /// One page is drawn at a time: a document may not be used in two places at once.
    private static let turns = NSLock()

    static func file(_ notebook: UUID, _ name: String) -> URL { Disk.folder(notebook).appending(path: name) }

    static func page(_ notebook: UUID, _ print: Print?) -> CGPDFPage? {
        guard let print else { return nil }
        let file = file(notebook, print.file), key = file.path as NSString
        if let document = open.object(forKey: key) { return document.page(at: print.page + 1) }
        guard let document = CGPDFDocument(file as CFURL) else { return nil }
        if !document.isUnlocked { _ = document.unlockWithPassword("") }
        open.setObject(document, forKey: key)
        return document.page(at: print.page + 1)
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
        try Disk.queue.sync { try Disk.write(data, to: file(notebook, name)) }
        return (0..<document.numberOfPages).map { index in
            let size = document.page(at: index + 1).map(shown) ?? Paper.size
            return (UUID(), Print(file: name, page: index, tall: size.width > 0 ? min(size.height / size.width, 6) : 1.414))
        }
    }

    /// The size of a page the way it is turned.
    private static func shown(_ page: CGPDFPage) -> CGSize {
        let box = page.getBoxRect(.cropBox).size
        return page.rotationAngle % 180 == 0 ? box : CGSize(width: box.height, height: box.width)
    }

    /// A small picture of a page, to be there at once.
    static func image(_ page: CGPDFPage, _ size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            draw(page, filling: size, in: context.cgContext)
        }
    }

    private static let tones = NSCache<NSString, NSNumber>()
    private static func key(_ print: Print) -> NSString { "\(print.file) \(print.page)" as NSString }

    /// Whether what is printed is light, like paper, if that was found out before. On a dark slide the highlighter has to
    /// lie over it to be seen.
    static func light(_ print: Print) -> Bool? { tones.object(forKey: key(print))?.boolValue }

    /// The same, found out from a picture of it.
    @discardableResult static func light(_ print: Print, _ picture: @autoclosure () -> UIImage?) -> Bool {
        if let known = light(print) { return known }
        guard let picture = picture() else { return true }
        let light = bright(picture)
        tones.setObject(NSNumber(value: light), forKey: key(print))
        return light
    }

    /// The same for all that lies under the ink of a page.
    static func light(_ notebook: UUID, _ print: Print?, _ pictures: [Picture]) -> Bool {
        let all = [print].compactMap { $0 } + pictures.map(\.print)
        return !all.isEmpty && all.allSatisfy { light($0, small(notebook, $0)) }
    }

    private static func small(_ notebook: UUID, _ print: Print) -> UIImage? {
        guard let page = page(notebook, print) else { return nil }
        let shown = shown(page)
        return shown.width > 0 ? image(page, CGSize(width: 128, height: 128 * shown.height / shown.width)) : nil
    }

    private static func bright(_ picture: UIImage) -> Bool {
        let side = 32
        guard let picture = picture.cgImage, let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
        context.interpolationQuality = .medium
        // Where a picture is clear, the paper shows.
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        return (0..<side * side).reduce(0) { $0 + Int(bytes[$1]) } > side * side * 150
    }

    /// Draws a page so that it fills `size`, with the origin at the top left.
    static func draw(_ page: CGPDFPage, filling size: CGSize, in context: CGContext) {
        let shown = shown(page)
        guard shown.width > 0, shown.height > 0 else { return }
        context.saveGState()
        context.concatenate(turn(page, filling: size))
        context.clip(to: page.getBoxRect(.cropBox))
        turns.withLock { context.drawPDFPage(page) }
        context.restoreGState()
    }

    /// From the paper in the file to a page of this size, with the origin at the top left.
    static func turn(_ page: CGPDFPage, filling size: CGSize) -> CGAffineTransform {
        let box = page.getBoxRect(.cropBox), shown = shown(page), angle = ((Int(page.rotationAngle) % 360) + 360) % 360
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
