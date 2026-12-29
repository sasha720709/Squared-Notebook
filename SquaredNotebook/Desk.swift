import Observation
import PencilKit
import SwiftUI

/// A4 at 4 points to the millimetre, so a 5 mm square is 20 points.
enum Paper {
    static let size = CGSize(width: 840, height: 1188)
    /// A printed page is as wide as the others, and as high as it has to be.
    static func size(_ print: Print?) -> CGSize { print.map { CGSize(width: size.width, height: (size.width * $0.tall).rounded()) } ?? size }
}

enum Tool: String { case pen, marker, eraser, lasso }

/// What a question is about.
struct Circled {
    /// The whole page, with the circle in red.
    let page: Data
    /// The circled part from close by; nil when it is the whole page.
    let part: Data?
}

/// The open notebook: its pages, the tool in hand, saving, and what is asked about.
@MainActor @Observable
final class Desk {
    private(set) var at = 0
    private(set) var count = 1
    private(set) var tool = UserDefaults.standard.string(forKey: "tool").flatMap(Tool.init) ?? .pen
    private(set) var color = UserDefaults.standard.string(forKey: "color") ?? Ink.all[0]
    private(set) var light = UserDefaults.standard.string(forKey: "light") ?? Ink.lights[0]
    /// Whether the lasso is drawn freely, or as a rectangle.
    private(set) var free = UserDefaults.standard.bool(forKey: "lasso.free")
    /// The page has been changed since the notebook was opened.
    private(set) var turns = false
    /// The overview of the pages is open.
    private(set) var overview = false
    /// Counts how often a page was saved, for its small picture.
    private(set) var versions: [UUID: Int] = [:]
    /// Three colours for the menu of a squeezed Pencil: the last ones used, each in its place.
    private(set) var quick = UserDefaults.standard.stringArray(forKey: "quick") ?? Array(Ink.all.prefix(3))
    private(set) var eraser = UserDefaults.standard.object(forKey: "eraser") as? Double ?? Eraser.widths[1]
    private(set) var canUndo = false
    private(set) var canRedo = false
    var panel = false
    /// The answers are at the side away from what is asked about, until they are moved.
    private(set) var panelLeft = false
    /// Where the answers were moved to: their upper left corner.
    var panelAt = UserDefaults.standard.string(forKey: "panel.at").map { NSCoder.cgPoint(for: $0) }
    /// Only the page is there, to be read. A tap ends it.
    private(set) var still = false
    /// Something is being written, or was a moment ago.
    private(set) var writing = false
    /// Where the Pencil was squeezed, in the window; its menu is open there.
    private(set) var squeezed: CGPoint?
    /// How large the answers are; without a height, as high as they need to be.
    var panelSize = CGSize(width: UserDefaults.standard.object(forKey: "panel.width") as? Double ?? 364, height: UserDefaults.standard.double(forKey: "panel.height"))
    /// The colours or the widths are out, below their tool in the header.
    var hanging = false
    /// The width of the pen is being set.
    var tuning = false
    /// Where the tools are in the window.
    var places: [Tool: CGRect] = [:]
    var circled: Circled? { didSet { if circled == nil { strip.page?.deselect() } } }
    var trouble: String?
    /// Slides are being turned into pages.
    private(set) var preparing = false

    /// What was cut or copied last.
    @ObservationIgnored static var clip: [PKStroke] = []

    @ObservationIgnored lazy var strip: StripView = {
        let strip = StripView()
        strip.desk = self
        return strip
    }()
    /// The pages on an iPhone, where they are only read.
    @ObservationIgnored lazy var scroll: Scroll = {
        let scroll = Scroll()
        scroll.desk = self
        return scroll
    }()
    @ObservationIgnored private(set) var reading = false
    @ObservationIgnored private var id: UUID?
    @ObservationIgnored private weak var store: Store?
    @ObservationIgnored private var unsaved: [UUID: PageView] = [:]
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var before = Tool.pen
    @ObservationIgnored private var painted: [String] = []
    @ObservationIgnored private var closed = Date.distantPast
    @ObservationIgnored private var pause: Task<Void, Never>?

    private var book: Notebook? { id.flatMap { store?[$0] } }

    func open(_ id: UUID, in store: Store, reading: Bool) {
        guard let notebook = store[id] else { return }
        store.inUse.insert(id)
        guard self.id == nil else { return }
        (self.id, self.store, self.reading) = (id, store, reading)
        count = notebook.pages.count
        at = min(max(notebook.open, 0), count - 1)
        if reading { scroll.open(notebook, at: at) } else { strip.open(id, pages: notebook.pages, at: at) }
        store.update(id, quietly: true) { $0.seen = .now }
    }

    func close() {
        flush()
        if let id { store?.inUse.remove(id) }
    }

    // MARK: Pages

    /// The strip has come to another page.
    func turned(to index: Int) {
        turns = true
        at = index
        circled = nil
        undoChanged()
    }

    /// The strip has come to rest.
    func rested() {
        if let id { store?.update(id, quietly: true) { $0.open = at } }
    }

