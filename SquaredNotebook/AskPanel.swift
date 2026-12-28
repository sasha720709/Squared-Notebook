import Observation
import PencilKit
import SwiftUI
import WebKit

/// Questions and answers: a card that floats over the page and grows with the answer,
/// or, on a phone, a sheet.
struct AskPanel: View {
    static let width = 364.0
    let id: UUID
    let desk: Desk
    let chat: Chat
    /// How high the card may be; nil in a sheet.
    let room: CGFloat?
    @State private var text = ""
    @State private var pad = Pad()
    @State private var settings = false
    @State private var course = false
    /// What goes along with a question, by name.
    @State private var known: [String] = []
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @State private var hasKey = Key.saved != nil

    var body: some View {
        Group {
            if let room {
                content
                    .frame(width: Self.width)
                    .background { if #unavailable(iOS 26) { Color(.systemBackground).opacity(0.7) } }
                    .clipShape(shape)
                    .modifier(Glass(shape: shape))
                    .overlay { shape.strokeBorder(.black.opacity(0.07)) }
                    .shadow(color: .black.opacity(0.13), radius: 22, y: 8)
                    .frame(maxHeight: min(room, max(room * 0.72, 480)), alignment: .top)
                    .animation(.smooth(duration: 0.3), value: chat.answers.long)
                    .animation(.smooth(duration: 0.3), value: chat.turns.isEmpty)
            } else {
                content.background(Color(.systemBackground))
            }
        }
        .sheet(isPresented: $settings, onDismiss: { hasKey = Key.saved != nil }) { SettingsView() }
        .sheet(isPresented: $course, onDismiss: { known = along.names }) { CourseView(notebook: id) }
        .onAppear { known = along.names }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 26, style: .continuous) }

