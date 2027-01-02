import SwiftUI
import UIKit

/// A typed note on an iPhone. Its first line is its name, as long as nobody has chosen another one.
struct NoteView: View {
    let id: UUID
    /// Where a new one comes to lie.
    let folder: UUID?
    @Binding var path: [Route]
    /// Shows its pages, for what was written beside the words by hand.
    var pages: (() -> Void)?
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    @State private var pad = NotePad()
    /// What of it is kept already.
    @State private var kept: String?
    /// How the store has it since then: a space at the end of the name is gone there.
    @State private var stored: String?
    @State private var saving: Task<Void, Never>?
    @State private var more = false

    var body: some View {
        VStack(spacing: 0) {
            NoteField(pad: pad).accessibilityIdentifier("note")
            if pad.typing { tools.transition(.opacity) }
        }
        .overlay(alignment: .top) { header }
        .background(Color.desk.ignoresSafeArea())
        .background { SwipesBack().accessibilityHidden(true) }
        .navigationTitle(store[id]?.name ?? "").navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .onAppear(perform: begin)
        .onDisappear(perform: end)
        .onChange(of: pad.text) { later() }
        .onChange(of: phase) { if phase != .active { save() } }
        // The AI or Claude may have changed it meanwhile. What is being typed wins.
        .onChange(of: store[id].map(Self.whole)) { _, new in
            guard let new, new != stored, pad.text == kept else { return }
            (kept, stored) = (new, new)
            pad.show(new)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button("Back", systemImage: "chevron.backward") { if !path.isEmpty { path.removeLast() } }
                .modifier(Top())
            Spacer(minLength: 0)
            if more, let pages {
                Button("Pages", systemImage: "book.closed") {
                    save()
                    pages()
                }
                .modifier(Top())
            }
            ShareLink(item: pad.text) { Label("Share", systemImage: "square.and.arrow.up") }
                .modifier(Top()).disabled(pad.empty).opacity(pad.empty ? 0.4 : 1)
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
        .background(alignment: .top) {
            LinearGradient(stops: [.init(color: .desk, location: 0), .init(color: .desk.opacity(0.92), location: 0.6), .init(color: .desk.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top).allowsHitTesting(false)
        }
    }

    private struct Top: ViewModifier {
        func body(content: Content) -> some View {
            content.labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(Round())
                .modifier(Glass(shape: Circle(), lively: true)).modifier(Near.round)
        }
    }

    /// Above the keyboard.
    private var tools: some View {
        VStack(spacing: 10) {
            if pad.empty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(NoteStart.allCases) { start in
                            Button(start.name) { pad.begin(start) }
                                .font(.subheadline.weight(.medium)).foregroundStyle(Color.sign).buttonStyle(.plain)
                                .padding(.horizontal, 15).frame(height: 38)
                                .modifier(Glass(shape: Capsule()))
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 2)
                }
            }
            HStack(spacing: 4) {
                Button("Checklist", systemImage: "checklist") { pad.mark(Note.open) }
                Button("List", systemImage: "list.bullet") { pad.mark(Note.dot) }
                Spacer(minLength: 0)
                Button("Hide keyboard", systemImage: "keyboard.chevron.compact.down") { pad.rest() }
            }
            .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).buttonStyle(Reach(high: 44))
            .padding(.horizontal, 8)
            .modifier(Glass(shape: Capsule()))
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
    }

    // MARK: Keeping it

    /// The name, and below it what was typed. Without a name of its own, it begins with what stands for it.
    private static func whole(_ book: Notebook) -> String {
        let words = book.typed
        return book.quick == true ? words : book.name + "\n" + words
    }

    private func begin() {
        store.writing.insert(id)
        guard let book = store[id] else {
            kept = ""
            return pad.write()
        }
        store.update(id, quietly: true) { $0.seen = .now }
        let text = Self.whole(book)
        (kept, stored) = (text, text)
        pad.show(text)
        // Looking for ink means looking at the disk.
        Task {
            let typed = book.pages.contains { !book.pictures($0).isEmpty || book.print($0) != nil || book.things($0).contains { one in !book.pages.contains(one.id) } }
            more = await Task.detached { typed || book.pages.contains { !Disk.bare(book.id, $0) } }.value
        }
    }

    private func later() {
        guard pad.text != kept else { return }
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .seconds(0.8))
            if !Task.isCancelled { save() }
        }
    }

    private func save() {
        saving?.cancel()
        let text = pad.text
        guard text != kept else { return }
        if store[id] == nil {
            // Nothing is made for a page on which nobody has written. One that was deleted meanwhile stays so.
            guard kept == "", !Note.empty(text) else { return }
            _ = store.add(Note.name(text), in: store.folder(folder)?.id, id: id, wide: false)
            store.update(id, quietly: true) { $0.quick = true }
        }
        kept = text
        store.update(id) { book in
            var words = text
            if book.quick != true {
                let parts = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false), name = Note.plain(parts[0])
                words = parts.count > 1 ? String(parts[1]) : ""
                // Without its name it goes by its first line again.
                if name.isEmpty { book.quick = true } else if book.name != name { book.name = name }
            }
            if book.quick == true { book.name = Note.name(words) }
            if words != book.typed { book.type(words) { Disk.bare(id, $0) } }
            book.changed = .now
        }
        stored = store[id].map(Self.whole)
    }

    private func end() {
        save()
        store.writing.remove(id)
        guard let book = store[id] else { return }
        // Everything was taken out of it again.
        let bare = book.pages.allSatisfy { Disk.bare(book.id, $0) }
        if !more, bare, Note.empty(pad.text) {
            store.delete(.notebook(id))
            return
        }
        // While it was open, other devices had to wait.
        store.changed()
        let all = store, note = id
        Task { await Organizer.name(note: note, all) }
    }
}

