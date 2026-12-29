import Observation
import SwiftUI
import WebKit

/// Questions and answers: a card that floats over the page. It can be moved by its top, and it
/// grows with the answer until its lower corner is dragged. On a phone it is the line to type in,
/// at the bottom, and the answers grow above it.
struct AskPanel: View {
    let id: UUID
    let desk: Desk
    let chat: Chat
    /// The room there is.
    let area: CGSize
    /// On a phone.
    var low = false
    /// The keyboard is up.
    var typing = false
    @State private var text = ""
    @FocusState private var writing: Bool
    @State private var voice = Voice()
    /// The card as it is, and as it was when its corner or its top was taken.
    @State private var size = CGSize.zero
    @State private var start: CGRect?
    /// The corner was dragged since the card was opened.
    @State private var pulled = false
    @State private var settings = false
    @State private var course = false
    /// On a phone: the answers are out, and as high as they may be.
    @State private var open = false
    @State private var tall = false
    /// How far its top is being pulled.
    @State private var pull = 0.0
    /// What goes along with a question, by name.
    @State private var known: [String] = []
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @State private var hasKey = Job.answers.ready

    var body: some View {
        Group {
            if low { bar } else { card(area) }
        }
        .sheet(isPresented: $settings, onDismiss: { hasKey = Job.answers.ready }) { SettingsView() }
        .sheet(isPresented: $course, onDismiss: { known = along().names }) { CourseView(notebook: id) }
        .onAppear {
            known = along().names
            chat.answers.only(from: low ? chat.turns.count : 0)
        }
        .onDisappear { voice.cancel() }
    }

    // MARK: On a phone

