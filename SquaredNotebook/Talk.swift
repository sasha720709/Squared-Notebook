import SwiftUI

/// On an iPhone: one request, typed or said, from the round button at the lower right of the home screen. An AI that
/// can use the app does it. Without one, or with the one on this device, which can't, the same button searches.
@MainActor @Observable
final class Talk {
    static let shared = Talk()
    /// The card is there.
    private(set) var open = false
    /// The finger is still on the button, and what is said now is sent when it is lifted.
    private(set) var held = false
    /// What was asked last is on the card, and not only the line to type in.
    private(set) var out = false
    /// The answer came while the card was away.
    private(set) var unread = false
    /// The keyboard comes with the card.
    @ObservationIgnored private(set) var types = false
    var text = ""
    let voice = Voice()
    let chat = Chat()
    @ObservationIgnored private var last = Date.distantPast

    private init() { chat.away = { [weak self] in self?.open == false } }

    /// Whether the one who answers can find, open and move things.
    static var able: Bool { Job.answers.ready && !Job.answers.model.here }

    func show(typing: Bool = false) {
        types = typing && !chat.busy && !unread
        if unread || chat.busy { out = true }
        withAnimation(.smooth(duration: 0.3)) { (open, unread) = (true, false) }
    }

    /// What is being done goes on without it.
    func close() {
        voice.cancel()
        withAnimation(.smooth(duration: 0.3)) { (open, held) = (false, false) }
        if !chat.busy { out = false }
    }

    func ended() { if !open, chat.turns.last?.trouble != nil || chat.turns.last?.answer.isEmpty == false { unread = true } }

    // MARK: Holding the button

    func hold() {
        // One thing after the other: what is being done can be seen and stopped.
        guard !chat.busy else { return show() }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        (out, held) = (false, true)
        show()
        Task { await voice.start() }
    }

    /// The finger was lifted. The first time, iOS asks for the microphone in between: then the card stays, and goes on
    /// listening until it is told to send.
    func letGo(_ terms: [String]) async -> String? {
        withAnimation(.smooth(duration: 0.3)) { held = false }
        return voice.state == .listening ? await voice.finish(terms) : nil
    }

    // MARK: Asking

    func ask(_ words: String, in folder: UUID?, _ store: Store, _ cloud: Cloud, _ reading: Reading) {
        guard !chat.busy, !words.isEmpty else { return }
        var shelf = Shelf(store: store, cloud: cloud, reading: reading, id: nil)
        (shelf.spot, shelf.dated) = (folder, true)
        // What was said a while ago has nothing to do with it any more.
        let alone = Date.now.timeIntervalSince(last) > 600
        last = .now
        chat.answers.only(from: chat.turns.count)
        chat.ask(Turn(text: words), page: nil, along: [shelf.surroundings], shelf: shelf, alone: alone)
        withAnimation(.smooth(duration: 0.3)) { out = true }
    }
}

/// The button, and the card that comes out of it, over the files.
struct TalkLayer: View {
    /// The folder that is on the screen.
    let folder: UUID?
    /// No other folder lies over this one.
    let front: Bool
    /// Something else is going on: things are selected or searched.
    let busy: Bool
    let search: (String?) -> Void
    let follow: (Goal) -> Void
    private var talk: Talk { .shared }
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @Doer(.answers) private var doer
    @GestureState private var touch: CGSize?
    private enum Press { case none, down, long }
    @State private var press = Press.none
    @State private var timer: Task<Void, Never>?

