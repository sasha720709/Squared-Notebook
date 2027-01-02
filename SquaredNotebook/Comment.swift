import SwiftUI
import UIKit

/// Who wrote a comment and when. Its words are those of the note it belongs to: versions that don't know comments show
/// a small note there, and keep it.
struct Comment: Codable, Hashable {
    enum Author: String { case me, teacher, ai }

    /// As text, so that an author of a later version doesn't make the notebook unreadable.
    var by: String
    var date: Date
    /// It is about all of it, and points at nothing.
    var whole: Bool?

    init(by: Author, date: Date = .now, whole: Bool = false) { (self.by, self.date, self.whole) = (by.rawValue, date, whole ? true : nil) }

    var teacher: Bool { by == Author.teacher.rawValue }
    private var ai: Bool { by == Author.ai.rawValue }
    var name: String { teacher ? String(localized: "Teacher") : ai ? String(localized: "AI") : String(localized: "You") }
    var symbol: String { teacher ? "graduationcap" : ai ? "sparkle" : "text.alignleft" }
    /// For an AI.
    var writer: String { teacher ? "The teacher" : ai ? "You, the AI" : "The user" }

    /// "Today", or the date.
    var day: String {
        let format = DateFormatter()
        (format.dateStyle, format.timeStyle, format.doesRelativeDateFormatting) = (.medium, .none, true)
        return format.string(from: date)
    }

    /// One that comes from outside.
    struct New {
        /// Whoever brings it again with the same one doesn't lay it there twice.
        var id = UUID()
        var words: String
        var date = Date.now
        /// Where it points. Without one it is about all of it, and stands at the top of the first page.
        var place: (page: UUID, at: CGPoint)?
    }

    /// Lays comments on the pages of a notebook, open or not. On an open page one undo takes back all of that page.
    @MainActor static func add(_ new: [New], by author: Author, to notebook: UUID, in store: Store) {
        let desk = Desk.opened.first { $0.notebook == notebook && !$0.reading }
        // Somebody may be writing words there just now. They are put down first, or what is laid there would take their place.
        for page in Set(new.compactMap(\.place?.page) + (store[notebook]?.pages.prefix(1) ?? [])) { desk?.strip.view(page)?.letGo() }
        guard let book = store[notebook], let first = book.pages.first else { return }
        var all: [UUID: [Thing]] = [:]
        for one in new {
            let page = one.place?.page ?? first
            guard book.pages.contains(page) else { continue }
            var here = all[page] ?? book.things(page)
            guard !here.contains(where: { $0.id == one.id }) else { continue }
            // Beside the buttons that lie over the corner of the page.
            var tip = Thing.tip(one.place?.at ?? CGPoint(x: 130, y: 50), on: book.size(page))
            while tip.x < book.size(page).width - 2 * Thing.pin, here.contains(where: { $0.comment != nil && hypot($0.tip.x - tip.x, $0.tip.y - tip.y) < Thing.pin * 0.7 }) { tip.x += Thing.pin + 4 }
            var thing = Thing(Comment(by: author, date: one.date, whole: one.place == nil), one.words, at: tip)
            thing.id = one.id
            here.append(thing)
            all[page] = here
        }
        for (page, things) in all {
            if let desk { desk.lay(things, on: page) } else {
                store.update(notebook) {
                    $0.things = ($0.things ?? [:]).merging([page.uuidString: things]) { $1 }
                    $0.changed = .now
                }
            }
        }
    }
}

extension Thing {
    /// How large the sign of a comment is.
    static let pin = 30.0

    init(_ comment: Comment, _ words: String, at tip: CGPoint, size: Double = pin) {
        self.init(.note, from: CGPoint(x: tip.x, y: tip.y - size), to: CGPoint(x: tip.x + size, y: tip.y), color: Ink.lights[0])
        (self.comment, self.words) = (comment, words)
    }

    /// What it points at.
    var tip: CGPoint { CGPoint(x: box.minX, y: box.maxY) }

    /// All of the sign stays on the page.
    static func tip(_ point: CGPoint, on page: CGSize) -> CGPoint {
        CGPoint(x: min(max(point.x, 4), page.width - pin - 4), y: min(max(point.y, pin + 4), page.height - 4))
    }
}

extension Notebook {
    /// What the comments on a page say, for an AI: no picture shows them. Empty if there are none.
    func comments(_ page: UUID) -> String {
        let size = size(page)
        let all = things(page).compactMap { one -> String? in
            guard let comment = one.comment, !one.words.isEmpty else { return nil }
            let place = isBoard || comment.whole == true ? "" : ", \(Int(one.tip.x / size.width * 100)) % from the left and \(Int(one.tip.y / size.height * 100)) % from the top"
            return "- \(comment.writer)\(place): \(one.words)"
        }
        return all.isEmpty ? "" : "Comments on this page, which its picture doesn't show:\n" + all.joined(separator: "\n")
    }
}

/// The sign of a comment: a small round one, whose corner points at the place. It is as large at every zoom, or nearly.
final class PinView: UIView {
    private let back = CAShapeLayer(), sign = UIImageView()
    private let open: () -> Void
    private var tip = CGPoint.zero

