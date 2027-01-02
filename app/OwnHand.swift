import PencilKit
import SwiftUI

/// How the user writes, learned from a few lines they have written for it. It stays on this iPad: not in iCloud, not in
/// a cloud, not in a backup.
@MainActor @Observable
final class OwnHand {
    static let shared = OwnHand()
    static var offered: Bool { !Edition.store && !Phone.here }

    /// One for each language that was written.
    private(set) var all: [String: Hand] = [:]

    private static var place: URL { URL.applicationSupportDirectory.appending(path: "hand.json") }

    private init() {
        guard let data = try? Data(contentsOf: Self.place) else { return }
        all = (try? JSONDecoder().decode([String: Hand].self, from: data)) ?? [:]
    }

    func keep(_ hand: Hand?, _ language: String) {
        all[language] = hand
        if all.isEmpty {
            try? FileManager.default.removeItem(at: Self.place)
            return
        }
        guard let data = try? JSONEncoder().encode(all) else { return }
        try? Disk.write(data, to: Self.place)
        var place = Self.place, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? place.setResourceValues(values)
    }

    /// The hand for this text: that of its language, with the letters of the others where it has none.
    func hand(for text: String) -> Hand? {
        let order = Sample.all.compactMap { all[$0.language] }.map { ($0, $0.missing(text).count) }
        guard var best = order.min(by: { $0.1 < $1.1 })?.0 else { return nil }
        for (one, _) in order { best.forms.merge(one.forms) { mine, _ in mine } }
        return best
    }
}

extension Hand {
    /// A text as ink. The first line stands on 0, and a text to the left ends at this width.
    /// - Parameters:
    ///   - tall: how high a small letter is, in points.
    ///   - gap: from one line to the next.
    ///   - pen: how wide the line is.
    @MainActor func ink(_ text: String, within wide: Double = .infinity, tall: Double, gap: Double, pen width: Double, color: UIColor, seed: UInt64 = .random(in: 0 ... .max)) -> (strokes: [PKStroke], width: Double, lines: Int) {
        let lines = write(text, within: wide / tall, seed: seed), widest = lines.map(\.width).max() ?? 0, right = Self.isRight(text)
        // Dated a little back: after ink of the app itself nothing is to be foreseen.
        let count = lines.reduce(0) { $0 + $1.ink.count }, began = Date.now.addingTimeInterval(-3 - 0.02 * Double(count)), thick = self.tall * width / max(pen, 0.1)
        var strokes: [PKStroke] = []
        for (at, line) in lines.enumerated() {
            let left = right ? widest - line.width : 0
            for dots in line.ink {
                guard let first = dots.first else { continue }
                // PencilKit shows nothing of a single point.
                let dots = dots.count > 2 ? dots : (0..<3).map { Dot(first.x + 0.006 * Double($0), first.y, first.w * 1.3) }
                let points = dots.enumerated().map { step, dot in
                    PKStrokePoint(location: CGPoint(x: (dot.x + left) * tall, y: dot.y * tall + Double(at) * gap), timeOffset: 0.01 * Double(step), size: Line.size(min(max(dot.w * thick, 0.5), width * 2)), opacity: 1, force: 1, azimuth: 0, altitude: 1)
                }
                strokes.append(PKStroke(ink: PKInk(.pen, color: color), path: PKStrokePath(controlPoints: points, creationDate: began.addingTimeInterval(0.02 * Double(strokes.count)))))
            }
        }
        return (strokes, widest * tall, lines.count)
    }

    /// How high the letters are on a page, and from line to line in whole squares.
    var usual: Double { min(max(tall, 6), 16) }
    static func gap(_ tall: Double) -> Double { max((tall * 2.6 / 20).rounded(.up), 1) * 20 }

    /// What somebody has written, as the learner takes it.
    @MainActor static func dots(_ drawing: PKDrawing) -> [[Dot]] { dots(drawing.strokes) }
    @MainActor static func dots(_ strokes: [PKStroke]) -> [[Dot]] {
        strokes.map { stroke in
            stroke.path.interpolatedPoints(by: .distance(0.8)).map {
                let place = $0.location.applying(stroke.transform)
                return Dot(place.x, place.y, max($0.size.width * Line.made.times + Line.made.more, 0.5))
            }
        }.filter { !$0.isEmpty }
    }
}

/// What is to be written for it, a few rows at a time.
struct Sample: Identifiable {
    let language: String
    let steps: [[Row]]
    var id: String { language }
    var right: Bool { language == "he" }
    var name: String { Locale.current.localizedString(forLanguageCode: language)?.localizedCapitalized ?? language }
    /// Shows how it came out.
    let trial: String

