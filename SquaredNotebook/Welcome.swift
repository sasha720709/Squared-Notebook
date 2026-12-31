import SwiftUI

/// The first time: one screen that says what the app is for, and later a few small jumps that show where that is.
/// Each comes once, one after the other, and nothing has to be answered.
@MainActor @Observable
final class First {
    static let shared = First()

    enum Clue: String {
        /// On an iPhone the settings, where the AI is, and in them the row about it. On an iPad the AI is in the menu.
        case settings, ai
        case customize
        /// On an iPhone: the AI in the first notebook that is opened.
        case ask
    }

    /// The welcome lies over everything.
    private(set) var open = false
    /// It was asked for in the settings.
    @ObservationIgnored private var asked = false
    /// How often each has jumped.
    private(set) var jumps: [Clue: Int] = [:]
    /// Those that haven't been shown yet.
    @ObservationIgnored private var waiting: [Clue] { didSet { UserDefaults.standard.set(waiting.map(\.rawValue), forKey: "clues") } }
    @ObservationIgnored private var work: Task<Void, Never>?
    private static let key = "welcomed"

    private init() { waiting = (UserDefaults.standard.stringArray(forKey: "clues") ?? []).compactMap(Clue.init) }

    /// Before anything is drawn. Who has notebooks, or has seen the news of an update, is not new. Tests start the app
    /// with `-welcomed YES`.
    func begin(_ store: Store) {
        let kept = UserDefaults.standard
        open = !kept.bool(forKey: Self.key) && kept.object(forKey: "news") == nil && store.notebooks.isEmpty
    }

    /// Once more, from the settings.
    func again() {
        work?.cancel()
        asked = true
        withAnimation(.glide) { open = true }
    }

    func done() {
        UserDefaults.standard.set(true, forKey: Self.key)
        // To someone who has just begun, everything is new. Notebooks may have come from iCloud in the meantime.
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        // On an iPhone notebooks are read and asked about, and there are no tools to set up.
        waiting = Phone.here ? [.settings, .ai, .ask] : [.ai, .customize]
        withAnimation(.smooth(duration: 0.6)) { open = false }
        if asked { Guide.again() } else { Guide.welcome() }
        // It is said right above the button.
        Tally.tell(new: !asked)
        home()
    }

    /// The home screen is there, and nothing lies over it: the next one has its turn.
    func home() { if !open { show(Phone.here ? [.settings] : [.ai, .customize]) } }

    /// A notebook was opened.
    func leave() {
        work?.cancel()
        if Phone.here, !open { show([.ask]) }
    }

    /// The first of these that is still to be shown.
    private func show(_ clues: [Clue]) {
        work?.cancel()
        guard let next = waiting.first(where: clues.contains) else { return }
        work = Task {
            // Without rushing: first there is time to look around.
            for pause in [2.0, 2.4, 3.2] {
                try? await Task.sleep(for: .seconds(pause))
                guard !Task.isCancelled else { return }
                jumps[next, default: 0] += 1
                // Seen once, it doesn't come back.
                waiting.removeAll { $0 == next }
            }
        }
    }

    /// The user is there already.
    func found(_ clue: Clue) {
        work?.cancel()
        waiting.removeAll { $0 == clue }
        guard Phone.here, clue == .settings, waiting.contains(.ai) else { return }
        work = Task {
            for pause in [0.9, 1.8] {
                try? await Task.sleep(for: .seconds(pause))
                guard !Task.isCancelled else { return }
                jumps[.ai, default: 0] += 1
                waiting.removeAll { $0 == .ai }
            }
        }
    }
}

/// A small jump, whenever the number changes: down a little, up, and it lands softly. With reduced motion it only
/// fades for a moment.
struct Hop: ViewModifier {
    let count: Int
    /// Nothing is to be seen of it.
    var hidden = false
    @Environment(\.accessibilityReduceMotion) private var still

    private struct Pose {
        var up = 0.0
        /// How much it is pressed together, or stretched.
        var press = 0.0
        var faint = 0.0
    }

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: Pose(), trigger: count) { [still = still || hidden, hidden] view, pose in
            view
                .scaleEffect(x: still ? 1 : 1 + pose.press * 0.7, y: still ? 1 : 1 - pose.press, anchor: .bottom)
                .offset(y: still ? 0 : -pose.up)
                .opacity(still && !hidden ? 1 - pose.faint : 1)
        } keyframes: { _ in
            KeyframeTrack(\.up) {
                CubicKeyframe(0, duration: 0.12)
                CubicKeyframe(10, duration: 0.18)
                CubicKeyframe(0, duration: 0.17)
                CubicKeyframe(3, duration: 0.12)
                CubicKeyframe(0, duration: 0.12)
            }
            KeyframeTrack(\.press) {
                CubicKeyframe(0.16, duration: 0.12)
                CubicKeyframe(-0.08, duration: 0.18)
                CubicKeyframe(0.12, duration: 0.17)
                CubicKeyframe(0, duration: 0.24)
            }
            KeyframeTrack(\.faint) {
                CubicKeyframe(0.6, duration: 0.35)
                CubicKeyframe(0, duration: 0.35)
            }
        }
    }
}

