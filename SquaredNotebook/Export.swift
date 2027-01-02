import PencilKit
import UIKit

/// A notebook as a file: the PDF for people, and the original that it can be brought back from.
enum Export {
    /// A4 in points of a PDF.
    static let sheet = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)

    /// A sheet for a page: A4, upright or on its long side, or as high as what is printed on it or what a whiteboard needs.
    static func sheet(_ notebook: Notebook, _ area: CGRect, _ page: UUID) -> CGRect {
        guard notebook.isBoard || notebook.wide(page) || notebook.print(page) != nil else { return sheet }
        let width = notebook.isBoard || notebook.wide(page) ? sheet.height : sheet.width
        return CGRect(x: 0, y: 0, width: width, height: width * area.height / area.width)
    }

    /// The pages the way they look on the screen.
    static func pdf(_ notebook: Notebook) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: notebook.name]
        return UIGraphicsPDFRenderer(bounds: sheet, format: format).pdfData { context in
            for page in notebook.pages {
                autoreleasepool {
                    let area = notebook.area(page), sheet = sheet(notebook, area, page)
                    context.beginPage(withBounds: sheet, pageInfo: [:])
                    draw(notebook, page, area, on: sheet, in: context.cgContext)
                }
            }
        }
    }

    /// One page on its sheet: the squares or the print, and the ink.
    static func draw(_ notebook: Notebook, _ page: UUID, _ area: CGRect, on sheet: CGRect, in context: CGContext) {
        let print = notebook.print(page), size = notebook.size(page), dark = notebook.dark(page)
        context.saveGState()
        context.scaleBy(x: sheet.width / area.width, y: sheet.height / area.height)
        context.translateBy(x: -area.minX, y: -area.minY)
        if let printed = Papers.page(notebook.id, print) {
            Papers.draw(printed, filling: size, in: context)
        } else if !notebook.isBoard {
            if dark {
                context.setFillColor(Tint.dark.ground.cgColor)
                context.fill(CGRect(origin: .zero, size: size))
            }
            notebook.sheet(page).draw(size, in: context, notebook.tint(page))
        }
        Picture.draw(notebook.pictures(page), notebook.id, in: context)
        Thing.draw(notebook.things(page), in: context, dark: dark)
        let drawing = Disk.queue.sync { Disk.drawing(notebook.id, page) }
        let box = drawing.bounds.intersection(CGRect(origin: .zero, size: size))
        if !box.isNull, !box.isEmpty { lay(drawing, box, min(2.5, 6000 / max(box.width, box.height)), on: Papers.tone(notebook.id, print, notebook.pictures(page), size), dark: dark) }
        Thing.cover(notebook.things(page), in: context)
        context.restoreGState()
    }

    /// A page as a picture: the print, the pictures and the ink, without the squares. An AI gets it as on white
    /// paper, and what is `shown` to people is as dark as the page.
    static func picture(_ notebook: Notebook, _ page: UUID, scale: CGFloat, shown: Bool = false) -> UIImage {
        let print = notebook.print(page), whole = notebook.area(page), dark = shown && notebook.dark(page)
        // Things on a whiteboard may be very far from each other.
        let scale = notebook.isBoard ? min(scale, 4000 / max(whole.width, whole.height)) : scale
        let drawing = Disk.queue.sync { Disk.drawing(notebook.id, page) }, printed = Papers.page(notebook.id, print)
        let pictures = notebook.pictures(page), things = notebook.things(page).filter { $0.comment == nil }
        guard printed != nil || !pictures.isEmpty || !things.isEmpty else { return ink(drawing, whole, scale, dark: dark) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = printed != nil
        return UIGraphicsImageRenderer(size: whole.size, format: format).image { context in
            if let printed {
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: whole.size))
                Papers.draw(printed, filling: whole.size, in: context.cgContext)
            }
            context.cgContext.translateBy(x: -whole.minX, y: -whole.minY)
            Picture.draw(pictures, notebook.id, in: context.cgContext)
            Thing.draw(things, in: context.cgContext, dark: dark)
            if !drawing.strokes.isEmpty { lay(drawing, whole, scale, on: Papers.tone(notebook.id, print, pictures, notebook.size(page)), dark: dark) }
            // An AI sees what is under it.
            Thing.cover(things, in: context.cgContext, lifted: !shown)
        }
    }

    /// Lays the ink over what was drawn before. Where that is light, the highlighter lies under the words, as on paper.
    static func lay(_ drawing: PKDrawing, _ part: CGRect, _ scale: CGFloat, on tone: @autoclosure () -> Tone?, dark: Bool = false) {
        let strokes = drawing.strokes
        // Multiplied with dark paper, nothing would be left of it.
        guard !dark, strokes.contains(where: { $0.ink.inkType == .marker }), let tone = tone() else { return ink(drawing, part, scale, dark: dark).draw(in: part) }
        var under: [PKStroke] = [], over: [PKStroke] = []
        for stroke in strokes { if stroke.ink.inkType == .marker, !tone.sinks(stroke) { under.append(stroke) } else { over.append(stroke) } }
        if !under.isEmpty { ink(PKDrawing(strokes: under), part, scale).draw(in: part, blendMode: .multiply, alpha: 1) }
        if !over.isEmpty { ink(PKDrawing(strokes: over), part, scale).draw(in: part) }
    }

    /// The ink in its own colours, or in those it has on dark paper, whatever the screen is set to.
    static func ink(_ drawing: PKDrawing, _ box: CGRect, _ scale: CGFloat, dark: Bool = false) -> UIImage {
        let drawing = Ink.fit(drawing, dark: dark)
        return Nib.sure {
            var image = UIImage()
            UITraitCollection(userInterfaceStyle: dark ? .dark : .light).performAsCurrent { image = drawing.image(from: box, scale: scale) }
            return image
        } ?? Nib.draw(drawing, box, scale, dark: dark)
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
        return try bound(pack)
    }

    /// The same out of its parts, as they came from our cloud.
    static func pack(_ notebook: Notebook, inks: [String: Data], chat: Data?, texts: Data?, copy: Data?) throws -> Data {
        try bound(Pack(notebook: notebook, inks: inks, chat: chat, texts: texts, copy: copy))
    }

    private static func bound(_ pack: Pack) throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(pack)
    }

    /// Only what it says about itself.
    static func notebook(in data: Data) throws -> Notebook {
        let pack = try PropertyListDecoder().decode(Pack.self, from: data)
        guard pack.version == 1 else { throw Trouble(text: "“\(pack.notebook.name)” was saved by a newer version of the app. Update the app.") }
        return pack.notebook
    }

    /// Takes over only the questions that were asked in another version of a notebook.
    static func takeChat(_ data: Data) throws {
        let pack = try PropertyListDecoder().decode(Pack.self, from: data)
        if let chat = pack.chat { try takeChat(chat, pack.notebook.id) }
    }

    static func takeChat(_ chat: Data, _ id: UUID) throws {
        let file = Disk.folder(id).appending(path: "chat.json"), mine = try? Data(contentsOf: file)
        func known(_ data: Data?) -> Set<UUID> { Set((data.flatMap { try? JSONDecoder().decode([Turn].self, from: $0) } ?? []).map(\.id)) }
        guard !known(chat).isSubset(of: known(mine)), let all = Turn.joined(chat, mine) else { return }
        try Disk.queue.sync { try Disk.write(all, to: file) }
    }

    /// Puts it in place as another notebook, beside the one that it is a version of.
    static func double(_ data: Data, as id: UUID) throws -> Notebook {
        var pack = try PropertyListDecoder().decode(Pack.self, from: data)
        let old = pack.notebook.id
        for paper in pack.notebook.papers where !FileManager.default.fileExists(atPath: Papers.file(id, paper).path) {
            try Disk.write(Data(contentsOf: Papers.file(old, paper), options: .mappedIfSafe), to: Disk.root.appending(path: id.uuidString).appending(path: paper))
        }
        (pack.notebook.id, pack.notebook.name) = (id, String(localized: "\(pack.notebook.name) (other version)"))
        (pack.notebook.drive, pack.notebook.original, pack.notebook.saved, pack.notebook.taken) = (nil, nil, nil, nil)
        // Nobody has opened it yet.
        pack.notebook.seen = nil
        return try unpack(PropertyListEncoder().encode(pack))
    }

    /// Puts the files of a notebook in place, all or nothing, and returns it.
    static func unpack(_ data: Data) throws -> Notebook {
        let ready = try lay(data)
        try put(ready.files, ready.notebook.id)
        return ready.notebook
    }

    /// Lays the files of a notebook ready beside the old ones, which stay as they are.
    static func lay(_ data: Data) throws -> (notebook: Notebook, files: URL) {
        var pack = try PropertyListDecoder().decode(Pack.self, from: data)
        guard pack.version == 1 else { throw Trouble(text: "“\(pack.notebook.name)” was saved by a newer version of the app. Update the app first.") }
        // Everything in it has a plain name, and there is a page to open.
        guard !pack.notebook.pages.isEmpty, pack.inks.keys.allSatisfy({ UUID(uuidString: $0) != nil }), pack.notebook.papers.allSatisfy({ !$0.isEmpty && !$0.contains("/") && $0 != ".." && $0 != "." }) else {
            throw Trouble(text: "“\(pack.notebook.name)” is damaged.")
        }
        pack.notebook.open = min(max(pack.notebook.open, 0), pack.notebook.pages.count - 1)
        pack.notebook.writers = nil
        // The PDFs behind its pages come by themselves.
        for paper in pack.notebook.papers where !FileManager.default.fileExists(atPath: Papers.file(pack.notebook.id, paper).path) {
            throw Trouble(text: "“\(pack.notebook.name)” isn't complete yet. It will come with the next sync.")
        }
        let new = URL.temporaryDirectory.appending(path: UUID().uuidString)
        for (page, ink) in pack.inks { try Disk.write(ink, to: new.appending(path: page + ".ink")) }
        /// What is the same as before keeps its date: by that, each of the two clouds sees whether something is new.
        func write(_ data: Data, _ name: String) throws {
            let old = Disk.folder(pack.notebook.id).appending(path: name)
            if (try? Data(contentsOf: old)) == data {
                try FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: old, to: new.appending(path: name))
            } else { try Disk.write(data, to: new.appending(path: name)) }
        }
        let mine = try? Data(contentsOf: Disk.folder(pack.notebook.id).appending(path: "chat.json"))
        if let chat = Turn.joined(pack.chat, mine) { try write(chat, "chat.json") }
        if let texts = pack.texts { try Disk.write(texts, to: new.appending(path: "pages.json")) }
        // What was typed on this device cost something: it isn't thrown away for nothing.
        if let copy = pack.copy ?? (try? Data(contentsOf: Copy.file(pack.notebook.id))) { try write(copy, "copy.json") }
        try Disk.write(JSONEncoder().encode(pack.notebook), to: new.appending(path: "notebook.json"))
        for paper in pack.notebook.papers { try FileManager.default.copyItem(at: Papers.file(pack.notebook.id, paper), to: new.appending(path: paper)) }
        return (pack.notebook, new)
    }

    /// Puts them in the place of the old ones. This takes no time.
    static func put(_ new: URL, _ id: UUID) throws {
        let place = Disk.folder(id)
        try Disk.queue.sync {
            try FileManager.default.createDirectory(at: Disk.root, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: place.path) {
                _ = try FileManager.default.replaceItemAt(place, withItemAt: new)
            } else {
                try FileManager.default.moveItem(at: new, to: place)
            }
        }
    }
}
