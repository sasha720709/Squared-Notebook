import Observation
import PDFKit
import PencilKit
import SwiftUI
import UniformTypeIdentifiers

/// A4 at 4 points to the millimetre, so a 5 mm square is 20 points.
enum Paper {
    static let size = CGSize(width: 840, height: 1188)
    /// The same sheet on its long side.
    static let wide = CGSize(width: size.height, height: size.width)
    /// A printed page is as wide as the others, and as high as it has to be.
    static func size(_ print: Print?) -> CGSize { print.map { CGSize(width: size.width, height: (size.width * $0.tall).rounded()) } ?? size }
}

enum Tool: String {
    case pen, marker, eraser, lasso, shape, note, text
    /// Only for those who put them in the bar.
    case fountain, liner, brush, pencil, laser, tape, comment

    /// They share the colours to choose from.
    static let pens: [Tool] = [.pen, .fountain, .liner, .brush, .pencil]
    var isPen: Bool { Self.pens.contains(self) }
    /// Whether it leaves ink.
    var writes: Bool { isPen || self == .marker }
    /// Whether it has a colour of its own to choose.
    var coloured: Bool { writes || self == .laser || self == .tape }
    /// Whether scratching something out and tapping a circle mean something. In a drawing they would be a part of it.
    var signs: Bool { isPen && self != .pencil && self != .brush }
    /// Its button in the bar.
    var item: BarItem { BarItem(rawValue: rawValue) ?? .pen }
}

/// What a question is about. The pictures are made while the answers open.
struct Circled {
    let id = UUID()
    /// The whole page, with the circle in red.
    let page: Task<Data, Never>
    /// The circled part from close by.
    let part: Task<Data, Never>
    /// What of the page is in the first one.
    let sight: Sight?
}

/// The open notebook: its pages, the tool in hand, saving, and what is asked about.
@MainActor @Observable
final class Desk {
    private(set) var at = 0
    private(set) var count = 1
    private(set) var tool = Tool.pen
    private(set) var color = Ink.last(.pen)
    private(set) var light = Ink.last(.marker)
    /// Each of the other pens has a colour of its own, and so has the laser pointer.
    private var others: [Tool: String] = [:]
    /// The pen that was in the hand last.
    private(set) var nib = Tool.pen
    /// The colours to choose from.
    private(set) var inks = Ink.kept(light: false)
    private(set) var lights = Ink.kept(light: true)
    /// Whether the lasso is drawn freely, or as a rectangle.
    private(set) var free = false
    /// The overview of the pages is open.
    private(set) var overview = false
    /// Counts how often a page was saved, for its small picture.
    private(set) var versions: [UUID: Int] = [:]
    /// Three colours for the menu of a squeezed Pencil: the last ones used, each in its place.
    private(set) var quick = Array(Ink.all.prefix(3))
    private(set) var eraser = Eraser.widths[1]
    /// The shape that is drawn next.
    private(set) var shape = Thing.Kind.box
    private(set) var erases = Eraser.kind
    private(set) var canUndo = false
    private(set) var canRedo = false
    var panel = false
    /// The answers stand beside the page, which makes room for them, and don't float over it.
    var beside = Desk.besides { didSet { UserDefaults.standard.set(beside, forKey: Self.besideKey) } }
    static let besideKey = "answers.beside"
    static var besides: Bool { UserDefaults.standard.object(forKey: besideKey) as? Bool ?? true }
    /// How wide they are there.
    var column = UserDefaults.standard.object(forKey: "answers.width") as? Double ?? 372
    /// Whether they would stand beside the page in this window: a narrow one has no room for that.
    @ObservationIgnored var stands = false
    /// How much of the right side they take now.
    @ObservationIgnored var side = 0.0 { didSet { if side != oldValue, !pulling { strip.side = side } } }
    /// Their edge is held: the page waits until it is let go.
    @ObservationIgnored var pulling = false {
        didSet {
            guard oldValue, !pulling else { return }
            strip.side = side
            UserDefaults.standard.set(column, forKey: "answers.width")
        }
    }
    /// What lies over the page, by name, in the window.
    @ObservationIgnored var covers: [String: CGRect] = [:]
    @ObservationIgnored lazy var trace = Trace()
    /// For what is said to be written on the page.
    @ObservationIgnored lazy var voice = Voice()
    /// The dot of the laser pointer, over everything.
    @ObservationIgnored lazy var laser = Laser()
    /// While pages are only read, the Pencil is the laser pointer for whoever has one in the bar.
    var points: Bool { still && !reading && has(.laser) }
    /// The answers are at the side away from what is asked about, until they are moved.
    private(set) var panelLeft = false
    /// Where the answers were moved to: their upper left corner, and how wide the window of the app was then.
    var panelAt = UserDefaults.standard.string(forKey: "panel.at").map { NSCoder.cgPoint(for: $0) }
    var panelIn = UserDefaults.standard.double(forKey: "panel.in")
    /// Only the page is there, to be read. A tap ends it.
    private(set) var still = false
    /// How much of the top what lies above the pages takes, and how much of that are glasses with the page behind them.
    @ObservationIgnored var bar = 0.0 { didSet { if bar != oldValue { strip.layOver() } } }
    @ObservationIgnored private(set) var afloat = 0.0
    func cover(_ bar: Double, afloat: Double) {
        let other = afloat != self.afloat
        self.afloat = afloat
        // Both at once, or the page would go two ways.
        if bar != self.bar { self.bar = bar } else if other { strip.layOver() }
    }
    /// Something is being written, or was a moment ago.
    private(set) var writing = false
    /// Where the Pencil was squeezed, in the window; its menu is open there.
    private(set) var squeezed: CGPoint?
    /// Where on the page the menu was opened with a finger, if there is something to paste there.
    private(set) var pasting: CGPoint?
    /// How large the answers are; without a height, as high as they need to be.
    var panelSize = CGSize(width: UserDefaults.standard.object(forKey: "panel.width") as? Double ?? 364, height: UserDefaults.standard.double(forKey: "panel.height"))
    /// On which side of the page the tools are.
    private(set) var dock = Dock.kept
    /// How large the page is: at 100 it is as wide as the screen.
    var zoom = 100
    /// A ruler lies on the page.
    private(set) var ruled = false
    /// The choices of the tool in hand are out, and on which side of the page their bar is.
    var hanging = false
    var hangs = Dock.top
    /// Where the tools are in the window.
    var places: [Tool: CGRect] = [:]
    /// The row of the tools is moving under the finger. Where they are matters once it rests.
    var rolling = false
    var circled: Circled? { didSet { if circled == nil { strip.page?.deselect() } } }
    var trouble: String?
    /// Slides are being turned into pages.
    private(set) var preparing: URL?
    /// The places the AI points at, on all pages.
    private(set) var remarks: [Remark] = []

