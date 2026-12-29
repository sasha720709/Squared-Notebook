import PencilKit
import UIKit

/// A notebook as a file: the PDF for people, and the original that it can be brought back from.
enum Export {
    /// A4 in points of a PDF.
    static let sheet = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)

    /// A sheet for a page: A4, or as high as what is printed on it.
    static func sheet(_ print: Print?) -> CGRect {
        guard print != nil else { return sheet }
        let size = Paper.size(print)
        return CGRect(x: 0, y: 0, width: sheet.width, height: sheet.width * size.height / size.width)
    }

    /// The pages the way they look on the screen.
    static func pdf(_ notebook: Notebook) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: notebook.name]
        return UIGraphicsPDFRenderer(bounds: sheet, format: format).pdfData { context in
            for page in notebook.pages {
                autoreleasepool {
                    context.beginPage(withBounds: sheet(notebook.print(page)), pageInfo: [:])
                    draw(notebook, page, in: context.cgContext)
                }
            }
        }
    }

    /// One page on its sheet: the squares or the print, and the ink.
    static func draw(_ notebook: Notebook, _ page: UUID, in context: CGContext) {
        let print = notebook.print(page), size = Paper.size(print), sheet = sheet(print)
        context.saveGState()
        context.scaleBy(x: sheet.width / size.width, y: sheet.height / size.height)
        if let printed = Papers.page(notebook.id, print) {
            Papers.draw(printed, filling: size, in: context)
        } else {
            squares(size, in: context)
        }
        let drawing = Disk.queue.sync { Disk.drawing(notebook.id, page) }
        let box = drawing.bounds.intersection(CGRect(origin: .zero, size: size))
        if !box.isNull, !box.isEmpty { ink(drawing, box, 2.5).draw(in: box) }
        context.restoreGState()
    }

    static func squares(_ size: CGSize, in context: CGContext) {
        for x in stride(from: 20.0, to: size.width, by: 20) {
            context.move(to: CGPoint(x: x, y: 0))
            context.addLine(to: CGPoint(x: x, y: size.height))
        }
        for y in stride(from: 20.0, to: size.height, by: 20) {
            context.move(to: CGPoint(x: 0, y: y))
            context.addLine(to: CGPoint(x: size.width, y: y))
        }
        context.setStrokeColor(UIColor(red: 0.79, green: 0.85, blue: 0.93, alpha: 1).cgColor)
        context.setLineWidth(0.6)
        context.strokePath()
    }

    /// A page as a picture: the print and the ink, without the squares.
    static func picture(_ notebook: Notebook, _ page: UUID, scale: CGFloat) -> UIImage {
        let print = notebook.print(page), whole = CGRect(origin: .zero, size: Paper.size(print))
        let drawing = Disk.queue.sync { Disk.drawing(notebook.id, page) }, printed = Papers.page(notebook.id, print)
        guard printed != nil else { return ink(drawing, whole, scale) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: whole.size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(whole)
            if let printed { Papers.draw(printed, filling: whole.size, in: context.cgContext) }
            if !drawing.strokes.isEmpty { ink(drawing, whole, scale).draw(in: whole) }
        }
    }

    /// The ink in its own colours, whatever the screen is set to.
    static func ink(_ drawing: PKDrawing, _ box: CGRect, _ scale: CGFloat) -> UIImage {
        var image = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent { image = drawing.image(from: box, scale: scale) }
        return image
    }

    // MARK: The original

    private struct Pack: Codable {
        var version = 1
        var notebook: Notebook
        var inks: [String: Data]
        var chat: Data?
        var texts: Data?
        var copy: Data?
    }

    static func pack(_ notebook: Notebook) throws -> Data {
        let folder = Disk.folder(notebook.id)
        let pack = try Disk.queue.sync {
            var inks: [String: Data] = [:]
            // A page without ink has no file. One whose file can't be read must not go up as an empty page.
            for page in notebook.pages {
                let file = Disk.ink(notebook.id, page)
                if FileManager.default.fileExists(atPath: file.path) { inks[page.uuidString] = try Data(contentsOf: file) }
            }
            return Pack(notebook: notebook, inks: inks,
                        chat: try? Data(contentsOf: folder.appending(path: "chat.json")),
                        texts: try? Data(contentsOf: folder.appending(path: "pages.json")),
                        copy: try? Data(contentsOf: Copy.file(notebook.id)))
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(pack)
    }

    /// Puts the files of a notebook in place, all or nothing, and returns it.
    static func unpack(_ data: Data) throws -> Notebook {
        let pack = try PropertyListDecoder().decode(Pack.self, from: data)
        guard pack.version == 1 else { throw Trouble(text: "“\(pack.notebook.name)” was saved by a newer version of the app. Update it in TestFlight.") }
        let place = Disk.folder(pack.notebook.id)
        // The PDFs behind its pages come by themselves.
        for paper in pack.notebook.papers where !FileManager.default.fileExists(atPath: Papers.file(pack.notebook.id, paper).path) {
            throw Trouble(text: "“\(pack.notebook.name)” isn't complete on Drive yet. It will come with the next sync.")
        }
        let new = URL.temporaryDirectory.appending(path: UUID().uuidString)
        for (page, ink) in pack.inks { try Disk.write(ink, to: new.appending(path: page + ".ink")) }
        let mine = try? Data(contentsOf: place.appending(path: "chat.json"))
        if let chat = Turn.joined(pack.chat, mine) { try Disk.write(chat, to: new.appending(path: "chat.json")) }
        if let texts = pack.texts { try Disk.write(texts, to: new.appending(path: "pages.json")) }
        // What was typed on this device cost something: it isn't thrown away for nothing.
        if let copy = pack.copy ?? (try? Data(contentsOf: Copy.file(pack.notebook.id))) { try Disk.write(copy, to: new.appending(path: "copy.json")) }
        try Disk.write(JSONEncoder().encode(pack.notebook), to: new.appending(path: "notebook.json"))
        for paper in pack.notebook.papers { try FileManager.default.copyItem(at: Papers.file(pack.notebook.id, paper), to: new.appending(path: paper)) }
        try Disk.queue.sync {
            try FileManager.default.createDirectory(at: Disk.root, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: place.path) {
                _ = try FileManager.default.replaceItemAt(place, withItemAt: new)
            } else {
                try FileManager.default.moveItem(at: new, to: place)
            }
        }
        return pack.notebook
    }
}