    private init(_ language: String, _ letters: [[String]], more: [String] = [], _ sentences: [String], _ trial: String) {
        (self.language, self.trial) = (language, trial)
        steps = (letters + [["0123456789", ".,?!:;()+-=/%'\""] + more]).map { $0.map { Row(text: $0, single: true) } } + [sentences.map { Row(text: $0) }]
    }

    private static let latin = [["abcdefghijklm", "nopqrstuvwxyz", "ABCDEFGHIJKLM", "NOPQRSTUVWXYZ"]]

    static let all = [
        Sample("en", latin, ["The quick brown fox jumps over a lazy dog", "I write my notes by hand every morning", "We meet at the station before the lesson", "What is the fastest way to solve this?"], "This is how I write."),
        Sample("ru", [["абвгдеёжзий", "клмнопрстуф", "хцчшщъыьэюя"], ["АБВГДЕЖЗИК", "ЛМНОПРСТУФ", "ХЦЧШЩЭЮЯ"]], ["Съешь ещё этих мягких булок и выпей чаю", "Я пишу конспект от руки каждое утро", "Мы встретимся на вокзале перед уроком", "Как быстрее всего решить эту задачу?"], "Вот так я пишу."),
        Sample("he", [["אבגדהוזחטיכ", "למנסעפצקרשת", "ךםןףץ"], ["אבגדהוזחטיכ", "למנסעפצקרשת", "ךםןףץ"]], ["כתבתי את הסיכום ביד הבוקר", "ניפגש בתחנה לפני השיעור", "מה הדרך המהירה לפתור את זה?"], "ככה נראה כתב היד שלי."),
        Sample("de", latin, more: ["äöüßÄÖÜ"], ["Zwölf Boxkämpfer jagen Viktor quer", "Ich schreibe jeden Morgen mit der Hand", "Wir treffen uns vor der Übung am Bahnhof", "Wie löst man diese Aufgabe am schnellsten?"], "So schreibe ich."),
        Sample("fr", latin, more: ["éèêëàâçîïôùûœ"], ["Portez ce vieux whisky au juge blond", "Le matin, je prends mes notes à la main", "On se retrouve à la gare avant le cours", "Comment résoudre ça le plus vite ?"], "Voilà comment j'écris."),
        Sample("es", latin, more: ["ñáéíóúü¿¡"], ["El pingüino comió kiwis en la playa", "Cada mañana tomo mis apuntes a mano", "Nos vemos en la estación antes de clase", "¿Cómo se resuelve esto más rápido?"], "Así escribo yo."),
        Sample("it", latin, more: ["àèéìòù"], ["Ma la volpe col suo balzo è quieta", "Ogni mattina prendo appunti a mano", "Ci vediamo in stazione prima di lezione", "Come si risolve più in fretta?"], "Ecco come scrivo."),
    ]
}

/// The way to it, below the languages that are read.
struct OwnHandRow: View {
    var body: some View {
        if OwnHand.offered {
            Section {
                NavigationLink { OwnHandPage() } label: {
                    LabeledContent { Text(OwnHand.shared.all.isEmpty ? String(localized: "Not set up") : Sample.all.filter { OwnHand.shared.all[$0.language] != nil }.map(\.name).joined(separator: ", ")).lineLimit(1) } label: { Label("Write like me", systemImage: "signature") }
                }
                .accessibilityIdentifier("own.hand")
            }
        }
    }
}

struct OwnHandPage: View {
    @AppStorage(Foresight.key) private var finishes = false
    /// It follows the settings of the AI.
    @Doer(.answers) private var doer
    @State private var writing: Sample?
    @State private var going: Sample?
    private let own = OwnHand.shared

    var body: some View {
        Sheeted {
            Section {
                ForEach(Sample.all) { one in
                    Button { writing = one } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(one.name).foregroundStyle(Color.primary)
                                if let hand = own.all[one.language] { Specimen(hand: hand, text: one.trial) }
                            }
                            Spacer(minLength: 8)
                            Text(own.all[one.language] == nil ? "Write a sample" : "Write again").font(.subheadline).foregroundStyle(.tint)
                        }
                    }
                    .swipeActions { if own.all[one.language] != nil { Button("Delete", role: .destructive) { going = one } } }
                    .contextMenu { if own.all[one.language] != nil { Button("Delete", systemImage: "trash", role: .destructive) { going = one } } }
                    .accessibilityIdentifier("sample." + one.language)
                }
            } footer: { Text("Write a few lines, and the AI can write in your handwriting when you ask. The sample never leaves this iPad.") }
            if !own.all.isEmpty {
                Section {
                    Toggle("Finish my lines", isOn: $finishes).disabled(Key.saved == nil)
                } footer: {
                    if Key.saved == nil { Text("Add an API key first, under “Your AI”.") } else if finishes, let trouble = Foresight.shared.trouble { Text(verbatim: trouble).foregroundStyle(.red) } else {
                        Text("When you pause, the rest appears faintly. Tap it to keep it, or just write on. At each pause your last lines go to \(Provider.current.name).")
                    }
                }
            }
        }
        .navigationTitle("Write like me").navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $writing) { SampleView(sample: $0) }
        .confirmationDialog("Delete this handwriting?", isPresented: Binding { going != nil } set: { if !$0 { going = nil } }, titleVisibility: .visible, presenting: going) { one in
            Button("Delete", role: .destructive) { own.keep(nil, one.language) }
        }
    }
}