    /// What was cut or copied last.
    @ObservationIgnored static var clip: [PKStroke] = []
    /// The state of the pasteboard then: if it has moved on, something else was copied since.
    @ObservationIgnored static var clipped = -1
    /// The copied page is still becoming a PDF.
    @ObservationIgnored private static var packing: Task<Void, Never>?
    /// Whether something could be pasted when it was last asked.
    @ObservationIgnored private static var full = false

    @ObservationIgnored lazy var strip: StripView = {
        let strip = StripView()
        strip.desk = self
        return strip
    }()
    /// On an iPhone the pages are only read.
    @ObservationIgnored private(set) var reading = false
    @ObservationIgnored private var id: UUID?
    @ObservationIgnored private weak var store: Store?
    @ObservationIgnored private var unsaved: [UUID: PageView] = [:]
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var quiet: Task<Void, Never>?
    @ObservationIgnored private var before = Tool.pen
    /// The pen or the highlighter, whichever was in the hand last.
    @ObservationIgnored private(set) var writer = Tool.pen
    @ObservationIgnored private var painted: [String] = []
    @ObservationIgnored private var closed = Date.distantPast
    @ObservationIgnored private var pause: Task<Void, Never>?

    private var book: Notebook? { id.flatMap { store?[$0] } }

    func open(_ id: UUID, in store: Store, reading: Bool) {
        if self.id == nil {
            // It may be closing only now, or be open in another window: what is new there is saved before it is read here.
            for other in Self.opened where other.id == id {
                other.flush()
                other.remember()
            }
            if !reading { store.widen(id) }
        }
        guard let notebook = store[id] else { return }
        let others = !Self.opened.isEmpty
        Self.all = Self.opened.filter { $0 !== self }.map(Open.init) + [Open(desk: self)]
        Kit.canvas = notebook.isCanvas
        guard self.id == nil else { return again(notebook) }
        (self.id, self.store, self.reading) = (id, store, reading)
        remarks = Remark.kept(id).filter { notebook.pages.contains($0.page) }
        unpack()
        // What is laid down belongs to the last whiteboard; one starts with a pen. So does one whose tool was put away.
        let first = Tool.pens.first(where: has) ?? .pen
        if [.shape, .note, .text, .laser, .tape, .comment].contains(tool) || !has(tool) { tool = first }
        nib = tool.isPen ? tool : first
        writer = tool.writes ? tool : first
        // The colour in use can always be chosen.
        if !inks.contains(color) { keep(inks + [color], light: false) }
        if !lights.contains(light) { keep(lights + [light], light: true) }
        count = notebook.pages.count
        at = min(max(notebook.open, 0), count - 1)
        Remote.shared.used()
        // Whoever comes back to it from another notebook finds it as it was.
        if others, let left = Self.left[id] {
            (panel, panelLeft, circled) = (left.panel, left.panelLeft, left.circled)
            strip.wanted = left.look
        }
        strip.open(id, pages: notebook.pages, at: at)
        shown()
        store.update(id, quietly: true) { $0.seen = .now }
        Steps.log("\(board ? "whiteboard" : canvas ? "canvas" : "notebook with \(count) pages") opened, \(tool.rawValue)")
        if board || canvas { Tally.did(board ? "board" : "canvas") }
    }

    /// It is shown again after it was closed. If its pages have gone by then, they come back as they are on the disk now.
    private func again(_ notebook: Notebook) {
        guard strip.desk == nil else { return }
        strip.desk = self
        remarks = Remark.kept(notebook.id).filter { notebook.pages.contains($0.page) }
        count = notebook.pages.count
        at = min(max(notebook.open, 0), count - 1)
        strip.wanted = Self.left[notebook.id]?.look
        strip.open(notebook.id, pages: notebook.pages, at: at)
        undoChanged()
        shown()
    }

    /// Takes out the tools as they were left, in a notebook or in a canvas.
    private func unpack() {
        let kept = UserDefaults.standard
        tool = kept.string(forKey: Kit.key("tool")).flatMap(Tool.init) ?? (canvas ? .pencil : .pen)
        (color, light) = (Ink.last(.pen), Ink.last(.marker))
        (inks, lights) = (Ink.kept(light: false), Ink.kept(light: true))
        free = kept.bool(forKey: Kit.key("lasso.free"))
        quick = kept.stringArray(forKey: Kit.key("quick")) ?? Array(Ink.first.prefix(3))
        eraser = kept.object(forKey: Kit.key("eraser")) as? Double ?? Eraser.widths[1]
        shape = kept.string(forKey: Kit.key("shape")).flatMap(Thing.Kind.init) ?? .box
        erases = Eraser.kind
    }

    /// The notebooks that are open, in every window. The one opened last is at the end, and often it is open already
    /// when the one before it closes.
    static var opened: [Desk] { all.compactMap(\.desk).filter { !$0.gone } }
    @ObservationIgnored private static var all: [Open] = []
    private struct Open { weak var desk: Desk? }
    /// How notebooks were left since the app was started.
    @ObservationIgnored private static var left: [UUID: Left] = [:]
    private struct Left {
        var panel: Bool
        var panelLeft: Bool
        var circled: Circled?
        var look: StripView.Look?
    }
    /// This window has nothing to do with the notebook any more, and goes back to its folder.
    private(set) var gone = false

