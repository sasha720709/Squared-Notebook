import Observation
import PencilKit
import SwiftUI

/// A4 at 4 points to the millimetre, so a 5 mm square is 20 points.
enum Paper {
    static let size = CGSize(width: 840, height: 1188)
}

enum Tool: String { case pen, eraser, lasso }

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
    /// Three colours for the menu of a squeezed Pencil: the last ones used, each in its place.
    private(set) var quick = UserDefaults.standard.stringArray(forKey: "quick") ?? Array(Ink.all.prefix(3))
    private(set) var eraser = UserDefaults.standard.object(forKey: "eraser") as? Double ?? Eraser.widths[1]
    private(set) var canUndo = false
    private(set) var canRedo = false
    var panel = false
    /// The answers are at the side away from what is asked about.
    private(set) var panelLeft = false
    /// Where the Pencil was squeezed, in the window; its menu is open there.
    private(set) var squeezed: CGPoint?
    /// How large the answers are; without a height, as high as they need to be.
    var panelSize = CGSize(width: UserDefaults.standard.object(forKey: "panel.width") as? Double ?? 364, height: UserDefaults.standard.double(forKey: "panel.height"))
    /// While their corner is being dragged.
    var sizing = false {
        didSet {
            guard !sizing else { return }
            UserDefaults.standard.set(panelSize.width, forKey: "panel.width")
            UserDefaults.standard.set(panelSize.height, forKey: "panel.height")
        }
    }
    /// The colours or the widths are out, below their tool in the header.
    var hanging = false
    /// Where the tools are in the window.
    var places: [Tool: CGRect] = [:]
    var circled: Circled? { didSet { if circled == nil { strip.page?.deselect() } } }
    var trouble: String?

    /// What was cut or copied last.
    @ObservationIgnored static var clip: [PKStroke] = []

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
    @ObservationIgnored private var before = Tool.pen
    @ObservationIgnored private var painted: [String] = []
    @ObservationIgnored private var closed = Date.distantPast

    private var book: Notebook? { id.flatMap { store?[$0] } }

    func open(_ id: UUID, in store: Store, reading: Bool) {
        guard let notebook = store[id] else { return }
        store.inUse.insert(id)
        guard self.id == nil else { return }
        (self.id, self.store, self.reading) = (id, store, reading)
        count = notebook.pages.count
        at = min(max(notebook.open, 0), count - 1)
        strip.open(id, pages: notebook.pages, at: at)
    }

    func close() {
        flush()
        if let id { store?.inUse.remove(id) }
    }

    // MARK: Pages

    /// The strip has come to another page.
    func turned(to index: Int) {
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
        store?.update(book.id) {
            $0.pages.insert(page, at: index)
            $0.changed = .now
        }
        count = book.pages.count + 1
        strip.insert(page, at: index)
    }

    func removePage() {
        flush()
        guard let book, !reading else { return }
        var pages = book.pages
        let gone = pages.remove(at: at), file = Disk.ink(book.id, gone)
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

    func erase(width: Double) {
        eraser = width
        UserDefaults.standard.set(width, forKey: "eraser")
        pick(.eraser)
    }

    /// The Pencil was squeezed: its menu opens at the tip, or closes.
    func squeeze(at point: CGPoint) {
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
        unsaved = [:]
        store?.update(book.id) { $0.changed = .now }
    }

    // MARK: Asking

    func ask(_ ring: UIBezierPath, around part: CGRect) {
        circled = Circled(page: picture(ring: ring), part: closeUp(part))
        let place = strip.page?.place(of: part) ?? .zero
        withAnimation(Self.slide) {
            if !panel { panelLeft = place.minX > strip.bounds.width * 0.42 }
            panel = true
        }
    }

    /// The button with the sparkles.
    func togglePanel() {
        withAnimation(Self.slide) {
            if !panel { panelLeft = false }
            panel.toggle()
        }
    }

    /// A tap on the page puts the answers away. Returns whether that is what the tap was for.
    @discardableResult func closePanel() -> Bool {
        guard panel else { return closed.timeIntervalSinceNow > -0.6 }
        closed = .now
        withAnimation(Self.slide) { panel = false }
        return true
    }

    private static let slide = Animation.spring(duration: 0.42, bounce: 0.14)

    /// The page as Claude sees it.
    func picture(ring: UIBezierPath? = nil) -> Data {
        let scale = 1.6, whole = CGRect(origin: .zero, size: Paper.size)
        let ink = (strip.page?.drawing ?? PKDrawing()).image(from: whole, scale: scale)
        return Self.render(CGSize(width: whole.width * scale, height: whole.height * scale)) { context in
            context.scaleBy(x: scale, y: scale)
            ink.draw(in: whole)
            guard let ring else { return }
            UIColor.systemRed.setStroke()
            ring.lineWidth = 3
            ring.stroke()
        }
    }

    private func closeUp(_ part: CGRect) -> Data {
        let scale = min(3, 1500 / max(part.width, part.height))
        let ink = (strip.page?.drawing ?? PKDrawing()).image(from: part, scale: scale)
        let size = CGSize(width: part.width * scale, height: part.height * scale)
        return Self.render(size) { _ in ink.draw(in: CGRect(origin: .zero, size: size)) }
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
    func makeUIView(context: Context) -> StripView { desk.strip }
    func updateUIView(_ view: StripView, context: Context) {}
}