/// What a new note can begin with.
enum NoteStart: String, CaseIterable, Identifiable {
    case checklist, meeting, lecture, daily
    var id: String { rawValue }

    var name: String {
        switch self {
        case .checklist: String(localized: "Checklist")
        case .meeting: String(localized: "Meeting")
        case .lecture: String(localized: "Lecture")
        case .daily: String(localized: "Day")
        }
    }

    /// What is there, and behind how much of it one goes on writing.
    var words: (before: String, after: String) {
        let date = Date.now.formatted(.dateTime.day().month(.wide)), title = "\(name), \(date)\n"
        func part(_ name: String, _ mark: String) -> String { "\n\(name)\n\(mark)" }
        let next = String(localized: "To do"), topics = String(localized: "Topics"), questions = String(localized: "Questions"), notes = String(localized: "Notes")
        return switch self {
        case .checklist: (Note.open, "")
        case .meeting: (title + part(topics, Note.dot), "\n" + part(next, Note.open))
        case .lecture: (title + part(topics, Note.dot), "\n" + part(questions, Note.dot) + "\n" + part(next, Note.open))
        case .daily: (title + part(next, Note.open), "\n" + part(notes, Note.dot))
        }
    }
}

/// What the note and its buttons say to the field.
@MainActor @Observable
final class NotePad {
    fileprivate(set) var text = ""
    fileprivate(set) var typing = false
    var empty: Bool { Note.empty(text) }
    @ObservationIgnored fileprivate weak var field: NoteField.Field?
    /// What to show once the field is there, and whether to write in it at once.
    @ObservationIgnored fileprivate var first: String?
    @ObservationIgnored fileprivate var writes = false

    func show(_ new: String) {
        text = new
        if let field { field.show(new) } else { first = new }
    }

    /// The keyboard comes by itself.
    func write() { if let field, field.window != nil { field.becomeFirstResponder() } else { writes = true } }
    func rest() { field?.resignFirstResponder() }
    func mark(_ mark: String) { field?.mark(mark) }

    func begin(_ start: NoteStart) {
        let (before, after) = start.words
        field?.lay(before, after)
    }
}

struct NoteField: UIViewRepresentable {
    let pad: NotePad
    /// So that it hears when the letters of the system get larger.
    @Environment(\.dynamicTypeSize) private var size

    func makeUIView(context: Context) -> Field { Field(pad) }
    func updateUIView(_ field: Field, context: Context) { if field.size != size { (field.size, field.looks) = (size, NoteLooks()) } }