    func close() {
        Steps.log("closed")
        voice.cancel()
        flush()
        remember()
        Self.all = Self.opened.filter { $0 !== self }.map(Open.init)
        Kit.canvas = Self.opened.last?.canvas ?? false
        // With tabs, another one is open already.
        let open = !Self.opened.isEmpty
        Qwen.around.withLock { $0.open = open }
        // iPadOS can keep what belongs to a closed notebook for good, where a menu or the keyboard was open in it. Then only
        // an empty shell stays, or the memory would end at some point.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, !Self.opened.contains(where: { $0 === self }) else { return }
            // A window that was closed can keep its pages too.
            if let there = self.strip.window, there.windowScene.map({ $0.activationState != .unattached }) ?? true { return }
            Steps.log("closed, but something keeps it")
            self.strip.empty()
        }
    }

    private func remember() { if let id { Self.left[id] = Left(panel: panel, panelLeft: panelLeft, circled: circled, look: strip.look) } }

    /// The pages are in a window. A notebook is open in one window only, or what is written in the first would replace what
    /// is written in the second: another one that has it goes back to the folder.
    func shown() {
        guard let id, !gone, let here = strip.window?.windowScene else { return }
        for other in Self.opened where other !== self && other.id == id {
            // In the same window it is only the one that is closing.
            if let there = other.strip.window?.windowScene, there !== here { other.leave() }
        }
    }

    /// The notebook was opened in another window, or deleted there. What is new in it is saved first.
    func leave() {
        flush()
        gone = true
    }

    // MARK: Pages

    /// The strip has come to another page.
    func turned(to index: Int) {
        Steps.log("page \(index + 1)")
        Remote.shared.used()
        at = index
        circled = nil
        undoChanged()
    }

    /// The strip has come to rest.
    func rested() {
        if let id { store?.update(id, quietly: true) { $0.open = at } }
    }

    enum Spot { case before, after, first, last }

    /// A new page beside the open one, or at one of the ends.
    func addPage(_ spot: Spot) {
        guard let book, !reading, !book.pages.isEmpty else { return }
        Steps.log("new page")
        let at = min(max(at, 0), book.pages.count - 1), page = UUID(), index = switch spot {
        case .before: at
        case .after: at + 1
        case .first: 0
        case .last: book.pages.count
        }
        // It has the shape of the one it comes after, or before, and the paper of the open one.
        let near = book.pages[spot == .first ? 0 : spot == .last ? book.pages.count - 1 : at], wide = book.size(near).width > book.size(near).height
        let sheet = sheet, tint = tint
        store?.update(book.id) {
            $0.pages.insert(page, at: index)
            if wide { $0.wides = ($0.wides ?? []).union([page.uuidString]) }
            if sheet != .squares { $0.sheets = ($0.sheets ?? [:]).merging([page.uuidString: sheet]) { $1 } }
            $0.lay(tint, on: page.uuidString)
            $0.changed = .now
        }
        count = book.pages.count + 1
        strip.insert(page, at: index)
    }

    /// The pages of a PDF or of slides, behind the open one.
    func addPages(_ url: URL) async throws {
        guard let id, !reading else { return }
        Steps.log("file added")
        Tally.did("pdf")
        preparing = url
        defer { preparing = nil }
        add(try await Papers.take(url, into: id))
    }

    /// Lays in pages whose file is beside the notebook already: behind the open one, or behind this one. Returns the last.
    @discardableResult func add(_ new: [(page: UUID, print: Print)], behind last: UUID? = nil) -> UUID? {
        flush()
        guard let book else { return nil }
        let spot = (last.flatMap { book.pages.firstIndex(of: $0) } ?? at) + 1
        store?.update(book.id) { $0.lay(new, at: spot) }
        count = book.pages.count + new.count
        // Of several files, the first one is what is looked at.
        let shown = last == nil ? spot : at < spot ? at : at + new.count
        strip.arrange(self.book?.pages ?? [], at: shown)
        turned(to: shown)
        rested()
        return new.last?.page
    }

    func print(_ page: UUID) -> Print? { book?.print(page) }
    func sheet(_ page: UUID) -> Sheet { book?.sheet(page) ?? .squares }
    func tint(_ page: UUID) -> Tint { book?.tint(page) ?? .blue }
    func size(_ page: UUID) -> CGSize { book?.size(page) ?? Paper.size }
    func pictures(_ page: UUID) -> [Picture] { book?.pictures(page) ?? [] }
    func holds(_ page: UUID) -> Bool { book?.pages.contains(page) == true }
    func things(_ page: UUID) -> [Thing] { book?.things(page) ?? [] }
    var notebook: UUID? { id }
    var board: Bool { book?.isBoard == true }
    var canvas: Bool { book?.isCanvas == true }
    private var kind: TopBar.Kind { board ? .board : canvas ? .canvas : .book }

    private var current: UUID? { book.flatMap { $0.pages.indices.contains(at) ? $0.pages[at] : nil } }
    /// What is printed on the open page, and the colour of its paper.
    var sheet: Sheet { current.map { self.sheet($0) } ?? .squares }
    var tint: Tint { current.map { self.tint($0) } ?? .blue }
    /// The open page is dark, and nothing white is printed on it.
    var dark: Bool { current.map { book?.dark($0) == true } ?? false }
    /// Whether the open page lies on its long side, and whether it can be turned: a printed one can't.
    var wide: Bool { current.map { size($0) }.map { $0.width > $0.height } ?? false }
    var turns: Bool { !board && current.map { self.print($0) == nil } ?? false }
    /// The pages follow each other downwards, to write as to read.
    var down: Bool { book?.down == true && !board }

    /// Turns the open page onto its long side or its short one. New pages take it from there.
    func turn(wide: Bool) {
        guard turns, !reading, wide != self.wide else { return }
        Steps.log(wide ? "landscape" : "portrait")
        strip.page?.turn(wide: wide)
    }

    /// The page tells it, also when it is turned back by undo.
    func shape(_ page: UUID, wide: Bool) {
        guard let book else { return }
        store?.update(book.id) {
            var wides = $0.wides ?? []
            if wide { wides.insert(page.uuidString) } else { wides.remove(page.uuidString) }
            $0.wides = wides.isEmpty ? nil : wides
            $0.changed = .now
        }
    }

    /// Lets the pages follow each other downwards or sideways, in the whole notebook.
    func scroll(down: Bool) {
        guard let book, !reading, !board, down != self.down else { return }
        Steps.log("scrolls \(down ? "downwards" : "sideways")")
        flush()
        store?.update(book.id) {
            $0.down = down ? true : nil
            $0.changed = .now
        }
        strip.turn()
        undoChanged()
    }

    /// Lays other paper under this page, or under all of them. New pages take it from there.
    func lay(_ sheet: Sheet, _ tint: Tint, everywhere: Bool = false) {
        guard let book, let current, !reading else { return }
        Steps.log("paper \(sheet.rawValue) \(tint.rawValue)")
        (Sheet.usual, Tint.usual) = (sheet, tint)
        let pages = everywhere ? book.pages : [current]
        store?.update(book.id) {
            var sheets = $0.sheets ?? [:]
            for page in pages.map(\.uuidString) {
                sheets[page] = sheet == .squares ? nil : sheet
                $0.lay(tint, on: page)
            }
            $0.sheets = sheets.isEmpty ? nil : sheets
            $0.changed = .now
        }
        strip.layPaper()
        // The colours look different there.
        strip.useTool()
        for page in pages { versions[page, default: 0] += 1 }
    }

    // MARK: Pictures and copied pages

    /// What is put down only once its page was taken away belongs nowhere any more.
    func setPictures(_ pictures: [Picture], on page: UUID) {
        guard let book, !reading, book.pages.contains(page) else { return }
        store?.update(book.id) {
            var all = $0.pictures ?? [:]
            all[page.uuidString] = pictures.isEmpty ? nil : pictures
            $0.pictures = all.isEmpty ? nil : all
            $0.changed = .now
        }
        versions[page, default: 0] += 1
    }

    func setThings(_ things: [Thing], on page: UUID) {
        guard let book, !reading, book.pages.contains(page) else { return }
        store?.update(book.id) {
            var all = $0.things ?? [:]
            all[page.uuidString] = things.isEmpty ? nil : things
            $0.things = all.isEmpty ? nil : all
            $0.changed = .now
        }
        versions[page, default: 0] += 1
    }

    /// What lies on a page now, from somewhere else. Undo knows of it if the page is there.
    func lay(_ things: [Thing], on page: UUID) { if !strip.lay(things, on: page) { setThings(things, on: page) } }

    /// Lays a photo on the open page, where one is looking, and leaves it in the hand. A large one takes a moment.
    func insert(_ image: UIImage, at spot: CGPoint? = nil) {
        guard let id, let page = strip.page else { return }
        Steps.log("picture")
        Tally.did("photo")
        let goal = page.id, spot = spot ?? page.middle, size = page.size
        Task {
            do {
                let new = try await Studio.ask { Result {
                    let new = try Picture.keep(image, in: id, at: spot, on: size)
                    // Drawn already, so that it is there together with its frame.
                    _ = new.image(id)
                    return new
                } }.get()
                // The pages may have been turned meanwhile.
                if let page = strip.view(goal) {
                    page.add(new)
                    if page !== strip.page { page.letGo() }
                } else if holds(goal) { setPictures(pictures(goal) + [new], on: goal) }
            } catch { trouble = error.localizedDescription }
        }
    }

    /// Copies the open page: for this app with all that is on it, for others as a PDF.
    func copyPage() {
        flush()
        guard var book, let page = current, let data = try? PropertyListEncoder().encode(Copied(book, page)) else { return }
        book.pages = [page]
        let board = UIPasteboard.general, alone = book
        board.setItems([[Copied.type: data]])
        let count = board.changeCount
        // A full page takes a moment to become a PDF. Something else may be copied meanwhile.
        Self.packing = Task {
            let pdf = await Studio.ask { Export.pdf(alone) }
            if board.changeCount == count, Self.clipped != count { board.setItems([[Copied.type: data, UTType.pdf.identifier: pdf]]) }
        }
    }

    /// Something that can be pasted is there. Asking this shows no question of the system, but it can take a while.
    static func canPaste() async -> Bool {
        if clip.isEmpty { full = await Studio.system { Found.there } } else { full = true }
        return full
    }

    /// What lies in the clipboard. It may be that of an iPhone or a Mac nearby, and then a photo takes seconds to come.
    /// The system may also ask the user first. So nothing of this is done on the main thread.
    private enum Found {
        case strokes, page(Copied), pdf(Data), images([UIImage]), files([NSItemProvider]), nothing

        static var there: Bool {
            let board = UIPasteboard.general
            return board.hasImages || board.contains(pasteboardTypes: [Copied.type, UTType.pdf.identifier, UTType.fileURL.identifier])
        }

        /// - Parameters:
        ///   - clipped: the state of the clipboard when strokes were copied. Nil if there are none.
        ///   - flat: a page has to lie on a whiteboard as a picture.
        init(clipped: Int?, flat: Bool, in notebook: UUID?) {
            let board = UIPasteboard.general, pdf = UTType.pdf.identifier
            if let clipped, clipped == board.changeCount { self = .strokes }
            else if flat, let data = board.data(forPasteboardType: pdf) { self = .pdf(data) }
            else if !flat, let data = board.data(forPasteboardType: Copied.type), let copied = try? PropertyListDecoder().decode(Copied.self, from: data), copied.whole(for: notebook) { self = .page(copied) }
            else if let data = board.data(forPasteboardType: pdf) { self = .pdf(data) }
            else if let images = board.images, !images.isEmpty { self = .images(images) }
            // A photo that is still in its file, or one that iPadOS doesn't hand over.
            else if board.hasImages || board.contains(pasteboardTypes: [UTType.fileURL.identifier]) { self = .files(board.itemProviders) }
            else { self = clipped == nil ? .nothing : .strokes }
        }
    }

    /// Pastes what was copied last: strokes or a picture on this page, a page or a PDF behind it.
    func paste(at spot: CGPoint? = nil) {
        Steps.log("paste")
        Tally.did("paste")
        let clipped = Self.clip.isEmpty ? nil : Self.clipped, flat = board, packing = Self.packing, id = id
        Task {
            if flat { await packing?.value }
            let found = await Studio.system { Found(clipped: clipped, flat: flat, in: id) }
            guard !gone else { return }
            switch found {
            case .strokes: strip.page?.paste(at: spot)
            case .page(let copied): pastePage(copied)
            case .pdf(let data) where flat:
                if let image = await Studio.ask({ Self.first(data) }) { insert(image, at: spot) } else { trouble = String(localized: "There is nothing to paste.") }
            case .pdf(let data):
                let file = URL.temporaryDirectory.appending(path: "Pasted.pdf")
                do {
                    try await Studio.ask { Result { try data.write(to: file) } }.get()
                    try await addPages(file)
                } catch { trouble = error.localizedDescription }
            case .images(let images): for image in images { insert(image, at: spot) }
            case .files(let files): take(files, at: spot, else: String(localized: "Allow pasting in the Settings app: Apps, Open Write, Paste from Other Apps."))
            case .nothing: trouble = String(localized: "There is nothing to paste.")
            }
        }
    }

    /// Lays down the pictures that were dropped or copied somewhere else.
    func take(_ all: [NSItemProvider], at spot: CGPoint?, else words: String) {
        guard !reading else { return }
        Task {
            var some = false
            for one in all {
                guard let image = await Self.image(one) else { continue }
                insert(image, at: spot)
                some = true
            }
            if !some { trouble = words }
        }
    }

    private static func image(_ from: NSItemProvider) async -> UIImage? {
        let data: Data? = await withCheckedContinuation { done in
            if let type = from.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true }) {
                _ = from.loadDataRepresentation(forTypeIdentifier: type) { data, _ in done.resume(returning: data) }
            } else if from.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = from.loadObject(ofClass: URL.self) { file, _ in
                    guard let file else { return done.resume(returning: nil) }
                    let mine = file.startAccessingSecurityScopedResource()
                    defer { if mine { file.stopAccessingSecurityScopedResource() } }
                    done.resume(returning: try? Data(contentsOf: file))
                }
            } else { done.resume(returning: nil) }
        }
        return data.flatMap(UIImage.init)
    }

    /// A whiteboard has one page only: a copied one lies on it as a picture.
    nonisolated private static func first(_ pdf: Data) -> UIImage? {
        guard let document = PDFDocument(data: Burn.flat(pdf) ?? pdf), let page = document.page(0) else { return nil }
        return withExtendedLifetime(document) { Papers.picture(page, within: CGSize(width: 2000, height: 2000)) }
    }

    private func pastePage(_ copied: Copied) {
        guard let book, !reading else { return }
        do {
            let page = try copied.place(in: book.id), key = page.uuidString
            store?.update(book.id) {
                $0.pages.insert(page, at: at + 1)
                if let print = copied.print { $0.prints = ($0.prints ?? [:]).merging([key: print]) { $1 } }
                if let sheet = copied.sheet { $0.sheets = ($0.sheets ?? [:]).merging([key: sheet]) { $1 } }
                $0.lay(copied.dark == true ? .dark : copied.gray == true ? .gray : .blue, on: key)
                if copied.wide == true { $0.wides = ($0.wides ?? []).union([key]) }
                if let things = copied.things { $0.things = ($0.things ?? [:]).merging([key: things]) { $1 } }
                if let pictures = copied.pictures { $0.pictures = ($0.pictures ?? [:]).merging([key: pictures]) { $1 } }
                $0.changed = .now
            }
            count = book.pages.count + 1
            strip.insert(page, at: at + 1)
        } catch { trouble = error.localizedDescription }
    }

    func showAll() { strip.page?.showAll() }
    func clearPage() { strip.page?.wipe() }
    /// Nothing would be lost with the open page.
    var blank: Bool { strip.page.map { $0.drawing.strokes.isEmpty && $0.printed == nil && $0.pictures.isEmpty && $0.things.isEmpty } ?? false }

    func go(to index: Int) {
        guard index != at else { return }
        strip.go(to: index)
    }

    /// Puts the pages in another order. The open one stays open.
    func order(_ pages: [UUID]) {
        guard let book, !reading, pages != book.pages, Set(pages) == Set(book.pages) else { return }
        Steps.log("pages in another order")
        flush()
        at = current.flatMap(pages.firstIndex) ?? 0
        strip.arrange(pages, at: at)
        store?.update(book.id) {
            $0.pages = pages
            $0.open = at
            $0.changed = .now
        }
    }

    func mark(_ page: UUID) {
        guard let id, !reading else { return }
        store?.update(id) {
            var marks = $0.marks ?? []
            if marks.contains(page) { marks.removeAll { $0 == page } } else { marks.append(page) }
            $0.marks = marks
            $0.changed = .now
        }
    }

    /// Takes away pages that the AI has laid in. One that the user has written on stays.
    func discard(_ pages: [UUID]) {
        flush()
        for page in pages {
            guard let book, !reading, book.pages.count > 1, let index = book.pages.firstIndex(of: page), book.pictures(page).isEmpty, book.things(page).isEmpty,
                  drawing(page)?.strokes.isEmpty == true else { continue }
            removePage(index)
        }
    }

    /// The open page, or another one. Then the open one stays open.
    func removePage(_ other: Int? = nil) {
        Steps.log("page deleted")
        flush()
        guard let book, !reading, book.pages.indices.contains(at) else { return }
        var pages = book.pages
        let index = other ?? at, near = index == at
        guard pages.indices.contains(index) else { return }
        let gone = pages.remove(at: index), file = Disk.ink(book.id, gone)
        versions[gone] = nil
        set(remarks.filter { $0.page != gone })
        if pages.isEmpty {
            // The paper stays.
            pages = [UUID()]
            let sheet = book.sheets?[gone.uuidString], key = pages[0].uuidString
            store?.update(book.id) {
                if let sheet { $0.sheets = [key: sheet] }
                ($0.grays, $0.darks) = (nil, nil)
                $0.lay(book.tint(gone), on: key)
                if book.wide(gone) { $0.wides = [key] }
            }
            strip.open(book.id, pages: pages, at: 0)
            turned(to: 0)
        } else if near {
            strip.remove(gone)
        } else {
            at = index < at ? at - 1 : at
            strip.arrange(pages, at: at)
        }
        count = pages.count
        store?.update(book.id) {
            $0.pages = pages
            $0.open = at
            $0.marks?.removeAll { $0 == gone }
            $0.prints?[gone.uuidString] = nil
            $0.sheets?[gone.uuidString] = nil
            $0.grays?.remove(gone.uuidString)
            $0.darks?.remove(gone.uuidString)
            $0.wides?.remove(gone.uuidString)
            $0.pictures?[gone.uuidString] = nil
            $0.things?[gone.uuidString] = nil
            $0.changed = .now
        }
        Disk.queue.async { try? FileManager.default.removeItem(at: file) }
    }

    // MARK: Tools

    /// The app was set up differently while this is open: the tools are taken out again as they are now.
    func setUpAgain() {
        Steps.log("set up differently")
        closeMenu()
        Kit.within(canvas) {
            others = [:]
            unpack()
            // One that was put away can't stay in the hand, and neither can the ruler: nobody could put it down.
            if !has(tool) { tool = Tool.pens.first(where: has) ?? .pen }
            if tool.isPen, nib != tool { nib = tool }
            if tool.writes { writer = tool }
        }
        if ruled, TopBar.kept(kind).place(of: .ruler) == nil { ruled = false }
        withAnimation(.spring(duration: 0.5, bounce: 0.2)) { dock = Dock.kept }
        stand(beside: Self.besides)
        strip.useTool()
    }

    func put(at side: Dock) {
        Steps.log("tools at the \(side.rawValue)")
        dock = side
        Dock.kept = side
    }

    func pick(_ new: Tool) {
        Steps.log(new == .eraser ? "eraser, \(erases.rawValue)" : new.rawValue)
        if new == .laser { Tally.did("laser") }
        if new != tool {
            before = tool
            hanging = false
        }
        tool = new
        if new.isPen, nib != new { nib = new }
        if new.writes { writer = new }
        UserDefaults.standard.set(new.rawValue, forKey: Kit.key("tool"))
        strip.useTool()
    }

    func lasso(free: Bool) {
        self.free = free
        UserDefaults.standard.set(free, forKey: Kit.key("lasso.free"))
        pick(.lasso)
    }

    /// Whether a tool is in the bar.
    func has(_ tool: Tool) -> Bool { TopBar.kept(kind).place(of: tool.item) != nil }

    /// The colour a tool writes in.
    func ink(of tool: Tool) -> String { tool == .pen ? color : tool == .marker ? light : others[tool] ?? Ink.last(tool) }

    /// The colour of a new shape or of words. The bar of a canvas may have no pen: there it is that of the last one used.
    var shade: String { canvas ? ink(of: nib) : color }

    private func dye(_ tool: Tool, _ new: String) {
        if tool == .pen { color = new } else if tool == .marker { light = new } else { others[tool] = new }
        UserDefaults.standard.set(new, forKey: Ink.key(tool))
    }

    /// Takes a tool, which has this colour from now on.
    func paint(_ new: String, _ tool: Tool) {
        dye(tool, new)
        if tool.isPen {
            painted.removeAll { $0 == new }
            painted.append(new)
            // It takes the place of the one that wasn't used for longest.
            if !quick.contains(new), let oldest = quick.indices.min(by: { (painted.lastIndex(of: quick[$0]) ?? -1) < (painted.lastIndex(of: quick[$1]) ?? -1) }) {
                quick[oldest] = new
                UserDefaults.standard.set(quick, forKey: Kit.key("quick"))
            }
        }
        pick(tool)
    }

    private func keep(_ all: [String], light: Bool) {
        if light { lights = all } else { inks = all }
        Ink.keep(all, light: light)
    }

    /// A colour of the user's own goes behind the others and into the hand. While they still look for it, the next
    /// one takes the place of the last. Returns it if it wasn't there before.
    func add(_ new: String, for last: String?, _ tool: Tool) -> String? {
        let light = tool == .marker
        var all = light ? lights : inks
        let at = last.flatMap { all.firstIndex(of: $0) }
        if let at { all.remove(at: at) }
        let known = all.contains(new)
        if !known { all.insert(new, at: at ?? all.count) }
        keep(all, light: light)
        paint(new, tool)
        return known ? nil : new
    }

    /// Takes a colour away. One always stays.
    func remove(_ hex: String, light: Bool) {
        var all = light ? lights : inks
        guard all.count > 1, let at = all.firstIndex(of: hex) else { return }
        all.remove(at: at)
        keep(all, light: light)
        let next = all[min(at, all.count - 1)]
        if light { return self.light == hex ? paint(next, .marker) : () }
        if let spot = quick.firstIndex(of: hex), let other = all.first(where: { !quick.contains($0) }) {
            quick[spot] = other
            UserDefaults.standard.set(quick, forKey: Kit.key("quick"))
        }
        for pen in Tool.pens where ink(of: pen) == hex { dye(pen, next) }
        strip.useTool()
    }

    /// Brings back the colours of the beginning. The user's own stay.
    func restore(light: Bool) {
        let usual = light ? Ink.lights : Ink.first
        keep(usual + (light ? lights : inks).filter { !usual.contains($0) }, light: light)
    }

    /// The ruler of the system. Fingers move and turn it, and the pen goes along its edge.
    func rule() {
        Steps.log("ruler \(ruled ? "away" : "out")")
        if !ruled { Tally.did("ruler") }
        ruled.toggle()
        strip.useTool()
    }

    func fitWidth() { strip.page?.fitWidth() }
    func zoom(closer: Bool) { strip.page?.zoom(by: closer ? 1.25 : 0.8) }

    func erase(width: Double) {
        eraser = width
        UserDefaults.standard.set(width, forKey: Kit.key("eraser"))
        pick(.eraser)
    }

    func erase(_ kind: Eraser) {
        erases = kind
        Eraser.kind = kind
        pick(.eraser)
    }

    func draw(_ new: Thing.Kind) {
        shape = new
        UserDefaults.standard.set(new.rawValue, forKey: Kit.key("shape"))
        pick(.shape)
    }

    /// The Pencil was squeezed: its menu opens at the tip, or closes.
    func squeeze(at point: CGPoint) {
        guard !still else { return }
        Steps.log("squeezed")
        pasting = nil
        withAnimation(.spring(duration: 0.28, bounce: 0.25)) { squeezed = squeezed == nil ? point : nil }
    }

    /// A finger was held on the page: the same menu, for every Pencil.
    func holdDown(at point: CGPoint, on page: CGPoint) {
        guard !still, !reading, !writing else { return }
        Steps.log("finger held")
        // As it was the last time, until the system has answered.
        pasting = Self.full ? page : nil
        withAnimation(.spring(duration: 0.28, bounce: 0.25)) { squeezed = point }
        Task {
            let some = await Self.canPaste()
            if squeezed == point, some != (pasting != nil) { withAnimation(.spring(duration: 0.28, bounce: 0.25)) { pasting = some ? page : nil } }
        }
    }

    func closeMenu() {
        if squeezed != nil || hanging { withAnimation(.easeOut(duration: 0.16)) { (squeezed, hanging) = (nil, false) } }
    }

    /// A double tap on the Pencil.
    func doubleTap(back: Bool) { if !still { pick(back ? before : tool == .eraser ? writer : .eraser) } }

    func undo() {
        Steps.log("undo")
        strip.undoes?.go(back: true)
    }

    func redo() {
        Steps.log("redo")
        strip.undoes?.go(back: false)
    }

    func undoChanged() {
        let undo = strip.undoes?.canvas.undo, back = undo?.canUndo == true || strip.undoes?.typed == true
        if canUndo != back { canUndo.toggle() }
        if canRedo != (undo?.canRedo ?? false) { canRedo.toggle() }
    }

    // MARK: What the AI points at

    func remarks(_ page: UUID) -> [Remark] { remarks.filter { $0.page == page } }
    /// Who asks before the notebook is open hears of the first ones too.
    var remarksHere: Int { remarks.isEmpty ? 0 : current.map { remarks($0).count } ?? 0 }
    /// The ink of a page, with what was written a moment ago.
    func drawing(_ page: UUID) -> PKDrawing? {
        guard let book, book.pages.contains(page) else { return nil }
        if let view = strip.page, view.id == page { return view.drawing }
        flush()
        return Disk.queue.sync { Disk.drawing(book.id, page) }
    }

    /// Learns how the user writes in this notebook, if that isn't known yet.
    func meet() async { if let store { await OwnHand.shared.meet(self, store, current) } }

    /// Points at these places. What was pointed at on the same pages before goes away.
    func point(_ new: [Remark]) {
        let pages = Set(new.map(\.page))
        set(remarks.filter { !pages.contains($0.page) } + new)
    }
    func remove(_ remark: Remark) { set(remarks.filter { $0.id != remark.id }) }
    func remove(_ some: [Remark]) { set(remarks.filter { one in !some.contains { $0.id == one.id } }) }
    func clearRemarks() { if let current { set(remarks.filter { $0.page != current }) } }

    private func set(_ new: [Remark]) {
        guard let id, new != remarks else { return }
        remarks = new
        Remark.keep(new, id)
        strip.layRemarks()
    }

    /// Whoever writes something else at a place has seen what was said about it.
    private func answered(_ page: UUID, _ drawing: PKDrawing) {
        let here = remarks(page)
        guard !here.isEmpty else { return }
        let ink = Remark.places(drawing), done = here.filter { Remark.ink(ink, in: $0.box) != $0.ink }
        if !done.isEmpty { remove(done) }
    }

    // MARK: Saving

    func changed(_ page: PageView) {
        guard !gone else { return }
        Steps.log("page changed")
        Foresight.shared.wrote(page)
        Remote.shared.used()
        unsaved[page.id] = page
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.7))
            if !Task.isCancelled { self?.save() }
        }
    }

    /// Saves now and waits until it is on the disk.
    func flush() {
        pending?.cancel()
        quiet?.cancel()
        if id != nil { strip.note() }
        save()
        store?.settle()
        Disk.queue.sync {}
    }

    func save() {
        guard let book, !unsaved.isEmpty else { return }
        for (id, page) in unsaved where book.pages.contains(id) {
            let drawing = page.drawing, file = Disk.ink(book.id, id)
            answered(id, drawing)
            Disk.queue.async { [weak self] in
                do {
                    // It is kept as it looks on white.
                    try Disk.write(Ink.fit(drawing, dark: false).dataRepresentation(), to: file)
                } catch {
                    let text = error.localizedDescription
                    Task { @MainActor in self?.trouble = text }
                }
            }
        }
        for id in unsaved.keys { versions[id, default: 0] += 1 }
        unsaved = [:]
        store?.touch(book.id)
        quiet?.cancel()
        quiet = Task { [weak self] in
            // The list of notebooks and iCloud hear of it once nothing was written for a while.
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { self?.store?.settle() }
        }
    }

    // MARK: Asking

    func ask(_ ring: UIBezierPath, around part: CGRect) {
        Steps.log("something circled")
        Tally.did("circle")
        circled = Circled(page: picture(ring: ring), part: closeUp(part), sight: sight(ring: ring))
        let place = strip.page?.place(of: part) ?? .zero
        withAnimation(stands ? Self.glide : Self.slide) {
            if !panel { panelLeft = place.minX > strip.room.width * 0.42 && !overview }
            panel = true
        }
    }

    /// The button with the sign of the AI.
    func togglePanel() {
        Steps.log("answers")
        withAnimation(stands ? Self.glide : Self.slide) {
            if !panel { panelLeft = false }
            panel.toggle()
        }
    }

    /// The button with the pages.
    func toggleOverview() {
        Steps.log("pages view")
        withAnimation(Self.slide) {
            overview.toggle()
            if overview, panel, panelLeft, !stands { panel = false }
        }
    }

    /// A tap on the page puts the answers and the overview away. Returns whether that is what the tap was for.
    @discardableResult func closePanel() -> Bool {
        // Beside the page the answers are in nobody's way.
        guard panel && !stands || overview else { return closed.timeIntervalSinceNow > -0.6 }
        closed = .now
        withAnimation(Self.slide) { (panel, overview) = (panel && stands, false) }
        return true
    }

    /// Puts the answers beside the page or over it.
    func stand(beside: Bool) {
        guard beside != self.beside else { return }
        Steps.log("answers \(beside ? "beside" : "over") the page")
        withAnimation(Self.glide) { self.beside = beside }
    }

    /// The pen has touched down. Where something covers the page, its line is seen as a trace. Returns whether it is.
    func traces(_ touch: UITouch, through: Bool = false) -> Bool {
        guard !reading, !still, tool.writes, touch.type == .pencil || strip.fingers, !covers.isEmpty, let page = strip.page(at: touch.location(in: strip)) else { return false }
        let color = Ink.color(ink(of: tool))
        trace.begin(tool == .marker ? color.withAlphaComponent(0.45) : color, page.wide, over: Array(covers.values), everywhere: through)
        return true
    }

    /// Where the answers are and how large stays that way.
    func keepPanel() {
        UserDefaults.standard.set(panelSize.width, forKey: "panel.width")
        UserDefaults.standard.set(panelSize.height, forKey: "panel.height")
        UserDefaults.standard.set(panelAt.map { NSCoder.string(for: $0) }, forKey: "panel.at")
        UserDefaults.standard.set(panelIn, forKey: "panel.in")
    }

    /// Everything but the pages goes away, or comes back.
    func toggleStill() {
        Steps.log("reading mode \(still ? "off" : "on")")
        if !still { Tally.did("reading") }
        flush()
        withAnimation(.easeInOut(duration: 0.3)) {
            still.toggle()
            (panel, overview, hanging, squeezed) = (false, false, false, nil)
        }
        strip.stillChanged()
    }

    /// The pen has touched the page, or left it.
    func touching(_ on: Bool) {
        pause?.cancel()
        if on {
            if !writing { withAnimation(.easeOut(duration: 0.15)) { writing = true } }
        } else {
            pause = Task {
                try? await Task.sleep(for: .seconds(0.4))
                if !Task.isCancelled { withAnimation(.easeOut(duration: 0.15)) { writing = false } }
            }
        }
    }

    /// What a finger had begun was never meant.
    func wroteNothing() {
        pause?.cancel()
        if writing { withAnimation(.easeOut(duration: 0.15)) { writing = false } }
    }

    private static let slide = Animation.spring(duration: 0.42, bounce: 0.14)
    /// The same as the page has when it makes room.
    static let glide = Animation.smooth(duration: StripView.glide)

    /// The page as the AI sees it. It is drawn beside the main thread, or the answers would halt while they open.
    func picture(ring: UIBezierPath? = nil) -> Task<Data, Never> {
        if reading, let book, book.pages.indices.contains(at) {
            let page = book.pages[at]
            return Task {
                await Studio.ask {
                    let whole = book.area(page), scale = Sight.scale(whole), size = CGSize(width: whole.width * scale, height: whole.height * scale)
                    let picture = Export.picture(book, page, scale: scale)
                    return Self.render(size) { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
                }
            }
        }
        let whole = strip.page?.area(ring?.bounds) ?? CGRect(origin: .zero, size: Paper.size)
        return draw(whole, Sight.scale(whole), ring: ring?.cgPath)
    }

    /// What that picture shows, so that the AI can point at a place in it.
    func sight(ring: UIBezierPath? = nil) -> Sight? {
        guard let current, let book else { return nil }
        let area = reading ? book.area(current) : strip.page?.area(ring?.bounds) ?? CGRect(origin: .zero, size: Paper.size)
        return Sight(page: current, area: area, thousand: [.gemini, .chatgpt].contains(Provider.current))
    }

    private func closeUp(_ part: CGRect) -> Task<Data, Never> { draw(part, min(3, 1500 / max(part.width, part.height)), ring: nil) }

    private func draw(_ part: CGRect, _ scale: CGFloat, ring: CGPath?) -> Task<Data, Never> {
        let page = strip.page, drawing = page?.drawing ?? PKDrawing(), print = page?.printed, size = page?.size ?? Paper.size
        let pictures = page?.pictures ?? [], things = page?.things ?? [], id = id, tone = page?.tone
        return Task {
            await Studio.ask {
                Self.render(CGSize(width: part.width * scale, height: part.height * scale)) { context in
                    context.scaleBy(x: scale, y: scale)
                    context.translateBy(x: -part.minX, y: -part.minY)
                    if let print { Papers.draw(print, filling: size, in: context) }
                    if let id { Picture.draw(pictures, id, in: context) }
                    Thing.draw(things, in: context)
                    Export.lay(drawing, part, scale, on: tone)
                    Thing.cover(things, in: context, lifted: true)
                    guard let ring else { return }
                    context.setStrokeColor(UIColor.systemRed.cgColor)
                    context.setLineWidth(3)
                    context.addPath(ring)
                    context.strokePath()
                }
            }
        }
    }

    /// A part of the page the way it looks, with its squares.
    func screenshot(_ part: CGRect) async -> UIImage {
        let page = strip.page, drawing = page?.drawing ?? PKDrawing(), print = page?.printed, size = page?.size ?? Paper.size
        let pictures = page?.pictures ?? [], things = page?.things ?? [], id = id, tone = page?.tone, dark = dark, board = board, sheet = sheet, tint = tint
        return await Studio.ask {
            let format = UIGraphicsImageRendererFormat()
            format.scale = min(4, 3000 / max(part.width, part.height))
            format.opaque = true
            return UIGraphicsImageRenderer(size: part.size, format: format).image { context in
                (dark ? Tint.dark : .blue).ground.setFill()
                context.fill(CGRect(origin: .zero, size: part.size))
                context.cgContext.translateBy(x: -part.minX, y: -part.minY)
                if let print { Papers.draw(print, filling: size, in: context.cgContext) } else if !board { sheet.draw(size, in: context.cgContext, tint) }
                if let id { Picture.draw(pictures, id, in: context.cgContext) }
                Thing.draw(things, in: context.cgContext, dark: dark)
                Export.lay(drawing, part, format.scale, on: tone, dark: dark)
                Thing.cover(things, in: context.cgContext)
            }
        }
    }

    /// A JPEG on white paper.
    nonisolated static func render(_ size: CGSize, _ draw: (CGContext) -> Void) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            draw(context.cgContext)
        }
    }
}

struct DeskCanvas: UIViewRepresentable {
    let desk: Desk
    func makeUIView(context: Context) -> UIView { desk.strip }
    func updateUIView(_ view: UIView, context: Context) {}
}