/// Jumps when it is the turn of one of these.
struct Hopping: ViewModifier {
    let clues: [First.Clue]
    var hidden = false
    func body(content: Content) -> some View {
        content.modifier(Hop(count: clues.reduce(0) { $0 + (First.shared.jumps[$1] ?? 0) }, hidden: hidden))
    }
}

/// The whole screen, once: what is special about the app, in as few words as possible. The signs are those that will
/// stand in the menu, and jump there later in the same way.
struct Welcome: View {
    /// How much of it has come already.
    @State private var step = 0
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.verticalSizeClass) private var height
    /// An iPhone on its side: the words stand beside the name.
    private var low: Bool { height == .compact }

    var body: some View {
        let halves = low ? AnyLayout(HStackLayout(spacing: 56)) : AnyLayout(VStackLayout(spacing: Phone.here ? 44 : 54))
        ScrollView {
            halves {
                VStack(spacing: 14) {
                        Image("Own").resizable().scaledToFit().frame(width: 92, height: 92)
                            .modifier(Hop(count: step > 0 ? 1 : 0))
                            .accessibilityHidden(true)
                        Text(verbatim: "Open Write").font(.system(size: 46, weight: .bold)).tracking(-1)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .modifier(coming(0))
                    VStack(alignment: .leading, spacing: Phone.here ? 26 : 34) {
                        if Phone.here {
                            // What is written on the iPad is read, asked about and typed up here.
                            row("iphone", "Your notebooks on your iPhone", "What you write on your iPad comes here through your own iCloud.", 1)
                            row("sparkles", "Ask about any page", LocalAI.fits ? "With your own AI key, or a private AI on this iPhone." : "With your own AI key.", 2)
                            row("function", "From handwriting to LaTeX", "The AI types up your pages, as a PDF or a .tex file.", 3)
                        } else {
                            row("paintbrush", "Set it up your way", "Choose your colours and pens, and where the buttons go.", 1)
                            row("sparkles", "Bring your own AI", LocalAI.fits ? "Add your own key, or download a private AI. Or write without one." : "Add your own key. Or write without an AI.", 2)
                        }
                    }
                    .frame(maxWidth: 430, alignment: .leading)
                }
                .padding(.horizontal, Phone.here ? 26 : 32).padding(.vertical, low ? 16 : Phone.here ? 20 : 40)
                .frame(maxWidth: .infinity)
            }
            // In the middle, and it scrolls only where the letters are very large or the window is very small.
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 14) {
                Text(Tally.words).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .frame(maxWidth: 400).fixedSize(horizontal: false, vertical: true)
                Button { First.shared.done() } label: {
                    Text("Start").font(.title3.weight(.semibold)).foregroundStyle(Color.welcome)
                        .frame(maxWidth: 340).frame(minHeight: 56)
                        .background(.primary, in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(Springy(lift: 1.03))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("welcome-start")
            }
            .padding(.horizontal, 32).padding(.top, 20).padding(.bottom, low ? 10 : 36)
            .frame(maxWidth: .infinity)
            // Words that don't fit fade before they come to the button.
            .background { LinearGradient(stops: [.init(color: .welcome.opacity(0), location: 0), .init(color: .welcome, location: 0.2)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
            .modifier(coming(Phone.here ? 4 : 3))
        }
        .background { Color.welcome.ignoresSafeArea() }
        .accessibilityAddTraits(.isModal)
        .task {
            for pause in Phone.here ? [0.25, 0.7, 0.7, 0.7, 0.6] : [0.25, 0.75, 0.75, 0.6] {
                try? await Task.sleep(for: .seconds(pause))
                withAnimation(.smooth(duration: 0.6)) { step += 1 }
            }
        }
    }

    private func row(_ sign: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey, _ at: Int) -> some View {
        HStack(alignment: .top, spacing: 20) {
            Image(systemName: sign).font(.system(size: 27, weight: .medium)).frame(width: 42, height: 32)
                .modifier(Hop(count: step > at ? 1 : 0))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font((Phone.here ? Font.title3 : .title2).weight(.semibold))
                Text(text).font(.body).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .modifier(coming(at))
    }

    private func coming(_ at: Int) -> some ViewModifier { Coming(here: step > at, still: still) }

    private struct Coming: ViewModifier {
        let here: Bool, still: Bool
        func body(content: Content) -> some View { content.opacity(here ? 1 : 0).offset(y: here || still ? 0 : 18) }
    }
}

/// Lays the welcome over the app, and tells when the home screen can be seen.
struct Welcoming: ViewModifier {
    /// A notebook is open.
    let away: Bool

    func body(content: Content) -> some View {
        let first = First.shared
        content
            .accessibilityHidden(first.open)
            .overlay { if first.open { Welcome().transition(.opacity) } }
            .onChange(of: away) { if away { first.leave() } else { first.home() } }
            // The app was closed before all of it was shown.
            .onAppear { if !away { first.home() } }
    }
}