    private var able: Bool { doer.ready && Talk.able }
    /// The finger was moved away from the button: nothing is sent then.
    private var leaving: Bool { touch.map(Self.far) ?? false }
    private static func far(_ way: CGSize) -> Bool { hypot(way.width, way.height) > 90 }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if front, talk.open {
                Color.black.opacity(0.16).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { talk.close() }
                    .accessibilityLabel("Close").accessibilityAddTraits(.isButton).transition(.opacity)
                card.padding(.horizontal, 8).padding(.bottom, talk.held ? 92 : 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            // It stays while the finger is on it, or that would be lost.
            if front, !busy, !talk.open || talk.held || press != .none { button.transition(.scale(scale: 0.6).combined(with: .opacity)) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .animation(.glide, value: busy)
        .onChange(of: talk.chat.goal) {
            guard front, let goal = talk.chat.goal else { return }
            talk.chat.goal = nil
            // Whoever has put the card away is doing something else by now.
            guard talk.open else { return }
            talk.close()
            follow(goal)
        }
        .onChange(of: talk.chat.busy) { if front || !talk.open, !talk.chat.busy { talk.ended() } }
    }

    // MARK: The button

    private var button: some View {
        Group {
            if talk.held { Image(systemName: leaving ? "xmark" : "mic.fill").font(.system(size: 24, weight: .medium)) }
            else if talk.chat.busy { ProgressView() }
            else if able { Mark(.answers, size: 32) }
            else { Image(systemName: "magnifyingglass").font(.system(size: 23, weight: .medium)) }
        }
        .foregroundStyle(Color.sign)
        .frame(width: 62, height: 62).contentShape(Circle())
        .modifier(Glass(shape: Circle(), lively: true))
        .overlay(alignment: .topTrailing) { if talk.unread { Circle().fill(Color.vivid).frame(width: 13, height: 13).offset(x: -3, y: 3) } }
        .scaleEffect(talk.held ? 1.2 : press == .down ? 0.92 : 1)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: press)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: talk.held)
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).updating($touch) { drag, way, _ in way = drag.translation }.onEnded { up($0.translation) })
        .onChange(of: touch != nil) { _, on in
            // The system can take a touch away, and then nobody says that it has ended.
            if on { down() } else { Task { lost() } }
        }
        .padding(.trailing, 20).padding(.bottom, Home.shared.word == nil ? 14 : 84)
        .animation(.glide, value: Home.shared.word?.id)
        .accessibilityElement()
        .accessibilityLabel(able ? Text("Ask the AI") : Text("Search"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tap() }
        .accessibilityAction(named: Text("Say it")) {
            talk.show()
            Task { await talk.voice.start() }
        }
        .accessibilityIdentifier("talk")
    }

    private func down() {
        guard press == .none else { return }
        press = .down
        timer = Task {
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled, press == .down else { return }
            press = .long
            talk.hold()
        }
    }

    private func up(_ way: CGSize) {
        let was = press
        timer?.cancel()
        press = .none
        switch was {
        case .none: break
        case .down: if !Self.far(way) { tap() }
        case .long:
            guard talk.held else { return }
            if Self.far(way) { return talk.close() }
            Task { if let said = await talk.letGo(terms) { send(said) } }
        }
    }

    private func lost() {
        guard press != .none else { return }
        timer?.cancel()
        press = .none
        guard talk.held else { return }
        if talk.voice.state == .listening { talk.close() } else { Task { _ = await talk.letGo([]) } }
    }

    private func tap() { if able || talk.chat.busy || talk.unread { talk.show(typing: true) } else { search(nil) } }

    // MARK: The card

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous), chat = talk.chat
        return VStack(spacing: 0) {
            if talk.held {
                VStack(spacing: 6) {
                    Waves(levels: talk.voice.levels).frame(height: 44).opacity(leaving ? 0.3 : 1)
                    Text(leaving ? "Let go to cancel." : "Let go when you are done. Slide away to cancel.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    if let trouble = talk.voice.trouble { Text(trouble).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center) }
                }
                .padding(16).frame(maxWidth: .infinity)
            } else {
                if talk.out {
                    AnswersView(answers: chat.answers, turns: chat.turns, busy: chat.busy, doing: chat.doing, desk: nil)
                        .frame(height: max(min(chat.answers.long, 340), 40)).padding(.top, 6)
                    if !chat.deeds.isEmpty { DeedList(chat: chat).padding(.top, 6) }
                }
                TalkLine(talk: talk, able: able, terms: { terms }, send: send)
            }
        }
        .background(Color.card)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.12)) }
        .background { shape.fill(Color.card).shadow(color: .black.opacity(0.2), radius: 18, y: 5) }
        .frame(maxWidth: 560).frame(maxWidth: .infinity)
        .animation(.smooth(duration: 0.3), value: chat.answers.long)
        .accessibilityElement(children: .contain)
    }

    private func send(_ words: String) {
        guard !words.isEmpty else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if able { return talk.ask(words, in: folder, store, cloud, reading) }
        talk.close()
        search(words)
    }

    /// Names that are likely to be said.
    private var terms: [String] { store.folders.map(\.name) + store.recent.prefix(60).map(\.name) }
}

