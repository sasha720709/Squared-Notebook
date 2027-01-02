import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// One request, typed or said, from the round button at the lower right of the home screen. An AI that can use the app
/// does it. It is no chat: it goes where something is, or shows what it has done, and only a question gets an answer. With the one on this device, which can't, what is typed or said is searched, and it can still tidy up.
/// Without any, the same button searches. Every window has its own.
@MainActor @Observable
final class Talk {
    /// The card is there.
    private(set) var open = false
    /// The finger is still on the button, and what is said now is sent when it is lifted.
    private(set) var held = false
    /// What was asked last is on the card, and not only the line to type in.
    private(set) var out = false
    /// The answer came while the card was away.
    private(set) var unread = false
    /// The settings of the AI are open.
    var connecting = false
    var text = ""
    /// The keyboard is wanted.
    var writes = false
    let voice = Voice()
    let chat = Chat()
    @ObservationIgnored private var last = Date.distantPast

    static var last: Talk?
    init() { chat.away = { [weak self] in self?.open == false } }

    /// Whether the one who answers can find, open and move things.
    static var able: Bool { Job.answers.ready && !Job.answers.model.here }
    /// Whether any AI is there, and with it the card.
    static var some: Bool { Job.answers.ready || Job.organizing.ready }

    func show() {
        if unread || chat.busy { out = true }
        withAnimation(.smooth(duration: 0.3)) { (open, unread) = (true, false) }
    }

    /// What is being done goes on without it.
    func close() {
        voice.cancel()
        withAnimation(.smooth(duration: 0.3)) { (open, held) = (false, false) }
        if !chat.busy { out = false }
    }

    func ended() {
        guard !open else { return }
        unread = chat.turns.last?.trouble != nil || chat.turns.last?.answer.isEmpty == false
        out = unread
    }

    // MARK: Holding the button

