import Observation
import SwiftUI
import WebKit

/// Questions and answers: a card that floats over the page. It can be moved by its top, and it
/// grows with the answer until its lower corner is dragged. On a phone it is a sheet.
struct AskPanel: View {
    let id: UUID
    let desk: Desk
    let chat: Chat
    /// The room it may be moved in; nil in a sheet.
    let area: CGSize?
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
    /// What goes along with a question, by name.
    @State private var known: [String] = []
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @State private var hasKey = Key.saved != nil

    var body: some View {
        Group {
            if let area { card(area) } else { content.background(Color(.systemBackground)) }
        }
        .sheet(isPresented: $settings, onDismiss: { hasKey = Key.saved != nil }) { SettingsView() }
        .sheet(isPresented: $course, onDismiss: { known = along.names }) { CourseView(notebook: id) }
        .onAppear { known = along.names }
        .onDisappear { voice.cancel() }
    }

    /// The card, where it was left and as large as it was pulled.
    private func card(_ area: CGSize) -> some View {
        let spot = spot(area), wide = min(desk.panelSize.width, area.width - 24)
        let high: CGFloat? = fixed ? min(desk.panelSize.height, area.height - 24) : nil
        let room: CGFloat = fixed ? area.height : max(min(area.height * 0.72, area.height - spot.y - 12), 260)
        return content
            .frame(width: wide, height: high)
            .background { if #unavailable(iOS 26) { Color(.systemBackground).opacity(0.7) } }
            .clipShape(shape)
            .modifier(Glass(shape: shape))
            .overlay { shape.strokeBorder(.black.opacity(0.07)) }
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
    private var fixed: Bool { area != nil && desk.panelSize.height > 0 && (pulled || !chat.turns.isEmpty) }

    /// Where its upper left corner is. Wherever it was moved, a part of its top stays in reach,
    /// and while something is typed all of it is there.
    private func spot(_ area: CGSize) -> CGPoint {
        let wide = min(desk.panelSize.width, area.width - 24)
        guard let at = desk.panelAt else { return CGPoint(x: desk.panelLeft ? 12 : area.width - wide - 12, y: 12) }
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
            if let area { top.highPriorityGesture(move(area)) } else { top }
            if area == nil || !chat.turns.isEmpty {
                AnswersView(answers: chat.answers, turns: chat.turns, busy: chat.busy)
                    .frame(minHeight: 90, maxHeight: area == nil || fixed ? .infinity : max(chat.answers.long, 90))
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
        .overlay(alignment: .top) { if area != nil { Capsule().fill(.primary.opacity(0.2)).frame(width: 38, height: 5).padding(.top, 5) } }
        .contentShape(Rectangle())
        .accessibilityIdentifier("top")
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
        .padding(12)
    }

    /// Where the question is typed, or while it is spoken, how it sounds.
    private var field: some View {
        let filling = fixed && chat.turns.isEmpty
        return HStack(alignment: .bottom, spacing: 0) {
            switch voice.state {
            case .off:
                TextField("Type or say your question", text: $text, axis: .vertical)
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
        .background(.black.opacity(0.05), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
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
            chat.ask(Turn(text: typed, part: desk.circled?.part), page: desk.circled?.page ?? desk.picture(), along: along.texts)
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