    enum Spot { case before, after, last }

    /// A new page beside the open one, or at the end.
    func addPage(_ spot: Spot) {
        guard let book, !reading else { return }
        let page = UUID(), index = switch spot {
        case .before: at
        case .after: at + 1
        case .last: book.pages.count
        }
        turns = true
        store?.update(book.id) {
            $0.pages.insert(page, at: index)
            $0.changed = .now
        }
        count = book.pages.count + 1
        strip.insert(page, at: index)
    }

    /// The pages of a PDF or of slides, behind the open one.
    func addPages(_ url: URL) async throws {
        guard let id, !reading else { return }
        preparing = Papers.slides(url)
        defer { preparing = false }
        let new = try await Papers.take(url, into: id)
        flush()
        guard let book else { return }
        store?.update(book.id) { book in
            book.pages.insert(contentsOf: new.map(\.page), at: at + 1)
            book.prints = (book.prints ?? [:]).merging(new.map { ($0.page.uuidString, $0.print) }) { $1 }
            book.changed = .now
        }
        count = book.pages.count + new.count
        strip.arrange(self.book?.pages ?? [], at: at + 1)
        turned(to: at + 1)
        rested()
    }

    func print(_ page: UUID) -> Print? { book?.print(page) }

    func clearPage() { strip.page?.wipe() }
    /// Nothing would be lost with the open page.
    var blank: Bool { strip.page.map { $0.drawing.strokes.isEmpty && $0.printed == nil } ?? false }

    func go(to index: Int) {
        if reading { return scroll.go(to: index) }
        guard index != at else { return }
        strip.go(to: index)
    }