    final class Field: UITextView, UITextViewDelegate, UIGestureRecognizerDelegate {
        private let pad: NotePad
        fileprivate var size: DynamicTypeSize?
        fileprivate var looks = NoteLooks() { didSet { dress(all: true) } }
        private let tap = UITapGestureRecognizer()
        /// More than a letter is changing, so more than its line has to look anew.
        private var much = false

        init(_ pad: NotePad) {
            self.pad = pad
            let storage = NSTextStorage(), manager = NSLayoutManager(), room = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
            room.widthTracksTextView = true
            manager.addTextContainer(room)
            storage.addLayoutManager(manager)
            super.init(frame: .zero, textContainer: room)
            pad.field = self
            delegate = self
            (backgroundColor, tintColor, alwaysBounceVertical, keyboardDismissMode) = (.clear, UIColor(Color.vivid), true, .interactive)
            textContainerInset = UIEdgeInsets(top: 70, left: 19, bottom: 90, right: 19)
            verticalScrollIndicatorInsets.top = 60
            allowsEditingTextAttributes = false
            tap.addTarget(self, action: #selector(ticked))
            tap.delegate = self
            addGestureRecognizer(tap)
            if let first = pad.first { show(first) } else { dress(all: true) }
            pad.first = nil
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, pad.writes else { return }
            pad.writes = false
            // It slides in together with the page.
            Task { [weak self] in self?.becomeFirstResponder() }
        }

        func show(_ new: String) {
            let spot = selectedRange
            text = new
            dress(all: true)
            selectedRange = NSRange(location: min(spot.location, (new as NSString).length), length: 0)
        }

        // MARK: How it looks

        private var whole: NSString { textStorage.string as NSString }

        /// The name large, and what is done lighter. While a word is still being put together, such as in Japanese, it
        /// is left alone.
        private func dress(all: Bool = false) {
            guard markedTextRange == nil else { return }
            let words = whole, first = words.lineRange(for: NSRange(location: 0, length: 0))
            var range = all ? NSRange(location: 0, length: words.length) : words.lineRange(for: selectedRange)
            if !all, range.location > 0 {
                // Return was pressed: the line before it has changed too.
                range = NSUnionRange(range, words.lineRange(for: NSRange(location: range.location - 1, length: 0)))
            }
            textStorage.beginEditing()
            var at = range.location
            while at < NSMaxRange(range) {
                let line = words.lineRange(for: NSRange(location: at, length: 0))
                textStorage.setAttributes(looks.of(words.substring(with: line), title: line.location == first.location), range: line)
                at = max(NSMaxRange(line), at + 1)
            }
            textStorage.endEditing()
            let here = words.lineRange(for: NSRange(location: min(selectedRange.location, words.length), length: 0))
            typingAttributes = looks.of(words.substring(with: here), title: here.location == 0)
        }

        private func changed() {
            dress(all: much || undoManager?.isUndoing == true || undoManager?.isRedoing == true)
            much = false
            if pad.text != textStorage.string { pad.text = textStorage.string }
        }

        // MARK: What is typed

        func textViewDidChange(_ view: UITextView) { changed() }
        func textViewDidBeginEditing(_ view: UITextView) { withAnimation(.glide) { pad.typing = true } }
        func textViewDidEndEditing(_ view: UITextView) { withAnimation(.glide) { pad.typing = false } }

        /// So that what comes next has the look of its line.
        func textViewDidChangeSelection(_ view: UITextView) {
            guard markedTextRange == nil else { return }
            let words = whole, line = words.lineRange(for: NSRange(location: min(selectedRange.location, words.length), length: 0))
            typingAttributes = looks.of(words.substring(with: line), title: line.location == 0)
        }

        /// A list goes on in the next line, and ends with a line that was left empty.
        func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText new: String) -> Bool {
            guard new == "\n", markedTextRange == nil else {
                much = much || range.length > 1 || new.utf16.count > 1
                return true
            }
            let words = whole, line = words.lineRange(for: NSRange(location: range.location, length: 0)), said = words.substring(with: line)
            guard let mark = Note.mark(said), range.location >= line.location + mark.utf16.count else { return true }
            if Note.plain(said).isEmpty {
                put("", NSRange(location: line.location, length: mark.utf16.count))
            } else {
                put("\n" + (mark == Note.done ? Note.open : mark), range)
            }
            return false
        }