    private var bar: some View {
        VStack(spacing: 0) {
            Capsule().fill(.primary.opacity(0.2)).frame(width: 36, height: 5)
                .frame(maxWidth: .infinity).frame(height: open ? 20 : 14)
                .contentShape(Rectangle().inset(by: -8))
                .accessibilityElement().accessibilityLabel("Answers").accessibilityIdentifier("grip")
            if open {
                AnswersView(answers: chat.answers, turns: chat.turns, busy: chat.busy)
                    .frame(height: max(min(chat.answers.long, room) - pull, 40))
            }
            if hasKey { question } else { keyNeeded }
        }
        .background { if #unavailable(iOS 26) { Color(.systemBackground).opacity(0.7) } }
        .background(Color(.systemBackground).opacity(open ? 0.8 : 0.35))
        .clipShape(shape)
        .modifier(Glass(shape: shape, steady: true))
        .overlay { shape.strokeBorder(.primary.opacity(0.08)) }
        .shadow(color: .black.opacity(0.13), radius: 18, y: 5)
        // Up brings more, down puts it away.
        .gesture(DragGesture(minimumDistance: 8).onChanged { if open { pull = min(max($0.translation.height, tall ? 0 : -90), 160) } }.onEnded { drag in
            let way = drag.predictedEndTranslation.height
            withAnimation(.smooth(duration: 0.3)) {
                pull = 0
                if way < -50 { if open { tall = true } else if !chat.turns.isEmpty { earlier() } }
                if way > 50 { if tall { tall = false } else if open { open = false } else { desk.togglePanel() } }
            }
        })
        .frame(maxWidth: 560)
        .padding(.horizontal, 8).padding(.bottom, typing ? 8 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(.smooth(duration: 0.3), value: chat.answers.long)
    }

    /// How high the answers may become: half of the screen, or most of it.
    private var room: CGFloat { max(area.height * (tall ? 0.8 : 0.5) - 70, 120) }

    /// Brings back what was asked before.
    private func earlier() {
        chat.answers.only(from: 0)
        (open, tall) = (true, true)
    }

    // MARK: Over the page

    /// The card, where it was left and as large as it was pulled.
    private func card(_ area: CGSize) -> some View {
        let spot = spot(area), wide = min(desk.panelSize.width, area.width - 24)
        let high: CGFloat? = fixed ? min(desk.panelSize.height, area.height - 24) : nil
        let room: CGFloat = fixed ? area.height : max(min(area.height * 0.72, area.height - spot.y - 12), 260)
        return content
            .frame(width: wide, height: high)
            .background { if #unavailable(iOS 26) { Color(.systemBackground).opacity(0.7) } }
            .clipShape(shape)
            .modifier(Glass(shape: shape, steady: true))
            .overlay { shape.strokeBorder(.primary.opacity(0.08)) }
            .shadow(color: .black.opacity(0.13), radius: 22, y: 8)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .overlay(alignment: left(area) ? .bottomLeading : .bottomTrailing) { corner(area) }
            .frame(maxHeight: room, alignment: .top)
            .offset(x: spot.x, y: spot.y)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .animation(.smooth(duration: 0.3), value: chat.answers.long)
            .animation(.smooth(duration: 0.3), value: chat.turns.isEmpty)
    }

    // MARK: Its place and size

    /// The corner was dragged. Before the first question that counts only while the card stays open:
    /// an empty card needs little room.
    private var fixed: Bool { !low && desk.panelSize.height > 0 && (pulled || !chat.turns.isEmpty) }

    /// Where its upper left corner is. Wherever it was moved, a part of its top stays in reach,
    /// and while something is typed all of it is there.
    private func spot(_ area: CGSize) -> CGPoint {
        let wide = min(desk.panelSize.width, area.width - 24)
        guard let at = desk.panelAt else {
            // Beside the tools, where they are on the same side.
            let edge = 12 + (desk.dock == (desk.panelLeft ? .left : .right) ? desk.bar + 4 : 0)
            return CGPoint(x: desk.panelLeft ? edge : area.width - wide - edge, y: 12)
        }
        let low = typing ? area.height - size.height - 8 : area.height - 64
        return CGPoint(x: min(max(at.x, 120 - wide), area.width - 120), y: max(min(at.y, low), 4))
    }

    /// Whether it is resized at the lower left: the corner that is further from the edge of the screen.
    private func left(_ area: CGSize) -> Bool {
        // It doesn't change sides while it is held.
        if let start { return start.midX >= area.width / 2 }
        return spot(area).x + size.width / 2 >= area.width / 2
    }

    /// Taken by its top, it goes wherever it is dragged.
    private func move(_ area: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .global)
            .onChanged { drag in
                let first = start ?? CGRect(origin: spot(area), size: size)
                start = first
                desk.panelAt = CGPoint(x: first.minX + drag.translation.width, y: first.minY + drag.translation.height)
            }
            .onEnded { _ in
                desk.panelAt = spot(area)
                start = nil
                desk.keepPanel()
            }
    }

    /// The mark in the lower corner, as on a window.
    private func corner(_ area: CGSize) -> some View {
        let left = left(area)
        return Circle().trim(from: left ? 0.29 : 0.04, to: left ? 0.46 : 0.21)
            .stroke(Color(white: 0.6), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .frame(width: 40, height: 40)
            .padding(6)
            .contentShape(.interaction, Path(CGRect(x: left ? -14 : 24, y: 24, width: 42, height: 42)))
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        let first = start ?? CGRect(origin: spot(area), size: size)
                        (start, pulled) = (first, true)
                        let left = first.midX >= area.width / 2
                        let wide = min(max(first.width + (left ? -1 : 1) * drag.translation.width, 300), area.width - 24)
                        desk.panelSize = CGSize(width: wide, height: min(max(first.height + drag.translation.height, 170), area.height - 24))
                        // The other side stays where it is.
                        if desk.panelAt != nil { desk.panelAt = CGPoint(x: left ? first.maxX - wide : first.minX, y: first.minY) }
                    }
                    .onEnded { _ in
                        start = nil
                        desk.keepPanel()
                    }
            )
            .onTapGesture(count: 2) {
                // Back to its first place, and to growing by itself.
                withAnimation(.smooth(duration: 0.3)) { (desk.panelSize, desk.panelAt, pulled) = (CGSize(width: 364, height: 0), nil, false) }
                desk.keepPanel()
            }
            .accessibilityElement()
            .accessibilityLabel("Resize")
            .accessibilityIdentifier("resize")
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 26, style: .continuous) }

    // MARK: What is in it