    init(open: @escaping () -> Void) {
        self.open = open
        super.init(frame: .zero)
        bounds = CGRect(x: 0, y: 0, width: Thing.pin, height: Thing.pin)
        layer.anchorPoint = CGPoint(x: 0, y: 1)
        back.lineWidth = 1.3
        (back.shadowColor, back.shadowOpacity, back.shadowRadius, back.shadowOffset) = (UIColor.black.cgColor, 0.16, 3, CGSize(width: 0, height: 1.5))
        layer.addSublayer(back)
        sign.contentMode = .scaleAspectFit
        addSubview(sign)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "comment"
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    override func accessibilityActivate() -> Bool {
        open()
        return true
    }

    func show(_ thing: Thing, dark: Bool) {
        guard let comment = thing.comment else { return }
        let ink = UIColor(white: dark ? 0.94 : 0.13, alpha: 1), round = bounds.insetBy(dx: 1, dy: 1), half = round.width / 2
        let corners: UIRectCorner = comment.whole == true ? .allCorners : [.topLeft, .topRight, .bottomRight]
        let path = UIBezierPath(roundedRect: round, byRoundingCorners: corners, cornerRadii: CGSize(width: half, height: half)).cgPath
        (back.path, back.shadowPath) = (path, path)
        (back.fillColor, back.strokeColor) = (UIColor(white: dark ? 0.23 : 1, alpha: 1).cgColor, ink.cgColor)
        sign.image = UIImage(systemName: comment.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .semibold))
        sign.tintColor = ink
        sign.frame = bounds.insetBy(dx: comment.teacher ? 6 : 9, dy: comment.teacher ? 6 : 9)
        accessibilityLabel = "\(comment.name): \(thing.words)"
        tip = thing.tip
    }

    /// How much of the page a point of it takes.
    static func part(_ zoom: Double) -> Double { min(max(zoom, 0.85), 1.3) / max(zoom, 0.01) }

    /// - Parameter shift: how far it has been carried.
    func lay(_ zoom: Double, shift: CGPoint = .zero) {
        let part = Self.part(zoom)
        center = CGPoint(x: tip.x + shift.x, y: tip.y + shift.y)
        transform = CGAffineTransform(scaleX: part, y: part)
    }
}

/// What a comment says, beside its sign.
struct CommentCard: View {
    enum Way { case new, mine, teacher, read }
    let comment: Comment
    let way: Way
    @State var words: String
    let told: (String) -> Void
    /// Takes the comment off the page.
    let remove: () -> Void
    let close: () -> Void
    @FocusState private var writes: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 0) {
                Text(comment.name).fontWeight(.semibold)
                Text(comment.day).foregroundStyle(.secondary).padding(.leading, 7)
                Spacer(minLength: 16)
                switch way {
                case .new: button("checkmark", "Done", close)
                case .mine: button("trash", "Delete", remove)
                case .teacher: button("checkmark", "Done", remove)
                case .read: EmptyView()
                }
                if way != .new { button("xmark", "Close", close) }
            }
            .font(.subheadline).lineLimit(1)
            .padding(.trailing, -10)
            Group {
                if way == .new || way == .mine {
                    TextField("Write a comment", text: $words, axis: .vertical).lineLimit(1...9).focused($writes)
                } else {
                    ViewThatFits(in: .vertical) {
                        text
                        ScrollView { text }
                    }
                    .frame(maxHeight: 260)
                }
            }
            .font(.body)
            .multilineTextAlignment(.leading)
            .environment(\.layoutDirection, words.unicodeScalars.first(where: \.properties.isAlphabetic).map(Letters.backwards).map { $0 ? .rightToLeft : .leftToRight } ?? (Tongue.backwards ? .rightToLeft : .leftToRight))
        }
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 16)
        .frame(width: 290)
        .onChange(of: words) { told(words) }
        .onAppear { writes = way == .new }
    }

    private var text: some View { Text(verbatim: words).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }

    private func button(_ symbol: String, _ name: LocalizedStringKey, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).frame(width: 40, height: 40).contentShape(Rectangle()) }
            .buttonStyle(Springy(depth: 0.82)).foregroundStyle(.primary).accessibilityLabel(name)
    }
}

/// Shows that card, and hands over what was written once it goes, or the app does.
final class CommentWindow: UIHostingController<AnyView>, UIPopoverPresentationControllerDelegate {
    private var words: String
    private let save: (String) -> Void

    init(_ thing: Thing, _ comment: Comment, _ way: CommentCard.Way, save: @escaping (String) -> Void, remove: @escaping () -> Void) {
        (words, self.save) = (thing.words, save)
        super.init(rootView: AnyView(EmptyView()))
        rootView = AnyView(CommentCard(comment: comment, way: way, words: thing.words, told: { [weak self] in self?.words = $0 }, remove: { [weak self] in
            remove()
            self?.dismiss(animated: true)
        }, close: { [weak self] in self?.dismiss(animated: true) }))
        sizingOptions = .preferredContentSize
        modalPresentationStyle = .popover
        popoverPresentationController?.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(leaves), name: UIApplication.willResignActiveNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    @objc private func leaves() { save(words) }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        save(words)
    }

    /// Beside its sign on an iPhone too.
    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle { .none }
}