        /// As if it was typed: it can be taken back.
        private func put(_ new: String, _ range: NSRange, then spot: Int? = nil) {
            guard let start = position(from: beginningOfDocument, offset: range.location), let end = position(from: start, offset: range.length), let place = textRange(from: start, to: end) else { return }
            much = true
            replace(place, withText: new)
            much = true
            selectedRange = NSRange(location: min(spot ?? range.location + new.utf16.count, whole.length), length: 0)
            changed()
        }

        /// A template comes where nothing was written yet.
        func lay(_ before: String, _ after: String) { put(before + after, NSRange(location: 0, length: whole.length), then: before.utf16.count) }

        /// Puts the mark before every line that is selected, or takes it away again.
        func mark(_ mark: String) {
            let words = whole, range = words.lineRange(for: selectedRange), spot = selectedRange
            var said = words.substring(with: range)
            let ends = said.hasSuffix("\n")
            if ends { said.removeLast() }
            let lines = said.components(separatedBy: "\n"), there = lines.allSatisfy { Note.mark($0) == mark || mark == Note.open && Note.mark($0) == Note.done }
            let new = lines.map { line -> String in
                let bare = String(line.dropFirst(Note.mark(line)?.count ?? 0))
                return there ? bare : mark + bare
            }
            let text = new.joined(separator: "\n"), more = text.utf16.count - said.utf16.count
            put(text + (ends ? "\n" : ""), range, then: lines.count == 1 ? max(spot.location + more, range.location) : range.location + text.utf16.count)
        }

        // MARK: Ticking off

        /// The line whose circle is there.
        private func circle(_ point: CGPoint) -> NSRange? {
            let words = whole
            guard words.length > 0 else { return nil }
            let place = CGPoint(x: point.x - textContainerInset.left, y: point.y - textContainerInset.top)
            let at = layoutManager.characterIndex(for: place, in: textContainer, fractionOfDistanceBetweenInsertionPoints: nil)
            let line = words.lineRange(for: NSRange(location: min(at, words.length - 1), length: 0))
            guard let mark = Note.mark(words.substring(with: line)), mark != Note.dot else { return nil }
            let sign = NSRange(location: line.location, length: 1)
            let box = layoutManager.boundingRect(forGlyphRange: layoutManager.glyphRange(forCharacterRange: sign, actualCharacterRange: nil), in: textContainer)
            // As large as a finger.
            return box.insetBy(dx: -14, dy: -8).contains(place) ? sign : nil
        }

        @objc private func ticked() {
            guard let sign = circle(tap.location(in: self)) else { return }
            let done = whole.substring(with: sign) == String(Note.open.prefix(1)), spot = selectedRange
            textStorage.replaceCharacters(in: sign, with: String((done ? Note.done : Note.open).prefix(1)))
            let line = whole.lineRange(for: sign)
            textStorage.setAttributes(looks.of(whole.substring(with: line), title: line.location == 0), range: line)
            selectedRange = spot
            pad.text = textStorage.string
            UISelectionFeedbackGenerator().selectionChanged()
        }

        override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            recognizer === tap ? circle(tap.location(in: self)) != nil : super.gestureRecognizerShouldBegin(recognizer)
        }

        /// A tap on a circle doesn't bring the keyboard.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { recognizer === tap && other is UITapGestureRecognizer && other.view === self }
    }
}

/// How the lines of a note look.
@MainActor struct NoteLooks {
    private let title = UIFontMetrics(forTextStyle: .title2).scaledFont(for: .systemFont(ofSize: 24, weight: .bold)), plain = UIFont.preferredFont(forTextStyle: .body)

    func of(_ line: String, title first: Bool) -> [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle(), mark = Note.mark(line), font = first && mark == nil ? title : plain
        (style.lineSpacing, style.paragraphSpacing) = (2, first && mark == nil ? 8 : mark == nil ? 3 : 6)
        // Hebrew and Arabic begin on the right.
        style.alignment = .natural
        // The second line stands below the words and not below the circle.
        if let mark { style.headIndent = ceil((mark as NSString).size(withAttributes: [.font: font]).width) }
        return [.font: font, .foregroundColor: mark == Note.done ? UIColor.secondaryLabel : UIColor.label, .paragraphStyle: style]
    }
}