    private var content: some View {
        VStack(spacing: 0) {
            HStack {
                Button { course = true } label: {
                    Label(known.isEmpty ? "Share a Claude project with this course" : "Knows " + known.formatted(.list(type: .and)), systemImage: "books.vertical")
                        .font(.footnote.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .foregroundStyle(known.isEmpty ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .disabled(Cloud.reads)
                Spacer(minLength: 0)
                Button("Close", systemImage: "xmark") { desk.togglePanel() }
                    .labelStyle(.iconOnly).font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 16).padding(.trailing, 4)
            if room == nil || !chat.turns.isEmpty {
                AnswersView(answers: chat.answers, turns: chat.turns, busy: chat.busy)
                    .frame(minHeight: 90, maxHeight: room == nil ? .infinity : max(chat.answers.long, 90))
                    .background(Color(.systemBackground).opacity(0.85))
            }
            if chat.turns.isEmpty, desk.circled == nil {
                Text("Circle something with the pen, tap the circle and choose Ask Claude. Or ask about this page:")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.bottom, 2)
            }
            if hasKey { question } else { keyNeeded }
        }
    }

    /// What goes along with a question: the course first, then the other pages.
    private var along: (names: [String], texts: [String]) {
        var (names, course) = cloud.knowledge(id)
        var texts = course.isEmpty ? [] : [course]
        if let rest = reading.rest(of: id, without: desk.at) {
            names.append("the rest of this notebook")
            texts.append(rest)
        }
        return (names, texts)
    }

    private var keyNeeded: some View {
        VStack(spacing: 12) {
            Text("Add your Claude API key once, and you can ask.").multilineTextAlignment(.center)
            Button("Add the key") { settings = true }.buttonStyle(.borderedProminent)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var question: some View {
        VStack(spacing: 10) {
            if let circled = desk.circled {
                HStack(spacing: 10) {
                    if let image = UIImage(data: circled.part ?? circled.page) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxWidth: 160, maxHeight: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary) }
                    }
                    Text(circled.part == nil ? "Whole page" : "Circled").font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Button("Remove", systemImage: "xmark.circle.fill") { desk.circled = nil }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
            }
            PadView(pad: pad)
                .frame(height: 132)
                .background(.black.opacity(0.045))
                .overlay {
                    if pad.empty {
                        Text("Write your question here").foregroundStyle(.tertiary).allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if !pad.empty {
                        HStack(spacing: 4) {
                            Button(pad.erasing ? "Pen" : "Eraser", systemImage: pad.erasing ? "pencil.tip" : "eraser") { pad.erasing.toggle() }
                            Button("Clear", systemImage: "trash") { pad.clear() }
                        }
                        .labelStyle(.iconOnly).buttonStyle(.bordered).controlSize(.small).padding(6)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            HStack(alignment: .bottom, spacing: 8) {
                TextField("or type it", text: $text, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(.black.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityIdentifier("type")
                if chat.busy {
                    Button("Stop", systemImage: "stop.circle.fill") { chat.stop() }
                        .labelStyle(.iconOnly).font(.largeTitle)
                } else {
                    Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                        .labelStyle(.iconOnly).font(.largeTitle)
                        .disabled(typed.isEmpty && pad.empty && desk.circled == nil)
                        .accessibilityIdentifier("send")
                }
            }
        }
        .padding(12)
    }

    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func send() {
        chat.ask(Turn(text: typed, part: desk.circled?.part, hand: pad.picture), page: desk.circled?.page ?? desk.picture(), along: along.texts)
        text = ""
        pad.clear()
        desk.circled = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// MARK: The place to handwrite a question

@MainActor @Observable
final class Pad: NSObject, PKCanvasViewDelegate {
    private(set) var empty = true
    var erasing = false { didSet { pick() } }

    @ObservationIgnored lazy var canvas: PKCanvasView = {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = UIPencilInteraction.prefersPencilOnlyDrawing ? .pencilOnly : .anyInput
        canvas.isScrollEnabled = false
        canvas.delegate = self
        canvas.accessibilityIdentifier = "pad"
        return canvas
    }()

    func pick() { canvas.tool = erasing ? PKEraserTool(.vector) : PKInkingTool(.pen, color: .black, width: 3) }

    func clear() {
        canvas.drawing = PKDrawing()
        erasing = false
        empty = true
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { empty = canvasView.drawing.strokes.isEmpty }

    var picture: Data? {
        guard !empty else { return nil }
        let box = canvas.drawing.bounds.insetBy(dx: -16, dy: -16)
        let ink = canvas.drawing.image(from: box, scale: 2)
        let size = CGSize(width: box.width * 2, height: box.height * 2)
        return Desk.render(size) { _ in ink.draw(in: CGRect(origin: .zero, size: size)) }
    }
}

private struct PadView: UIViewRepresentable {
    let pad: Pad
    func makeUIView(context: Context) -> PKCanvasView {
        pad.pick()
        return pad.canvas
    }
    func updateUIView(_ view: PKCanvasView, context: Context) {}
}

// MARK: The answers, a small web page for the sake of the formulas

private struct AnswersView: UIViewRepresentable {
    let answers: Answers
    let turns: [Turn]
    let busy: Bool
    func makeUIView(context: Context) -> WKWebView { answers.web }
    func updateUIView(_ web: WKWebView, context: Context) { answers.show(turns, busy: busy) }
}

/// Lives as long as the notebook is open, so the panel opens with everything in it.
@MainActor @Observable
final class Answers: NSObject, WKNavigationDelegate {
    /// How long they have become.
    private(set) var long = 0.0
    @ObservationIgnored let web = WKWebView()
    @ObservationIgnored private var turns: [Turn] = []
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var ready = false
    @ObservationIgnored private var sent: [UUID: String] = [:]
    @ObservationIgnored private var length: NSKeyValueObservation?

    override init() {
        super.init()
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        length = web.scrollView.observe(\.contentSize) { [weak self] view, _ in
            let height = view.contentSize.height
            DispatchQueue.main.async { if let self, self.ready, self.long != height { self.long = height } }
        }
        load()
    }

    private func load() {
        ready = false
        sent = [:]
        guard let page = Bundle.main.url(forResource: "answers", withExtension: "html") else { return }
        web.loadFileURL(page, allowingReadAccessTo: page)
    }

    /// Sends only what changed: pictures once, the growing answer each time.
    func show(_ turns: [Turn], busy: Bool) {
        self.turns = turns
        self.busy = busy
        guard ready else { return }
        if turns.isEmpty, !sent.isEmpty {
            sent = [:]
            run("wipe", [])
        }
        for turn in turns {
            if sent[turn.id] == nil {
                run("question", [turn.id.uuidString, turn.text, turn.part?.base64EncodedString() ?? "", turn.hand?.base64EncodedString() ?? ""])
            }
            let waiting = busy && turn.id == turns.last?.id
            let state = "\(waiting)|\(turn.trouble ?? "")|\(turn.answer)"
            if sent[turn.id] != state {
                run("answer", [turn.id.uuidString, turn.answer, turn.trouble ?? "", waiting ? "1" : ""])
                sent[turn.id] = state
            }
        }
    }

    private func run(_ name: String, _ values: [String]) {
        guard let data = try? JSONEncoder().encode(values), let list = String(data: data, encoding: .utf8) else { return }
        web.evaluateJavaScript("\(name)(...\(list))")
    }

    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        show(turns, busy: busy)
    }

    func webViewWebContentProcessDidTerminate(_ web: WKWebView) { load() }
}