/// The line on the card, to type in or to say it.
private struct TalkLine: View {
    let talk: Talk
    let able: Bool
    let terms: () -> [String]
    let send: (String) -> Void
    @FocusState private var writing: Bool

    var body: some View {
        @Bindable var talk = talk
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 0) {
                switch talk.voice.state {
                case .off:
                    TextField(able ? "Say or type what to do" : "Search", text: $talk.text, axis: .vertical)
                        .lineLimit(1...5).focused($writing)
                        .padding(.leading, 15).padding(.vertical, 11)
                        .accessibilityIdentifier("talk-type")
                    if !talk.chat.busy { button("Say it", "mic.fill", 17) { Task { await talk.voice.start() } }.foregroundStyle(.secondary) }
                case .listening:
                    button("Cancel", "xmark", 14) { talk.voice.cancel() }.foregroundStyle(.secondary)
                    Waves(levels: talk.voice.levels).frame(maxWidth: .infinity).frame(height: 44)
                case .writing:
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Writing it down…").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                if talk.chat.busy {
                    button("Stop", "stop.circle.fill", 31) { talk.chat.stop() }.foregroundStyle(.tint)
                } else if talk.voice.state == .listening || talk.voice.state == .off && !typed.isEmpty {
                    button("Send", "arrow.up.circle.fill", 31, act: go).foregroundStyle(.tint).accessibilityIdentifier("talk-send")
                }
            }
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.primary.opacity(0.1)) }
            if let trouble = talk.voice.trouble { Text(trouble).font(.footnote).foregroundStyle(.red).padding(.horizontal, 6) }
        }
        .buttonStyle(.plain)
        .padding(10)
        .onAppear { if talk.types { writing = true } }
    }

    private var typed: String { talk.text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func button(_ name: LocalizedStringKey, _ symbol: String, _ size: Double, act: @escaping () -> Void) -> some View {
        Button(name, systemImage: symbol, action: act)
            .labelStyle(.iconOnly).font(.system(size: size, weight: .semibold))
            .frame(width: 42, height: 44).contentShape(Rectangle())
    }

    private func go() {
        Task {
            var words = typed
            if talk.voice.state == .listening {
                guard let said = await talk.voice.finish(terms()) else { return }
                words = words.isEmpty ? said : words + " " + said
            }
            guard !words.isEmpty else { return }
            talk.text = ""
            send(words)
        }
    }
}

/// While something is searched without an AI: what an AI would add. It can be put away for good.
struct TalkHint: View {
    @AppStorage("talk.hint") private var hidden = false
    @Doer(.answers) private var doer
    @State private var settings = false

    var body: some View {
        Group {
            if !hidden, !doer.ready {
                HStack(spacing: 4) {
                    Button { settings = true } label: {
                        Text("With your own AI, you can also say what to open, move or type up.").font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    Button("Close", systemImage: "xmark") { withAnimation(.glide) { hidden = true } }
                        .labelStyle(.iconOnly).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $settings) { AISheet() }
    }
}
