import PencilKit
import UIKit

/// A notebook as a file: the PDF for people, and the original that it can be brought back from.
enum Export {
    /// A4 in points of a PDF.
    static let sheet = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)

    /// The pages the way they look on the screen.
    static func pdf(_ notebook: Notebook) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: notebook.name]
        return UIGraphicsPDFRenderer(bounds: sheet, format: format).pdfData { context in
            for page in notebook.pages {
                autoreleasepool {
                    context.beginPage()
                    draw(notebook.id, page, in: context.cgContext)
                }
            }
        }
    }

    /// One page, squares and ink, on a sheet of A4.
    static func draw(_ notebook: UUID, _ page: UUID, in context: CGContext) {
        let size = Paper.size
        context.saveGState()
        context.scaleBy(x: sheet.width / size.width, y: sheet.height / size.height)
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
        let drawing = Disk.queue.sync { Disk.drawing(notebook, page) }
        let box = drawing.bounds.intersection(CGRect(origin: .zero, size: size))
        if !box.isNull, !box.isEmpty { ink(drawing, box, 2.5).draw(in: box) }
        context.restoreGState()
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
        let new = URL.temporaryDirectory.appending(path: UUID().uuidString)
        for (page, ink) in pack.inks { try Disk.write(ink, to: new.appending(path: page + ".ink")) }
        let mine = try? Data(contentsOf: place.appending(path: "chat.json"))
        if let chat = Turn.joined(pack.chat, mine) { try Disk.write(chat, to: new.appending(path: "chat.json")) }
        if let texts = pack.texts { try Disk.write(texts, to: new.appending(path: "pages.json")) }
        if let copy = pack.copy { try Disk.write(copy, to: new.appending(path: "copy.json")) }
        try Disk.write(JSONEncoder().encode(pack.notebook), to: new.appending(path: "notebook.json"))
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
