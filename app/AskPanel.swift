import Observation
import SwiftUI
import WebKit

/// Questions and answers. Beside the page they are a column on the right, which the page makes room for. Over the page
/// they are a window: it is moved by its top, and grows with the answer until its corner is dragged. On a phone they
/// are the line to type in, at the bottom, and the answers grow above it.
struct AskPanel: View {
    enum Form { case column, window, low }
    let id: UUID
    let desk: Desk
    let chat: Chat
    let form: Form
    /// The room there is, and how much of it the buttons at the upper left and right take.
    let area: CGSize
    var under: [Dock: Double] = [:]
    /// The keyboard is up.
    var typing = false
    /// The window is wide enough for a column beside the page.
    var roomy = false
    /// The window as it is, and as it was when its corner or its top was taken.
    @State private var size = CGSize.zero
    @State private var start: CGRect?
    /// The corner was dragged since the window was opened.
    @State private var pulled = false
    /// How much of its height is above the answers, and below them.
    @State private var above = 48.0
    @State private var below = 112.0
    /// How wide the column was when its edge was taken.
    @State private var width: Double?
    @State private var settings = false
    @State private var course = false
    @State private var clearing = false
    /// On a phone: the answers are out, and as high as they may be.
    @State private var open = CommandLine.arguments.contains("earlier")
    @State private var tall = CommandLine.arguments.contains("earlier")
    /// How far its top is being pulled.
    @State private var pull = 0.0
    @Doer(.answers) private var doer
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading

    var body: some View {
        Group {
            switch form {
            case .column: column
            case .window: window
            case .low: bar
            }
        }
        // Where to open can be changed there too.
        .sheet(isPresented: $settings, onDismiss: { desk.stand(beside: Desk.besides) }) { AISheet().environment(reading) }
        .sheet(isPresented: $course, onDismiss: learn) { CourseView(notebook: id).environment(store) }
        .alert("Clear the chat?", isPresented: $clearing) {
            Button("Clear", role: .destructive) { chat.clear() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The questions and answers of this notebook are deleted.") }
        .onAppear {
            // On a phone only what is asked from now on is out, or the answer that is still coming.
            let coming = form == .low && chat.busy
            chat.answers.only(from: form == .low && !CommandLine.arguments.contains("earlier") ? chat.turns.count - (coming ? 1 : 0) : 0)
            if coming { open = true }
        }
    }

    private func learn() { chat.knows = Shelf.along(id, at: desk.at, store, cloud, reading).names }

    // MARK: Beside the page

    private var column: some View {
        VStack(spacing: 0) {
            top.padding(.top, 2)
            Divider().opacity(0.7)
            if chat.turns.isEmpty { ViewThatFits(in: .vertical) { hint; Color.clear } } else { answers.frame(maxWidth: .infinity, maxHeight: .infinity) }
            foot
        }
        .background { Color.card.ignoresSafeArea() }
        .overlay(alignment: .leading) { Rectangle().fill(.primary.opacity(0.14)).frame(width: 0.5).ignoresSafeArea().allowsHitTesting(false) }
        .overlay(alignment: .leading) { edge }
    }

    /// Its left edge can be dragged. The page follows when it is let go.
    private var edge: some View {
        Capsule().fill(.primary.opacity(0.22)).frame(width: 4, height: 36)
            .frame(width: 26, height: 110).contentShape(Rectangle())
            .offset(x: -8)
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { drag in
                        let first = width ?? desk.column
                        (width, desk.pulling) = (first, true)
                        desk.column = min(max(first - drag.translation.width, Self.least), max(area.width * 0.6, Self.least))
                    }
                    .onEnded { _ in (width, desk.pulling) = (nil, false) }
            )
            .accessibilityElement()
            .accessibilityLabel("Resize")
            .accessibilityIdentifier("edge")
    }

    /// The narrowest it can be, and what stays for the page.
    static let least = 300.0
    static let page = 480.0

    /// Before anything was asked.
    private var hint: some View {
        VStack(spacing: 10) {
            Mark(.answers, size: 38).foregroundStyle(.secondary)
            Text("Ask about this page").font(.title3.weight(.semibold))
            Text("Or circle a part with the pen and tap it.").font(.subheadline).foregroundStyle(.secondary)
            Button("Add instructions") { course = true }.font(.subheadline).padding(.top, 4)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 270)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .asRead()
    }

    // MARK: On a phone

    private var bar: some View {
        VStack(spacing: 0) {
            Capsule().fill(.primary.opacity(0.2)).frame(width: 36, height: 5)
                .frame(maxWidth: .infinity).frame(height: open ? 20 : 14)
                .contentShape(Rectangle().inset(by: -8))
                .accessibilityElement().accessibilityLabel("Answers").accessibilityIdentifier("grip")
            if open { answers.frame(height: max(min(chat.answers.long, high) - pull, 40)) }
            foot
        }
        .background(Color.card)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.12)) }
        .background { shape.fill(Color.card).shadow(color: .black.opacity(0.2), radius: 18, y: 5) }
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
    private var high: CGFloat { max(area.height * (tall ? 0.8 : 0.5) - 70, 120) }

    /// Brings back what was asked before.
    private func earlier() {
        chat.answers.only(from: 0)
        (open, tall) = (true, true)
    }

    // MARK: Over the page

    /// The window, where it was left and as large as it was pulled.
    private var window: some View {
        let spot = spot, wide = min(desk.panelSize.width, area.width - 24)
        // While something is typed, a window that was moved goes up as far as its height needs. So its height must not go by
        // where it is then: each would change the other, and it would shrink step by step.
        let least = typing && desk.panelAt != nil ? 4 : spot.y
        let room = fixed ? min(desk.panelSize.height, area.height - 24) : max(min(area.height * 0.72, area.height - least - 12), 260)
        // The answers are always as high as they may become, and only so much of them is uncovered: resized with every
        // line that comes, they would halt.
        let most = max(room - above - below, 40)
        return VStack(spacing: 0) {
            top.highPriorityGesture(move).onGeometryChange(for: Double.self) { $0.size.height } action: { above = $0 }
            if !chat.turns.isEmpty {
                answers.frame(height: most).frame(height: fixed ? most : min(max(chat.answers.long, 40), most), alignment: .top).clipped()
            } else if fixed { ViewThatFits(in: .vertical) { hint; Color.clear } }
            foot.onGeometryChange(for: Double.self) { $0.size.height } action: { below = $0 }
        }
        .frame(width: wide, height: fixed ? room : nil)
        .background(Color.card)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.12)) }
        // Of the shape alone: that of all that is in it would be worked out anew whenever something moves.
        .background { shape.fill(Color.card).shadow(color: .black.opacity(0.22), radius: 22, y: 8) }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .overlay(alignment: left ? .bottomLeading : .bottomTrailing) { corner }
        .covers(desk, "answers")
        .offset(x: spot.x, y: spot.y)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.smooth(duration: 0.3), value: chat.answers.long)
        .animation(.smooth(duration: 0.3), value: chat.turns.isEmpty)
    }

    /// The corner was dragged. Before the first question that counts only while the window stays open:
    /// an empty one needs little room.
    private var fixed: Bool { desk.panelSize.height > 0 && (pulled || !chat.turns.isEmpty) }

    /// Where its upper left corner is. Wherever it was moved, a part of its top stays in reach, and while something is
    /// typed all of it is there. Once the iPad is turned it stays at its side, with nothing of it cut off.
    private var spot: CGPoint {
        let wide = min(desk.panelSize.width, area.width - 24)
        guard let at = desk.panelAt else {
            // Beside the tools, where they are on the same side.
            let side: Dock = desk.panelLeft ? .left : .right, edge = 12 + (desk.dock == side ? desk.bar + 4 : 0)
            return CGPoint(x: desk.panelLeft ? edge : area.width - wide - edge, y: 12 + (under[side] ?? 0))
        }
        let was = desk.panelIn, turned = abs(was - area.width) > 1
        // Who had pushed most of it out of sight finds it so.
        let whole = turned && (was == 0 || min(at.x + wide, was) - max(at.x, 0) > wide * 0.6), part = whole ? wide + 8 : 120
        let x = turned && was > 0 && at.x + wide / 2 > was / 2 ? at.x + area.width - was : at.x
        let high = !whole ? 52 : fixed ? min(desk.panelSize.height, area.height - 24) : 260
        let low = typing ? area.height - size.height - 8 : area.height - high - 12
        return CGPoint(x: min(max(x, part - wide), area.width - part), y: max(min(at.y, low), 4))
    }

    private func put(_ at: CGPoint) { (desk.panelAt, desk.panelIn) = (at, area.width) }

    /// Whether it is resized at the lower left: the corner that is further from the edge of the screen.
    private var left: Bool {
        // It doesn't change sides while it is held.
        if let start { return start.midX >= area.width / 2 }
        return spot.x + size.width / 2 >= area.width / 2
    }

    /// Taken by its top, it goes wherever it is dragged.
    private var move: some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .global)
            .onChanged { drag in
                let first = start ?? CGRect(origin: spot, size: size)
                start = first
                put(CGPoint(x: first.minX + drag.translation.width, y: first.minY + drag.translation.height))
            }
            .onEnded { _ in
                put(spot)
                start = nil
                desk.keepPanel()
            }
    }

    /// The mark in the lower corner, as on a window.
    private var corner: some View {
        let left = left
        return Circle().trim(from: left ? 0.29 : 0.04, to: left ? 0.46 : 0.21)
            .stroke(Color(white: 0.6), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .frame(width: 40, height: 40)
            .padding(6)
            .contentShape(.interaction, Path(CGRect(x: left ? -14 : 24, y: 24, width: 42, height: 42)))
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        let first = start ?? CGRect(origin: spot, size: size)
                        (start, pulled) = (first, true)
                        let left = first.midX >= area.width / 2
                        let wide = min(max(first.width + (left ? -1 : 1) * drag.translation.width, 300), area.width - 24)
                        desk.panelSize = CGSize(width: wide, height: min(max(first.height + drag.translation.height, 220), area.height - 24))
                        // The other side stays where it is.
                        if desk.panelAt != nil { put(CGPoint(x: left ? first.maxX - wide : first.minX, y: first.minY)) }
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

    /// Who answers, and what can be done with the chat.
    private var top: some View {
        HStack(spacing: 0) {
            Menu { choices } label: {
                HStack(spacing: 10) {
                    Mark(.answers, size: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(doer.name).font(.headline)
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                        }
                        if !chat.knows.isEmpty { Text("Knows \(chat.knows.formatted(.list(type: .and)))").font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                }
                .frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(doer.name)
            Spacer(minLength: 0)
            if roomy {
                sign(form == .column ? "Over the page" : "Beside the page", form == .column ? "macwindow" : "sidebar.right") { desk.stand(beside: form != .column) }
            }
            sign("Close", "xmark") { desk.togglePanel() }
        }
        .padding(.leading, 16).padding(.trailing, 6)
        .overlay(alignment: .top) { if form == .window { Capsule().fill(.primary.opacity(0.2)).frame(width: 38, height: 5).padding(.top, 5) } }
        .contentShape(Rectangle())
        .accessibilityIdentifier("top")
        .asRead()
    }

    private func sign(_ name: LocalizedStringKey, _ symbol: String, _ act: @escaping () -> Void) -> some View {
        Button(name, systemImage: symbol, action: act)
            .labelStyle(.iconOnly).font(.system(size: 16, weight: .semibold)).foregroundStyle(.secondary)
            .frame(width: 42, height: 44).contentShape(Rectangle())
            .buttonStyle(.plain)
    }

    @ViewBuilder private var choices: some View {
        let able = Helper.able
        if able.count > 1 {
            Picker("Answers come from", selection: Binding { doer.helper } set: { Helper.answers = $0 }) {
                ForEach(able) { one in Label(one.name, image: "Own").tag(one) }
            }
            .pickerStyle(.inline)
        }
        Section {
            Button("Instructions", systemImage: "list.clipboard") { course = true }
            Button("AI settings", systemImage: "gearshape") { settings = true }
        }
        if !chat.turns.isEmpty { Section { Button("Clear the chat", systemImage: "trash", role: .destructive) { clearing = true } } }
    }

    private var answers: some View {
        AnswersView(answers: chat.answers, turns: chat.turns, busy: chat.busy, doing: chat.doing, desk: form == .window ? desk : nil)
    }

    @ViewBuilder private var foot: some View {
        if doer.ready {
            VStack(spacing: 0) {
                if !chat.deeds.isEmpty { DeedList(chat: chat).padding(.top, 10) }
                if !chat.busy, desk.circled != nil || chat.turns.isEmpty { ideas }
                Question(desk: desk, chat: chat, low: form == .low, earlier: form == .low && !open && !chat.turns.isEmpty ? { withAnimation(.smooth(duration: 0.3)) { earlier() } } : nil, terms: { terms }, send: send)
            }
            .asRead()
        } else {
            VStack(spacing: 12) {
                Text("Add an API key, or download a free AI.").multilineTextAlignment(.center)
                Button { settings = true } label: { Text("Set it up").modifier(OnAccent()) }.buttonStyle(.borderedProminent)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    /// Questions that are asked with one tap.
    private var ideas: some View {
        let whole = desk.circled == nil
        let all = whole ? [String(localized: "Explain this page"), String(localized: "Find my mistakes"), String(localized: "Quiz me on it")] : [String(localized: "Explain this"), String(localized: "Is this right?"), String(localized: "Solve this")]
        return ScrollView(.horizontal) {
            HStack(spacing: 7) {
                ForEach(all, id: \.self) { one in
                    idea(one) { send(one) }
                    // This one takes minutes, and remarks belong to it: it is written down first, and not asked yet.
                    // Nobody would look for it at the end of the row, out of sight.
                    if whole, one == all[0], !Job.answers.model.here, !store.boards.contains(id), !store.canvases.contains(id) {
                        idea(String(localized: "Type up the notebook")) { chat.offer = String(localized: "Type up this whole notebook and save it in its folder.") }
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        .scrollIndicators(.hidden)
        .padding(.top, form == .low ? 2 : 10)
    }

    private func idea(_ words: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(words).font(.subheadline).lineLimit(1).padding(.horizontal, 13).frame(height: 34)
                .background(.primary.opacity(0.06), in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Words that are likely to come up: names, and what the pages are about.
    private var terms: [String] {
        let pages = reading.texts[id]?.values.flatMap { $0.about.split(separator: "|").last?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? [] } ?? []
        return store.path(store[id]?.folder).map(\.name) + pages
    }

    private func send(_ words: String) {
        guard !chat.busy, !words.isEmpty || desk.circled != nil else { return }
        // The list that goes along and what is done with it have the same tags.
        let shelf = Shelf(store: store, cloud: cloud, reading: reading, id: id)
        let circled = desk.circled, along = shelf.along(at: desk.at, for: words), page = circled?.page ?? desk.picture(), sight = circled.map(\.sight) ?? desk.sight()
        chat.knows = along.names
        desk.circled = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if form == .low, !open {
            chat.answers.only(from: chat.turns.count)
            withAnimation(.smooth(duration: 0.3)) { open = true }
        }
        Task { chat.ask(Turn(text: words, part: await circled?.part.value), page: page, sight: sight, along: along.texts, shelf: shelf) }
    }
}

/// The line to type a question in, or to say it. It keeps what is typed to itself: nothing else has to be drawn again
/// with every letter.
private struct Question: View {
    let desk: Desk
    let chat: Chat
    let low: Bool
    /// Brings back what was asked before.
    let earlier: (() -> Void)?
    let terms: () -> [String]
    let send: (String) -> Void
    @State private var text: String
    @FocusState private var writing: Bool
    @State private var voice = Voice()
    /// What was circled, small.
    @State private var circled: UIImage?

    init(desk: Desk, chat: Chat, low: Bool, earlier: (() -> Void)?, terms: @escaping () -> [String], send: @escaping (String) -> Void) {
        (self.desk, self.chat, self.low, self.earlier, self.terms, self.send) = (desk, chat, low, earlier, terms, send)
        // What was typed before the answers were closed or put somewhere else.
        _text = State(initialValue: chat.draft)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 6) {
                if let earlier {
                    Button("Earlier answers", systemImage: "clock.arrow.circlepath", action: earlier)
                        .labelStyle(.iconOnly).font(.system(size: 18, weight: .medium)).foregroundStyle(.secondary)
                        .frame(width: 36, height: 44).contentShape(Rectangle())
                }
                VStack(alignment: .leading, spacing: 0) {
                    if desk.circled != nil { part.padding([.top, .leading], 10) }
                    line
                }
                .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.primary.opacity(0.1)) }
            }
            if let trouble = voice.trouble { Text(trouble).font(.footnote).foregroundStyle(.red).padding(.horizontal, 6) }
        }
        .buttonStyle(.plain)
        .padding(low ? 10 : 12).padding(.top, low ? -4 : -2)
        .task(id: desk.circled?.id) {
            circled = nil
            guard let data = await desk.circled?.part.value else { return }
            circled = await UIImage(data: data)?.byPreparingThumbnail(ofSize: Self.small(data))
        }
        .onChange(of: text) { chat.draft = text }
        .onChange(of: chat.offer) {
            guard let offer = chat.offer else { return }
            chat.offer = nil
            text = offer + " "
            writing = true
        }
        .onDisappear { voice.cancel() }
    }

    /// The size of its picture where it is shown, with enough dots.
    private static func small(_ data: Data) -> CGSize {
        let size = UIImage(data: data)?.size ?? CGSize(width: 1, height: 1), part = min(480 / max(size.width, 1), 192 / max(size.height, 1), 1)
        return CGSize(width: max(size.width * part, 1), height: max(size.height * part, 1))
    }

    private var part: some View {
        // It has a size of its own. One that only may not be larger is pressed down to nothing where there is little room.
        let whole = circled?.size ?? CGSize(width: 90, height: 64), fit = min(160 / max(whole.width, 1), 64 / max(whole.height, 1))
        return Group {
            if let circled { Image(uiImage: circled).resizable().scaledToFill() } else { Color.white.overlay { ProgressView().environment(\.colorScheme, .light) } }
        }
        .frame(width: max(whole.width * fit, 36), height: max(whole.height * fit, 28))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.primary.opacity(0.12)) }
        .overlay(alignment: .topTrailing) {
            Button("Remove", systemImage: "xmark.circle.fill") { desk.circled = nil }
                .labelStyle(.iconOnly).symbolRenderingMode(.palette).foregroundStyle(.white, .gray).font(.system(size: 18))
                .frame(width: 36, height: 36).contentShape(Rectangle()).offset(x: 16, y: -14)
        }
    }

    private var line: some View {
        HStack(alignment: .bottom, spacing: 0) {
            switch voice.state {
            case .off:
                TextField("Type or say your question", text: $text, axis: .vertical)
                    .lineLimit(1...8)
                    .focused($writing)
                    .padding(.leading, 15).padding(.vertical, 11)
                    .contentShape(Rectangle())
                    .onTapGesture { writing = true }
                    .accessibilityIdentifier("type")
                button("Say it", "mic.fill", 17) { Task { await voice.start(terms()) } }.foregroundStyle(.secondary)
            case .listening:
                button("Cancel", "xmark", 14) { voice.cancel() }.foregroundStyle(.secondary)
                Waves(levels: voice.levels).frame(maxWidth: .infinity).frame(height: 44)
                button("Write it down", "checkmark", 17) { Task { await listen() } }
            case .writing:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Writing it down…").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            if chat.busy {
                button("Stop", "stop.circle.fill", 31) { chat.stop() }.foregroundStyle(.tint)
            } else if voice.state == .listening || voice.state == .off && (!typed.isEmpty || desk.circled != nil) {
                button("Send", "arrow.up.circle.fill", 31, act: go).foregroundStyle(.tint)
                    .keyboardShortcut(.return, modifiers: .command)
                    .accessibilityIdentifier("send")
            }
        }
    }

    private func button(_ name: LocalizedStringKey, _ symbol: String, _ size: Double, act: @escaping () -> Void) -> some View {
        Button(name, systemImage: symbol, action: act)
            .labelStyle(.iconOnly).font(.system(size: size, weight: .semibold))
            .frame(width: 42, height: 44).contentShape(Rectangle())
    }

    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Puts what was said behind what is there already.
    private func listen() async {
        if let said = await voice.finish(terms()) { text = typed.isEmpty ? said : typed + " " + said }
    }

    private func go() {
        Task {
            if voice.state == .listening { await listen() }
            guard !typed.isEmpty || desk.circled != nil else { return }
            let words = typed
            text = ""
            send(words)
        }
    }
}

/// How loud the voice is, as bars that wander to the left.
struct Waves: View {
    let levels: [Double]

    var body: some View {
        GeometryReader { proxy in
            let count = max(Int((proxy.size.width - 8) / 6), 1)
            HStack(spacing: 3) {
                ForEach(0..<count, id: \.self) { index in
                    let at = index - (count - levels.count)
                    Capsule().fill(Color.vivid.opacity(at < 0 ? 0.25 : 1))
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

struct AnswersView: UIViewRepresentable {
    let answers: Answers
    let turns: [Turn]
    let busy: Bool
    let doing: String?
    /// They lie over this one's page, and the pen writes through them.
    let desk: Desk?

    /// The page of the answers stays the same, while the views around it come and go. The last one that came has it.
    func makeUIView(context: Context) -> UIView {
        let shell = Shell()
        answers.shell = shell
        return shell
    }

    func updateUIView(_ view: UIView, context: Context) {
        let web = answers.web
        guard answers.shell === view else { return }
        if web.superview !== view {
            web.alpha = 1
            web.isUserInteractionEnabled = true
            view.addSubview(web)
            view.setNeedsLayout()
        }
        answers.write(on: desk)
        answers.show(turns, busy: busy, doing: doing)
    }

    private final class Shell: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.width > 0, bounds.height > 0 { for view in subviews { view.frame = bounds } }
        }
    }
}

/// Lives as long as the notebook is open, so the panel opens with everything in it.
@MainActor @Observable
final class Answers: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    /// How long they have become.
    private(set) var long = 0.0
    @ObservationIgnored let web = WKWebView()
    /// Where they are shown now.
    @ObservationIgnored weak var shell: UIView?
    @ObservationIgnored private var turns: [Turn] = []
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var doing: String?
    @ObservationIgnored private var ready = false
    /// What the page has got of each answer: how much of it, and what else is said about it.
    @ObservationIgnored private var sent: [UUID: Sent] = [:]
    private struct Sent: Equatable { var length = -1, waiting = false, trouble: String?, doing: String? }
    /// Lets the pen write through the window, onto the pages below it.
    @ObservationIgnored private let follower = Follower()
    @ObservationIgnored private weak var below: Desk?
    @ObservationIgnored private var touched: [Touched] = []
    @ObservationIgnored private var wrote = Date.distantPast
    /// So many of the first questions are put away.
    @ObservationIgnored private var first = 0
    @ObservationIgnored private var bare = false

    override init() {
        super.init()
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.configuration.userContentController.add(Ear(self), name: "long")
        follower.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        follower.isEnabled = false
        web.addGestureRecognizer(follower)
        load()
    }

    /// The notebook was closed. The web page is taken out of the window, where it may lie by itself.
    func leave() { web.removeFromSuperview() }

    /// Over the page, the pen writes through the answers onto what is below them. Its line is seen as a trace.
    func write(on desk: Desk?) {
        guard follower.isEnabled != (desk != nil) || below !== desk else { return }
        (follower.isEnabled, below) = (desk != nil, desk)
        // Then it doesn't scroll them.
        let types: [UITouch.TouchType] = desk == nil ? [.direct, .indirectPointer, .pencil] : [.direct, .indirectPointer]
        web.scrollView.panGestureRecognizer.allowedTouchTypes = types.map { NSNumber(value: $0.rawValue) }
        follower.begins = { [weak self, weak desk] touch in
            self?.touched = []
            guard let desk, desk.traces(touch, through: true) else { return false }
            desk.strip.hold(true)
            desk.strip.traced = true
            return true
        }
        follower.goes = { [weak self, weak desk] touches in
            self?.touched += touches
            desk?.trace.go(touches)
        }
        follower.ends = { [weak self, weak desk] whole in
            desk?.trace.end()
            desk?.strip.traced = false
            desk?.strip.hold(false)
            guard let self, whole, let first = self.touched.first else { return }
            // A dot belongs to what was written just before it. Alone it is only a tap.
            let line = self.touched.contains { hypot($0.at.x - first.at.x, $0.at.y - first.at.y) > 4 }
            guard line || Date.now.timeIntervalSince(self.wrote) < 1.5 else { return }
            self.wrote = .now
            desk?.strip.write(self.touched)
        }
    }

    private func load() {
        ready = false
        sent = [:]
        guard let page = Bundle.main.url(forResource: "answers", withExtension: "html") else { return }
        web.loadFileURL(page, allowingReadAccessTo: page)
    }

    /// Sends only what changed: pictures once, the growing answer each time.
    func show(_ turns: [Turn], busy: Bool, doing: String? = nil) {
        (self.turns, self.busy, self.doing) = (turns, busy, doing)
        guard ready else { return }
        if turns.isEmpty, !sent.isEmpty {
            (sent, first) = ([:], 0)
            run("wipe", [])
        }
        for turn in turns {
            if sent[turn.id] == nil {
                run("question", [turn.id.uuidString, turn.text, turn.part?.base64EncodedString() ?? "", turn.hand?.base64EncodedString() ?? ""])
            }
            let waiting = busy && turn.id == turns.last?.id
            let state = Sent(length: turn.answer.utf8.count, waiting: waiting, trouble: turn.trouble, doing: waiting ? doing : nil)
            if sent[turn.id] != state {
                run("answer", [turn.id.uuidString, turn.answer, turn.trouble ?? "", waiting ? "1" : "", state.doing ?? ""])
                sent[turn.id] = state
            }
        }
    }

    /// The first time a web page is shown takes a while. It happens here, out of sight, before anything is asked.
    func warm() {
        guard web.superview == nil, let window = Front.window else { return }
        web.frame = CGRect(x: 0, y: 0, width: 340, height: 200)
        web.alpha = 0.01
        web.isUserInteractionEnabled = false
        window.insertSubview(web, at: 0)
    }

    /// Shows only the questions from this one on. `bare`: only their answers.
    func only(from index: Int, bare: Bool = false) {
        (first, self.bare) = (index, bare)
        if ready { web.evaluateJavaScript("only(\(index),\(bare))") }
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
        run("speak", [String(localized: "The whole page")])
        show(turns, busy: busy, doing: doing)
        only(from: first, bare: bare)
    }

    func webViewWebContentProcessDidTerminate(_ web: WKWebView) { load() }
}