    /// Puts the pages in another order. The open one stays open.
    func order(_ pages: [UUID]) {
        guard let book, !reading, pages != book.pages, Set(pages) == Set(book.pages) else { return }
        flush()
        at = pages.firstIndex(of: book.pages[at]) ?? 0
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

    func removePage() {
        flush()
        guard let book, !reading else { return }
        var pages = book.pages
        let gone = pages.remove(at: at), file = Disk.ink(book.id, gone)
        versions[gone] = nil
        if pages.isEmpty {
            pages = [UUID()]
            strip.open(book.id, pages: pages, at: 0)
            turned(to: 0)
        } else {
            strip.remove(gone)
        }
        count = pages.count
        store?.update(book.id) {
            $0.pages = pages
            $0.open = at
            $0.marks?.removeAll { $0 == gone }
            $0.prints?[gone.uuidString] = nil
            $0.changed = .now
        }
        Disk.queue.async { try? FileManager.default.removeItem(at: file) }
    }

    // MARK: Tools

    func pick(_ new: Tool) {
        if new != tool {
            before = tool
            hanging = false
        }
        tool = new
        UserDefaults.standard.set(new.rawValue, forKey: "tool")
        strip.useTool()
    }

    func lasso(free: Bool) {
        self.free = free
        UserDefaults.standard.set(free, forKey: "lasso.free")
        pick(.lasso)
    }

    func paint(_ new: String) {
        color = new
        UserDefaults.standard.set(new, forKey: "color")
        painted.removeAll { $0 == new }
        painted.append(new)
        if !quick.contains(new) {
            // It takes the place of the one that wasn't used for longest.
            let oldest = quick.indices.min { (painted.lastIndex(of: quick[$0]) ?? -1) < (painted.lastIndex(of: quick[$1]) ?? -1) }!
            quick[oldest] = new
            UserDefaults.standard.set(quick, forKey: "quick")
        }
        pick(.pen)
    }

    /// The colour of the highlighter.
    func highlight(_ new: String) {
        light = new
        UserDefaults.standard.set(new, forKey: "light")
        pick(.marker)
    }

    func erase(width: Double) {
        eraser = width
        UserDefaults.standard.set(width, forKey: "eraser")
        pick(.eraser)
    }

    /// The Pencil was squeezed: its menu opens at the tip, or closes.
    func squeeze(at point: CGPoint) {
        guard !still else { return }
        withAnimation(.spring(duration: 0.28, bounce: 0.25)) { squeezed = squeezed == nil ? point : nil }
    }

    func closeMenu() {
        if squeezed != nil || hanging { withAnimation(.easeOut(duration: 0.16)) { (squeezed, hanging) = (nil, false) } }
    }

    /// A double tap on the Pencil.
    func doubleTap(back: Bool) { pick(back ? before : tool == .eraser ? .pen : .eraser) }

    func undo() { strip.page?.canvas.undo.undo() }
    func redo() { strip.page?.canvas.undo.redo() }

    func undoChanged() {
        let undo = strip.page?.canvas.undo
        if canUndo != (undo?.canUndo ?? false) { canUndo.toggle() }
        if canRedo != (undo?.canRedo ?? false) { canRedo.toggle() }
    }

    // MARK: Saving

    func changed(_ page: PageView) {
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
        save()
        Disk.queue.sync {}
    }

    func save() {
        guard let book, !unsaved.isEmpty else { return }
        for (id, page) in unsaved {
            let drawing = page.drawing, file = Disk.ink(book.id, id)
            Disk.queue.async { [weak self] in
                do {
                    try Disk.write(drawing.dataRepresentation(), to: file)
                } catch {
                    let text = error.localizedDescription
                    Task { @MainActor in self?.trouble = text }
                }
            }
        }
        for id in unsaved.keys { versions[id, default: 0] += 1 }
        unsaved = [:]
        store?.update(book.id) { $0.changed = .now }
    }

    // MARK: Asking

    func ask(_ ring: UIBezierPath, around part: CGRect) {
        circled = Circled(page: picture(ring: ring), part: closeUp(part))
        let place = strip.page?.place(of: part) ?? .zero
        withAnimation(Self.slide) {
            if !panel { panelLeft = place.minX > strip.bounds.width * 0.42 && !overview }
            panel = true
        }
    }

    /// The button with Claude's sign.
    func togglePanel() {
        withAnimation(Self.slide) {
            if !panel { panelLeft = false }
            panel.toggle()
        }
    }

    /// The button with the pages.
    func toggleOverview() {
        withAnimation(Self.slide) {
            overview.toggle()
            if overview, panel, panelLeft { panel = false }
        }
    }

    /// A tap on the page puts the answers and the overview away. Returns whether that is what the tap was for.
    @discardableResult func closePanel() -> Bool {
        guard panel || overview else { return closed.timeIntervalSinceNow > -0.6 }
        closed = .now
        withAnimation(Self.slide) { (panel, overview) = (false, false) }
        return true
    }

    /// Where the answers are and how large stays that way.
    func keepPanel() {
        UserDefaults.standard.set(panelSize.width, forKey: "panel.width")
        UserDefaults.standard.set(panelSize.height, forKey: "panel.height")
        UserDefaults.standard.set(panelAt.map { NSCoder.string(for: $0) }, forKey: "panel.at")
    }

    /// Everything but the page goes away, or comes back.
    func toggleStill() {
        flush()
        withAnimation(.easeInOut(duration: 0.3)) {
            still.toggle()
            (panel, overview, hanging, squeezed) = (false, false, false, nil)
        }
        if reading { UIView.animate(withDuration: 0.3) { self.scroll.headChanged() } } else { strip.stillChanged() }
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

    private static let slide = Animation.spring(duration: 0.42, bounce: 0.14)

    /// The page as Claude sees it.
    func picture(ring: UIBezierPath? = nil) -> Data {
        if reading, let book, book.pages.indices.contains(at) {
            let whole = Paper.size(book.print(book.pages[at])), scale = min(1.6, 2300 / whole.height), size = CGSize(width: whole.width * scale, height: whole.height * scale)
            let picture = Export.picture(book, book.pages[at], scale: scale)
            return Self.render(size) { _ in picture.draw(in: CGRect(origin: .zero, size: size)) }
        }
        let page = strip.page, whole = CGRect(origin: .zero, size: page?.size ?? Paper.size), scale = min(1.6, 2300 / whole.height)
        let ink = (page?.drawing ?? PKDrawing()).image(from: whole, scale: scale)
        return Self.render(CGSize(width: whole.width * scale, height: whole.height * scale)) { context in
            context.scaleBy(x: scale, y: scale)
            if let print = page?.printed { Papers.draw(print, filling: whole.size, in: context) }
            ink.draw(in: whole)
            guard let ring else { return }
            UIColor.systemRed.setStroke()
            ring.lineWidth = 3
            ring.stroke()
        }
    }

    private func closeUp(_ part: CGRect) -> Data {
        let scale = min(3, 1500 / max(part.width, part.height))
        let page = strip.page, ink = (page?.drawing ?? PKDrawing()).image(from: part, scale: scale)
        return Self.render(CGSize(width: part.width * scale, height: part.height * scale)) { context in
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -part.minX, y: -part.minY)
            if let page, let print = page.printed { Papers.draw(print, filling: page.size, in: context) }
            ink.draw(in: part)
        }
    }

    /// A part of the page the way it looks, with its squares.
    func screenshot(_ part: CGRect) -> UIImage {
        let page = strip.page, format = UIGraphicsImageRendererFormat()
        format.scale = min(4, 3000 / max(part.width, part.height))
        format.opaque = true
        let ink = (page?.drawing ?? PKDrawing()).image(from: part, scale: format.scale)
        return UIGraphicsImageRenderer(size: part.size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: part.size))
            context.cgContext.translateBy(x: -part.minX, y: -part.minY)
            if let page, let print = page.printed { Papers.draw(print, filling: page.size, in: context.cgContext) } else { Export.squares(page?.size ?? Paper.size, in: context.cgContext) }
            ink.draw(in: part)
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
    func makeUIView(context: Context) -> UIView { Cloud.reads ? desk.scroll : desk.strip }
    func updateUIView(_ view: UIView, context: Context) {}
}
