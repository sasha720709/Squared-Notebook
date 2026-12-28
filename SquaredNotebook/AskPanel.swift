import Observation
import PencilKit
import SwiftUI
import WebKit

struct AskPanel: View {
    let id: UUID
    let desk: Desk
    let chat: Chat
    @State private var text = ""
    @State private var pad = Pad()
    @State private var settings = false
    @State private var course = false
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @State private var hasKey = Key.saved != nil

    var body: some View {
        let along = along
        VStack(spacing: 0) {
            Button { course = true } label: {
                Label(along.names.isEmpty ? "Share a Claude project with this course" : "Knows " + along.names.formatted(.list(type: .and)), systemImage: "books.vertical")
                    .font(.footnote.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(along.names.isEmpty ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .disabled(Cloud.reads)
            Divider()
            Answers(turns: chat.turns, busy: chat.busy)
                .overlay {
                    if chat.turns.isEmpty {
                        Text("Circle something with the lasso, tap it and choose Ask Claude. Or just write a question about this page below.")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center).padding(32)
                    }
                }
            Divider()
            if hasKey { question } else { keyNeeded }
        }
        .background(Color(.systemBackground))
        .sheet(isPresented: $settings, onDismiss: { hasKey = Key.saved != nil }) { SettingsView() }
        .sheet(isPresented: $course) { CourseView(notebook: id) }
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
                .frame(height: 140)
                .background(Color(.secondarySystemBackground))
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
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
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

private struct Answers: UIViewRepresentable {
    let turns: [Turn]
    let busy: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let web = WKWebView()
        web.navigationDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = .clear
        context.coordinator.load(web)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.turns = turns
        context.coordinator.busy = busy
        context.coordinator.push(web)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var turns: [Turn] = []
        var busy = false
        private var ready = false
        private var sent: [UUID: String] = [:]

        func load(_ web: WKWebView) {
            ready = false
            sent = [:]
            guard let page = Bundle.main.url(forResource: "answers", withExtension: "html") else { return }
            web.loadFileURL(page, allowingReadAccessTo: page)
        }

        /// Sends only what changed: pictures once, the growing answer each time.
        func push(_ web: WKWebView) {
            guard ready else { return }
            if turns.isEmpty, !sent.isEmpty {
                sent = [:]
                run("wipe", [String](), web)
            }
            for turn in turns {
                if sent[turn.id] == nil {
                    run("question", [turn.id.uuidString, turn.text, turn.part?.base64EncodedString() ?? "", turn.hand?.base64EncodedString() ?? ""], web)
                }
                let waiting = busy && turn.id == turns.last?.id
                let state = "\(waiting)|\(turn.trouble ?? "")|\(turn.answer)"
                if sent[turn.id] != state {
                    run("answer", [turn.id.uuidString, turn.answer, turn.trouble ?? "", waiting ? "1" : ""], web)
                    sent[turn.id] = state
                }
            }
        }

        private func run(_ name: String, _ values: [String], _ web: WKWebView) {
            guard let data = try? JSONEncoder().encode(values), let list = String(data: data, encoding: .utf8) else { return }
            web.evaluateJavaScript("\(name)(...\(list))")
        }

        func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
            ready = true
            push(web)
        }

        func webViewWebContentProcessDidTerminate(_ web: WKWebView) { load(web) }
    }
}