    func hold(_ terms: [String]) {
        // One thing after the other: what is being done can be seen and stopped.
        guard !chat.busy else { return show() }
        (out, held) = (false, true)
        show()
        Task {
            await voice.start(terms)
            // From now on, what is said is heard.
            if voice.state == .listening { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        }
    }

    /// The finger was lifted. The first time, iOS asks for the microphone in between: then the card stays, and goes on
    /// listening until it is told to send.
    func letGo(_ terms: [String]) async -> String? {
        stay()
        return voice.state == .listening ? await voice.finish(terms) : nil
    }

    /// It goes on without the finger, with the buttons on the card.
    func stay() { withAnimation(.smooth(duration: 0.3)) { held = false } }

    // MARK: Asking

    func ask(_ words: String, in folder: UUID?, _ store: Store, _ cloud: Cloud, _ reading: Reading, tidy: (@MainActor (String) -> Void)? = nil) {
        guard !chat.busy, !words.isEmpty else { return }
        var shelf = Shelf(store: store, cloud: cloud, reading: reading, id: nil)
        (shelf.spot, shelf.dated, shelf.tidies) = (folder, true, tidy)
        Tally.did("talk")
        // What was said a while ago has nothing to do with it any more.
        let alone = Date.now.timeIntervalSince(last) > 600
        last = .now
        chat.answers.only(from: chat.turns.count, bare: true)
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
    /// There is room beside the card: it stands at the right then.
    var wide = false
    let search: (String) -> Void
    let follow: (Goal) -> Void
    @Environment(Talk.self) private var talk
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(Reading.self) private var reading
    @Doer(.answers) private var doer
    @Doer(.organizing) private var tidier
    /// How far the finger has gone from where it came down.
    @State private var way = CGSize.zero
    private enum Press { case none, down, long }
    @State private var press = Press.none
    @State private var timer: Task<Void, Never>?

    private var able: Bool { doer.ready && Talk.able }
    private var some: Bool { doer.ready || tidier.ready }
    /// Without an AI there is only the search, and that has its own place at the top. What is still going on or waits to
    /// be read keeps its button.
    private var there: Bool { some || talk.chat.busy || talk.unread }
    /// The finger was moved away from the button: nothing is sent then.
    private var leaving: Bool { Self.far(way) }
    private static func far(_ way: CGSize) -> Bool { hypot(way.width, way.height) > 90 }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if front, talk.open {
                Color.black.opacity(0.16).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { talk.close() }
                    .accessibilityLabel("Close").accessibilityAddTraits(.isButton).transition(.opacity)
                card.padding(.horizontal, wide ? 20 : 8).padding(.bottom, talk.held ? 98 : wide ? 20 : 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            // It stays while the finger is on it, or that would be lost.
            if front, there || press != .none, !busy, !talk.open || talk.held || press != .none { button.transition(.scale(scale: 0.6).combined(with: .opacity)) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .animation(.glide, value: busy).animation(.glide, value: there)
        .onChange(of: talk.chat.goal) {
            guard front, let goal = talk.chat.goal else { return }
            talk.chat.goal = nil
            // Whoever has put the card away is doing something else by now.
            guard talk.open else { return }
            talk.close()
            follow(goal)
        }
        // Another folder was chosen in the menu.
        .onChange(of: folder) { if talk.open { talk.close() } }
        .sheet(isPresented: Binding { front && talk.connecting } set: { if !$0 { talk.connecting = false } }) { AISheet().environment(reading) }
        .onChange(of: talk.chat.busy) { if front || !talk.open, !talk.chat.busy { talk.ended() } }
    }

    // MARK: The button

    /// Above the bar that says what was done, however many lines that has.
    private var room: Double { Home.shared.word == nil ? 14 : Home.shared.tall + 36 }

    private var button: some View {
        // Not a `Group`: with another sign in it, all that is around it would be made anew, and the finger lost.
        ZStack {
            if talk.held { Image(systemName: leaving ? "xmark" : "mic.fill").font(.system(size: 24, weight: .medium)) }
            else if talk.chat.busy { ProgressView() }
            else { Mark(.answers, size: 32) }
        }
        .foregroundStyle(Color.sign)
        .frame(width: 62, height: 62).contentShape(Circle())
        .modifier(Glass(shape: Circle()))
        .overlay(alignment: .topTrailing) { if talk.unread { Circle().fill(Color.vivid).frame(width: 13, height: 13).offset(x: -3, y: 3) } }
        .scaleEffect(talk.held ? 1.2 : press == .down ? 0.92 : 1)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: press)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: talk.held)
        .overlay { Fingertip(down: down, moved: { way = $0 }, up: up, lost: lost).clipShape(Circle()) }
        // Around the one above, or that would keep a hovering Pencil from it.
        .modifier(Near.round)
        .padding(.trailing, 20).padding(.bottom, room)
        .animation(.glide, value: room)
        .accessibilityElement()
        .accessibilityLabel("Ask the AI")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tap() }
        .accessibilityAction(named: Text("Say it")) {
            talk.show()
            Task { await talk.voice.start(terms) }
        }
        .accessibilityIdentifier("talk")
    }

    private func down() {
        guard press == .none else { return }
        (press, way) = (.down, .zero)
        timer = Task {
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled, press == .down else { return }
            press = .long
            talk.hold(terms)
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

    /// The system took the touch away, as it does when it asks for the microphone. Nothing of it is thrown away: the
    /// card goes on listening until it is told to send.
    private func lost() {
        guard press != .none else { return }
        timer?.cancel()
        press = .none
        if talk.held { talk.stay() }
    }

    private func tap() {
        talk.show()
        // Who only taps wants to type. An answer that waits is read first.
        if !talk.out { talk.writes = true }
    }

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
                    if chat.turns.last.map({ $0.answer.isEmpty && $0.trouble == nil }) ?? true {
                        if chat.busy { working }
                    } else {
                        AnswersView(answers: chat.answers, turns: chat.turns, busy: chat.busy, doing: chat.doing, desk: nil)
                            .frame(height: max(min(chat.answers.long, 340), 40))
                    }
                    if !chat.deeds.isEmpty { DeedList(chat: chat).padding(.top, 10) }
                }
                TalkLine(talk: talk, able: able || tidier.ready, terms: { terms }, send: send)
            }
        }
        .background(Color.card)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.12)) }
        .background { shape.fill(Color.card).shadow(color: .black.opacity(0.2), radius: 18, y: 5) }
        .frame(maxWidth: wide ? 400 : 560).frame(maxWidth: .infinity, alignment: wide ? .trailing : .center)
        .animation(.smooth(duration: 0.3), value: chat.answers.long)
        .accessibilityElement(children: .contain)
    }

    /// What it is doing for which request.
    private var working: some View {
        HStack(spacing: 12) {
            ProgressView()
            VStack(alignment: .leading, spacing: 2) {
                Text(talk.chat.turns.last?.text ?? "").lineLimit(2)
                if let doing = talk.chat.doing { Text(doing).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }

    /// It goes on in the bar at the bottom, with Stop, and then Undo.
    private func tidy(_ wish: String) {
        talk.close()
        Organizing.shared.start(wish, store, reading)
    }

    private func send(_ words: String) {
        guard !words.isEmpty else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if Asked.back(words), Organizing.shared.work == nil, Organizing.shared.last != nil {
            talk.close()
            Organizing.shared.undo()
            withAnimation(.glide) { Home.shared.word = nil }
            return
        }
        // An AI with tools knows by itself what is meant. The one on this device can only tidy up.
        if able {
            var tidies: (@MainActor (String) -> Void)?
            if tidier.ready { tidies = { tidy($0) } }
            return talk.ask(words, in: folder, store, cloud, reading, tidy: tidies)
        }
        if tidier.ready, Asked.tidying(words) { return tidy(words) }
        talk.close()
        search(words)
    }

    /// Names that are likely to be said.
    private var terms: [String] { store.folders.map(\.name) + store.recent.prefix(60).map(\.name) }
}

/// What is understood without asking an AI, in the languages of the app.
enum Asked {
    static func parts(_ words: String) -> [String] {
        // The small signs above and below Arabic and Hebrew letters stay otherwise, and would cut a word in two.
        let plain = words.lowercased().folding(options: .diacriticInsensitive, locale: nil).unicodeScalars.filter { $0.properties.generalCategory != .nonspacingMark }
        return String(String.UnicodeScalarView(plain)).split { !$0.isLetter }.map(String.init)
    }

    /// Whole words, or beginnings with a star. Both a word for tidying up and one for the files have to be there:
    /// "sorting algorithms" is something to be found.
    private static let tidy = fold("tidy organize organise sort declutter clean упорядоч* навед* навест* привед* разложи разбери прибери организуй отсортируй рассортируй סדר תסדר תסדרי לסדר סדרי ארגן תארגן לארגן תמיין למיין رتب رتبي نظم نظمي ترتيب تنظيم aufraumen raum raume aufgeraumt ordne ordnen sortiere sortieren ranger rangez organise organiser trie trier ordena ordenar organiza organizar riordina riordinare organizza organizzare")
    private static let files = fold("file* note notes notebook* folder* document* librar* everything файл* тетрад* замет* папк* документ* библиотек* все всё קבצים הקבצים מחברות המחברות פתקים הפתקים תיקיות התיקיות מסמכים המסמכים הכל הכול ملفاتي الملفات ملفات دفاتري الدفاتر ملاحظاتي الملاحظات المجلدات مجلداتي dateien heft* notiz* ordner dokumente alles fichiers cahiers notes dossiers documents tout archivos cuadernos notas carpetas documentos todo quaderni appunti cartelle documenti tutto")
    private static let undo = fold("undo отмени отменить בטל תבטל לבטל تراجع ruckgangig widerrufen annule annuler deshacer deshaz annulla")

    private static func fold(_ list: String) -> [String] { list.folding(options: .diacriticInsensitive, locale: nil).split(separator: " ").map(String.init) }
    private static func has(_ words: [String], _ list: [String]) -> Bool {
        words.contains { word in list.contains { $0.hasSuffix("*") ? word.hasPrefix($0.dropLast()) : word == $0 } }
    }

    static func tidying(_ words: String) -> Bool {
        let all = parts(words)
        // French, where English has a word that looks the same.
        return (has(all, tidy) || all.contains("range") && has(all, ["mes", "tout", "tous"])) && has(all, files)
    }
    /// Nothing but that: "undo", "undo that".
    static func back(_ words: String) -> Bool { parts(words).count <= 3 && has(parts(words), undo) }
}

/// The finger on the button, from touch to lift. The gesture itself is on the window: whatever SwiftUI does with the
/// button while the card opens, the finger isn't lost. SwiftUI's own gesture doesn't say clearly whether a finger was
/// lifted or taken away: on a real iPhone a tap did nothing.
private struct Fingertip: UIViewRepresentable {
    let down: () -> Void, moved: (CGSize) -> Void, up: (CGSize) -> Void, lost: () -> Void

    func makeUIView(context: Context) -> Pad { Pad() }
    func updateUIView(_ pad: Pad, context: Context) { pad.press.finger = self }
    static func dismantleUIView(_ pad: Pad, coordinator: ()) { pad.press.view?.removeGestureRecognizer(pad.press) }

    /// Where the button is.
    final class Pad: UIView {
        let press = Press()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, press.view !== window else { return }
            press.pad = self
            window.addGestureRecognizer(press)
        }
    }

    /// It begins at once, also with a finger that rests. The touch is its own: nothing that lies around the button, such
    /// as the swipe back, may take it away or begin with it.
    final class Press: UIGestureRecognizer {
        var finger: Fingertip?
        weak var pad: Pad?
        private var touch: UITouch?, from = CGPoint.zero
        private var way: CGSize { touch.map { CGSize(width: $0.location(in: nil).x - from.x, height: $0.location(in: nil).y - from.y) } ?? .zero }

        init() { super.init(target: nil, action: nil) }

        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for new in touches {
                guard touch == nil, let pad, new.view === pad else { ignore(new, for: event); continue }
                (touch, from, state) = (new, new.location(in: nil), .began)
                finger?.down()
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let touch, touches.contains(touch) else { return }
            state = .changed
            finger?.moved(way)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let touch, touches.contains(touch) else { return }
            let last = way
            (self.touch, state) = (nil, .ended)
            finger?.up(last)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let touch, touches.contains(touch) else { return }
            say("    the touch is cancelled: " + Thread.callStackSymbols.dropFirst(1).prefix(14).map { $0.split(separator: " ", omittingEmptySubsequences: true).dropFirst(3).prefix(3).joined(separator: " ").prefix(90) }.joined(separator: " < "))
            (self.touch, state) = (nil, .cancelled)
            finger?.lost()
        }

        override func reset() {
            super.reset()
            guard touch != nil else { return }
            say("    the touch is gone without a word, state \(state.rawValue), view \(view?.window == nil ? "away" : "there"): " + Thread.callStackSymbols.dropFirst(1).prefix(14).map { $0.split(separator: " ", omittingEmptySubsequences: true).dropFirst(3).prefix(3).joined(separator: " ").prefix(90) }.joined(separator: " < "))
            touch = nil
            finger?.lost()
        }
    }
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
                    if !talk.chat.busy { button("Say it", "mic.fill", 17) { Task { await talk.voice.start(terms()) } }.foregroundStyle(.secondary) }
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
        .onChange(of: talk.writes, initial: true) {
            guard talk.writes else { return }
            talk.writes = false
            // The line has only just come.
            Task { writing = true }
        }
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
    @Environment(Talk.self) private var talk

    var body: some View {
        Group {
            if !hidden, !doer.ready {
                HStack(spacing: 4) {
                    // The settings hang on the layer of the button: this line goes with the keyboard.
                    Button { talk.connecting = true } label: {
                        Text("With your own AI, you can also say what to open, move or type up.").font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    Button("Close", systemImage: "xmark") { withAnimation(.glide) { hidden = true } }
                        .labelStyle(.iconOnly).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