/// A few words in a hand.
private struct Specimen: View {
    let hand: Hand
    let text: String
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).renderingMode(.template).foregroundStyle(Color.primary).accessibilityLabel(text) } else { Color.clear.frame(height: 40) }
        }
        .task(id: hand) {
            let part = PKDrawing(strokes: hand.ink(text, within: 420, tall: 13, gap: 40, pen: 2.2, color: .black, seed: 4).strokes)
            image = part.strokes.isEmpty ? nil : Export.ink(part, part.bounds.insetBy(dx: -3, dy: -3), 2)
        }
    }
}

/// Where the sample is written: every row has its example above it.
struct SampleView: View {
    let sample: Sample
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var ink: [[PKDrawing]]
    @State private var wide: [[Double]]
    /// Rows in which the letters couldn't be told from each other.
    @State private var again: Set<[Int]> = []
    @State private var learning = false
    /// The shorter side of the window.
    @State private var side = 1000.0
    @State private var work: Task<Learner.Found, Never>?
    @State private var done: Hand?

    init(sample: Sample) {
        self.sample = sample
        _ink = State(initialValue: sample.steps.map { $0.map { _ in PKDrawing() } })
        _wide = State(initialValue: sample.steps.map { $0.map { _ in 0 } })
    }

    var body: some View {
        NavigationStack {
            Group {
                if let done { result(done) } else if learning { ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity) } else { rows }
            }
            .background(Color.desk.ignoresSafeArea())
            .navigationTitle(done == nil ? "Write this as you always do" : "Your handwriting").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if done == nil, step > 0, !learning { Button("Back") { step -= 1 } } else { Button("Cancel") { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if let done {
                        Button("Done") {
                            OwnHand.shared.keep(done, sample.language)
                            dismiss()
                        }
                    } else {
                        Button(step == sample.steps.count - 1 || !again.isEmpty ? "Finish" : "Next") { next() }
                            .disabled(learning || ink[step].contains { $0.strokes.isEmpty })
                            .accessibilityIdentifier("sample.next")
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .onDisappear { work?.cancel() }
    }

    private var rows: some View {
        ScrollView {
            VStack(spacing: 18) {
                ForEach(sample.steps[step].indices, id: \.self) { at in
                    let row = sample.steps[step][at]
                    VStack(alignment: .leading, spacing: 4) {
                        if again.contains([step, at]) { Text(row.single ? "Once more, with air between the letters" : "Once more, with air between the words").font(.footnote).foregroundStyle(.red) }
                        WritingRow(row: row, right: sample.right, ink: $ink[step][at], wide: $wide[step][at])
                    }
                }
            }
            .padding(24)
            // The same when the iPad is turned: a letter has to stay below its example. Every iPad is at least 744 wide, so a
            // smaller side is a window's, and there the rows take what they can get.
            .frame(maxWidth: side < 700 ? 1000 : min(side, 1000))
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: Double.self) { box in
            let more = box.safeAreaInsets
            return min(box.size.width + more.leading + more.trailing, box.size.height + more.top + more.bottom)
        } action: { side = $0 }
        .id(step)
    }

    private func result(_ hand: Hand) -> some View {
        VStack(spacing: 28) {
            Specimen(hand: hand, text: sample.trial + "\n" + (sample.steps.last?.last?.text ?? ""))
                .padding(32).background(Color.card, in: .rect(cornerRadius: 20))
            Button("Write it again") {
                done = nil
                (step, again) = (0, [])
                ink = sample.steps.map { $0.map { _ in PKDrawing() } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func next() {
        // Of the rows that are written once more, the next one that is still empty.
        if !again.isEmpty {
            again = again.filter { ink[$0[0]][$0[1]].strokes.isEmpty }
            if let left = again.map({ $0[0] }).min() { return step = left }
        } else if step < sample.steps.count - 1 { return step += 1 }
        learning = true
        var all: [(row: Row, ink: [[Hand.Dot]])] = [], places: [[Int]] = []
        for (at, rows) in sample.steps.enumerated() {
            for (number, row) in rows.enumerated() {
                var row = row
                row.wide = wide[at][number]
                all.append((row, Hand.dots(ink[at][number])))
                places.append([at, number])
            }
        }
        let rows = all, right = sample.right, now = Task.detached(priority: .userInitiated) { Learner.learn(rows, right: right) }
        work = now
        Task {
            let found = await now.value
            learning = false
            guard !found.unclear.isEmpty else { return done = found.hand }
            again = Set(found.unclear.map { places[$0] })
            for one in again { ink[one[0]][one[1]] = PKDrawing() }
            step = again.map { $0[0] }.min() ?? 0
        }
    }
}

private struct WritingRow: View {
    let row: Row
    let right: Bool
    @Binding var ink: PKDrawing
    @Binding var wide: Double

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if row.single {
                    HStack(spacing: 0) {
                        ForEach(Array(row.letters.enumerated()), id: \.offset) { _, letter in
                            Text(verbatim: letter).environment(\.layoutDirection, .leftToRight).frame(maxWidth: .infinity)
                        }
                    }
                } else { Text(verbatim: row.text).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16) }
            }
            .font(.title3).foregroundStyle(.secondary)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
            .padding(.vertical, 8).padding(right ? .leading : .trailing, 44)
            HStack(spacing: 0) {
                if right { back }
                ZStack(alignment: .bottom) {
                    Rectangle().fill(.black.opacity(0.14)).frame(height: 1).padding(.bottom, 28)
                    Sheetlet(ink: $ink)
                }
                .onGeometryChange(for: Double.self) { $0.size.width } action: { wide = $0 }
                if !right { back }
            }
            .frame(height: 84)
            .background(.white)
        }
        .background(Color.card)
        .clipShape(.rect(cornerRadius: 14))
        .environment(\.layoutDirection, .leftToRight)
    }

    /// Takes back the last line, and one after the other while it is held. It is beside the paper: on it, it would be where
    /// the last letter is written.
    private var back: some View {
        Button { if !ink.strokes.isEmpty { ink.strokes.removeLast() } } label: {
            Image(systemName: "arrow.uturn.backward").font(.body.weight(.medium)).foregroundStyle(.gray).frame(width: 44, height: 84).contentShape(.rect)
        }
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel("Undo")
        .opacity(ink.strokes.isEmpty ? 0 : 1)
        .disabled(ink.strokes.isEmpty)
    }
}

/// A piece of paper for one row. One writes on it as on a page: with a finger too, as long as there is no Pencil.
private struct Sheetlet: UIViewRepresentable {
    @Binding var ink: PKDrawing

    func makeUIView(context: Context) -> Slip {
        let slip = Slip(), canvas = slip.canvas
        canvas.overrideUserInterfaceStyle = .light
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.drawingPolicy = StripView.byFinger ? .anyInput : .pencilOnly
        canvas.tool = PKInkingTool(.pen, color: .black, width: 2.4)
        canvas.drawing = ink
        context.coordinator.count = ink.strokes.count
        canvas.delegate = context.coordinator
        canvas.accessibilityIdentifier = "sample.row"
        return slip
    }

    func updateUIView(_ slip: Slip, context: Context) {
        let maker = context.coordinator
        maker.parent = self
        // Only what was taken back comes from outside.
        guard ink.strokes.count != maker.count else { return }
        maker.count = ink.strokes.count
        slip.canvas.drawing = ink
    }

    final class Slip: UIView {
        let canvas = Canvas()

        override init(frame: CGRect) {
            super.init(frame: frame)
            addSubview(canvas)
        }

        required init?(coder: NSCoder) { fatalError("not from a storyboard") }

        override func layoutSubviews() {
            super.layoutSubviews()
            if canvas.frame != bounds { canvas.frame = bounds }
        }

        /// What writes here doesn't move the rows.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var above = superview
            while let view = above, !(view is UIScrollView) { above = view.superview }
            guard window != nil, let pan = (above as? UIScrollView)?.panGestureRecognizer else { return }
            pan.allowedTouchTypes = [UITouch.TouchType.direct, .indirectPointer].map { NSNumber(value: $0.rawValue) }
            if canvas.drawingPolicy == .anyInput { pan.require(toFail: canvas.drawingGestureRecognizer) }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: Sheetlet
        /// How many lines both sides know of. What was just written isn't known outside yet.
        var count = 0
        init(_ parent: Sheetlet) { self.parent = parent }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            let new = canvasView.drawing
            DispatchQueue.main.async { (self.count, self.parent.ink) = (new.strokes.count, new) }
        }
    }
}
