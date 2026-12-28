import CoreGraphics
import CryptoKit
import UIKit
import UniformTypeIdentifiers

/// The PDFs that pages came from. Each lies beside its notebook and is never changed.
enum Papers {
    private static let open = NSCache<NSString, CGPDFDocument>()
    /// One page is drawn at a time: a document may not be used in two places at once.
    private static let turn = NSLock()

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

    /// Whether a file can become pages: PDFs and pictures can.
    static func fits(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension).map { $0.conforms(to: .pdf) || $0.conforms(to: .image) } ?? false
    }

    /// The file as a PDF, and the name it gets here, which is always the same for the same file.
    /// A picture becomes a page of its own shape.
    static func read(_ url: URL) throws -> (pdf: Data, name: String) {
        let held = url.startAccessingSecurityScopedResource()
        defer { if held { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let name = "paper-" + Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined() + ".pdf"
        guard UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true, let picture = UIImage(data: data), picture.size.width > 0 else { return (data, name) }
        let page = CGRect(x: 0, y: 0, width: Export.sheet.width, height: Export.sheet.width * picture.size.height / picture.size.width)
        return (UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            picture.draw(in: page)
        }, name)
    }

    /// Copies a PDF to a notebook and returns a new page for each of its pages.
    static func take(_ url: URL, into notebook: UUID) throws -> [(page: UUID, print: Print)] {
        let (data, name) = try read(url)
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

    /// Draws a page so that it fills `size`, with the origin at the top left.
    static func draw(_ page: CGPDFPage, filling size: CGSize, in context: CGContext) {
        let box = page.getBoxRect(.cropBox), shown = shown(page), angle = ((Int(page.rotationAngle) % 360) + 360) % 360
        guard shown.width > 0, shown.height > 0 else { return }
        context.saveGState()
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: size.width / shown.width, y: -size.height / shown.height)
        switch angle {
        case 90:
            context.translateBy(x: 0, y: shown.height)
            context.rotate(by: -.pi / 2)
        case 180:
            context.translateBy(x: shown.width, y: shown.height)
            context.rotate(by: .pi)
        case 270:
            context.translateBy(x: shown.width, y: 0)
            context.rotate(by: .pi / 2)
        default: break
        }
        context.translateBy(x: -box.minX, y: -box.minY)
        context.clip(to: box)
        turn.withLock { context.drawPDFPage(page) }
        context.restoreGState()
    }

    /// The upper edge of a page, one point high, to go on with above it: from the lightest of its
    /// first rows, so that a line across the page isn't taken for it.
    static func edge(_ image: UIImage) -> UIImage? {
        guard let whole = image.cgImage, whole.height > 12, let strip = whole.cropping(to: CGRect(x: 0, y: 1, width: whole.width, height: 9)) else { return nil }
        var pixels = [UInt8](repeating: 0, count: strip.width * strip.height)
        pixels.withUnsafeMutableBytes { room in
            CGContext(data: room.baseAddress, width: strip.width, height: strip.height, bitsPerComponent: 8, bytesPerRow: strip.width,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?
                .draw(strip, in: CGRect(x: 0, y: 0, width: strip.width, height: strip.height))
        }
        let light = (0..<strip.height).map { row in pixels[(row * strip.width)..<((row + 1) * strip.width)].reduce(0) { $0 + Int($1) } }
        let row = light.indices.max { light[$0] < light[$1] } ?? 0
        return strip.cropping(to: CGRect(x: 0, y: row, width: strip.width, height: 1)).map { UIImage(cgImage: $0) }
    }
}