    private var content: some View {
        VStack(spacing: 0) {
            top.highPriorityGesture(move(area))
            if !chat.turns.isEmpty {
                AnswersView(answers: chat.answers, turns: chat.turns, busy: chat.busy)
                    .frame(minHeight: 60, maxHeight: fixed ? .infinity : max(chat.answers.long, 60))
                    .background(Color(.systemBackground).opacity(0.85))
            }
            if hasKey { question } else { keyNeeded }
        }
    }

    private var top: some View {
        HStack {
            Button { course = true } label: {
                Label(known.isEmpty ? "Add instructions" : "Knows " + known.formatted(.list(type: .and)), systemImage: "list.clipboard")
                    .font(.footnote.weight(.medium)).lineLimit(1)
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
        .overlay(alignment: .top) { Capsule().fill(.primary.opacity(0.2)).frame(width: 38, height: 5).padding(.top, 5) }
        .contentShape(Rectangle())
        .accessibilityIdentifier("top")
    }

    /// What goes along with a question: the course first, then the other pages.
    private func along(_ question: String = "") -> (names: [String], texts: [String]) {
        var (names, course) = cloud.knowledge(id)
        var texts = course.isEmpty ? [] : [course]
        if let list = Shelf(store: store, cloud: cloud, reading: reading, id: id).list {
            names.append("your other notebooks")
            texts.append(list)
        }
        if let rest = reading.rest(of: id, without: desk.at, for: question) {
            names.append("the rest of this notebook")
            texts.append(rest)
        }
        return (names, texts)
    }

    private var keyNeeded: some View {
        VStack(spacing: 12) {
            Text("Add your API key from Claude or Gemini once, or download a free AI, and you can ask.").multilineTextAlignment(.center)
            Button("Set it up") { settings = true }.buttonStyle(.borderedProminent)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 10) {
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
            HStack(alignment: .bottom, spacing: 8) {
                if low, !open, !chat.turns.isEmpty {
                    Button("Earlier answers", systemImage: "clock.arrow.circlepath") { withAnimation(.smooth(duration: 0.3)) { earlier() } }
                        .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).foregroundStyle(.secondary)
                        .frame(width: 34, height: 42).contentShape(Rectangle())
                }
                field
                if chat.busy {
                    Button("Stop", systemImage: "stop.circle.fill") { chat.stop() }
                        .labelStyle(.iconOnly).font(.system(size: 36))
                } else {
                    Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                        .labelStyle(.iconOnly).font(.system(size: 36))
                        .disabled(voice.state == .writing || voice.state == .off && typed.isEmpty && desk.circled == nil)
                        .accessibilityIdentifier("send")
                }
            }
            if let trouble = voice.trouble { Text(trouble).font(.footnote).foregroundStyle(.red) }
        }
        .padding(low ? 10 : 12).padding(.top, low ? -6 : 0)
    }

    /// Where the question is typed, or while it is spoken, how it sounds.
    private var field: some View {
        let filling = fixed && chat.turns.isEmpty
        return HStack(alignment: .bottom, spacing: 0) {
            switch voice.state {
            case .off:
                TextField(chat.doing ?? "Type or say your question", text: $text, axis: .vertical)
                    .lineLimit(1...(filling ? 60 : 8))
                    .focused($writing)
                    .padding(.leading, 14).padding(.vertical, 10)
                    .frame(maxHeight: filling ? .infinity : nil, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .onTapGesture { writing = true }
                    .accessibilityIdentifier("type")
                Button("Say it", systemImage: "mic.fill") { Task { await voice.start() } }
                    .labelStyle(.iconOnly).font(.system(size: 17, weight: .medium))
                    .frame(width: 42, height: 42).contentShape(Rectangle())
            case .listening:
                Button("Cancel", systemImage: "xmark") { voice.cancel() }
                    .labelStyle(.iconOnly).font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                    .frame(width: 38, height: 42).contentShape(Rectangle())
                Waves(levels: voice.levels).frame(maxWidth: .infinity).frame(height: 42)
                Button("Write it down", systemImage: "checkmark") { Task { await listen() } }
                    .labelStyle(.iconOnly).font(.system(size: 17, weight: .bold))
                    .frame(width: 42, height: 42).contentShape(Rectangle())
            case .writing:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Writing it down…").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 42)
            }
        }
        .buttonStyle(.plain).foregroundStyle(.primary)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Puts what was said behind what is there already.
    private func listen() async {
        if let said = await voice.finish(terms) { text = typed.isEmpty ? said : typed + " " + said }
    }

    /// Words that are likely to come up: names, and what the pages are about.
    private var terms: [String] {
        let pages = reading.texts[id]?.values.flatMap { $0.about.split(separator: "|").last?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? [] } ?? []
        return store.path(store[id]?.folder).map(\.name) + pages
    }

    private func send() {
        Task {
            if voice.state == .listening { await listen() }
            guard !typed.isEmpty || desk.circled != nil else { return }
            if low, !open {
                chat.answers.only(from: chat.turns.count)
                withAnimation(.smooth(duration: 0.3)) { open = true }
            }
            chat.ask(Turn(text: typed, part: desk.circled?.part), page: desk.circled?.page ?? desk.picture(), along: along(typed).texts, shelf: Shelf(store: store, cloud: cloud, reading: reading, id: id))
            text = ""
            desk.circled = nil
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }
}

/// How loud the voice is, as bars that wander to the left.
private struct Waves: View {
    let levels: [Double]

    var body: some View {
        GeometryReader { proxy in
            let count = max(Int((proxy.size.width - 8) / 6), 1)
            HStack(spacing: 3) {
                ForEach(0..<count, id: \.self) { index in
                    let at = index - (count - levels.count)
                    Capsule().fill(Color.accentColor.opacity(at < 0 ? 0.25 : 1))
                        .frame(width: 3, height: at < 0 ? 4 : 4 + 26 * levels[at])
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.linear(duration: 0.07), value: levels)
        .accessibilityLabel("Listening")
    }
}

// MARK: The answers, a small web page for the sake of the formulas

private struct AnswersView: UIViewRepresentable {
    let answers: Answers
    let turns: [Turn]
    let busy: Bool
    func makeUIView(context: Context) -> WKWebView {
        answers.web.alpha = 1
        answers.web.isUserInteractionEnabled = true
        return answers.web
    }
    func updateUIView(_ web: WKWebView, context: Context) { answers.show(turns, busy: busy) }
}

/// Lives as long as the notebook is open, so the panel opens with everything in it.
@MainActor @Observable
final class Answers: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    /// How long they have become.
    private(set) var long = 0.0
    @ObservationIgnored let web = WKWebView()
    @ObservationIgnored private var turns: [Turn] = []
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var ready = false
    @ObservationIgnored private var sent: [UUID: String] = [:]
    /// So many of the first questions are put away.
    @ObservationIgnored private var first = 0

    override init() {
        super.init()
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.configuration.userContentController.add(Ear(self), name: "long")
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

    /// The first time a web page is shown takes a while. It happens here, out of sight, before anything is asked.
    func warm() {
        guard web.superview == nil, let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        web.frame = CGRect(x: 0, y: 0, width: 340, height: 200)
        web.alpha = 0.01
        web.isUserInteractionEnabled = false
        window.insertSubview(web, at: 0)
    }

    /// Shows only the questions from this one on.
    func only(from index: Int) {
        first = index
        if ready { web.evaluateJavaScript("only(\(index))") }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if let height = message.body as? Double, height != long { long = height }
    }

    /// The page holds on to whoever listens to it. This one lets go of the answers.
    private final class Ear: NSObject, WKScriptMessageHandler {
        weak var answers: Answers?
        init(_ answers: Answers) { self.answers = answers }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { answers?.userContentController(controller, didReceive: message) }
    }

    private func run(_ name: String, _ values: [String]) {
        guard let data = try? JSONEncoder().encode(values), let list = String(data: data, encoding: .utf8) else { return }
        web.evaluateJavaScript("\(name)(...\(list))")
    }

    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        show(turns, busy: busy)
        only(from: first)
    }

    func webViewWebContentProcessDidTerminate(_ web: WKWebView) { load() }
}
