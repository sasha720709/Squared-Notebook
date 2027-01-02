import SwiftUI

/// Small windows with an arrow close when the app is left and when its window turns or gets another size. From iPadOS 18.1
/// on the system moves them in the middle of asking where their arrow points now, and the app closes:
/// https://developer.apple.com/forums/thread/769757
struct Turning: UIViewControllerRepresentable {
    private static let name = Notification.Name("Turning")
    static let soon = NotificationCenter.default.publisher(for: name)

    func makeUIViewController(context: Context) -> UIViewController { Listener() }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    /// It has the size of the window, or it wouldn't be told.
    private final class Listener: UIViewController {
        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            NotificationCenter.default.addObserver(self, selector: #selector(tell), name: UIScene.didEnterBackgroundNotification, object: nil)
        }

        override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
            super.viewWillTransition(to: size, with: coordinator)
            tell()
        }

        @objc private func tell() { NotificationCenter.default.post(name: Turning.name, object: nil) }
    }
}

enum Trial {
    nonisolated(unsafe) static var on: Set<String> = []
    /// How often a window was closed by hand, and how often SwiftUI had done it before.
    nonisolated(unsafe) static var hands = 0
    nonisolated(unsafe) static var quiet = false
}
func flagged(_ name: String) -> Bool { Trial.on.contains(name) || CommandLine.arguments.contains(name) }
func mutter(_ words: String) { if !Trial.quiet { print("Z W   " + words) } }

extension View {
    @ViewBuilder func grouped(_ on: Bool) -> some View { if on { geometryGroup() } else { self } }
    @ViewBuilder func gliding<Value: Equatable>(_ how: Animation?, _ on: Bool, _ value: Value) -> some View { if on { animation(how, value: value) } else { self } }
}

/// The small window that is open. There is never more than one.
@MainActor enum Bubble {
    fileprivate static weak var inside: UIViewController?

    /// Closes it and comes back once it is gone. What it points at has to stay until then, or the window would stay too.
    static func leaves(_ close: () -> Void) async {
        let window = inside?.presentingViewController?.presentedViewController
        close()
        for _ in 1...40 where window?.presentingViewController != nil { try? await Task.sleep(for: .seconds(0.05)) }
        // SwiftUI hears of it a moment later.
        try? await Task.sleep(for: .seconds(0.05))
    }
}

/// Where a small window is, to close it when nobody else does.
private struct Found: UIViewControllerRepresentable {
    @MainActor final class Place { weak var controller: UIViewController? }
    let place: Place

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.isUserInteractionEnabled = false
        place.controller = controller
        if !flagged("alone") { Bubble.inside = controller }
        return controller
    }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

/// On some pages SwiftUI leaves the window standing when `open` is set back. Then it is closed here.
private struct Closing<Inside: View>: ViewModifier {
    @Binding var open: Bool
    let inside: () -> Inside
    @State private var place = Found.Place()
    @State private var round = 0
    @State private var late = false

    @ViewBuilder private func there(_ content: Content) -> some View {
        if flagged("renew") {
            content.background { Color.clear.popover(isPresented: $open) { inside().background { Found(place: place).accessibilityHidden(true) } }.id(round) }
        } else if flagged("behind") {
            content.background { Color.clear.popover(isPresented: $open) { inside().background { Found(place: place).accessibilityHidden(true) } } }
        } else if flagged("present") {
            // It is only there while the window is.
            content.background { if open || late { Color.clear.popover(isPresented: Binding { open && late } set: { if !$0 { open = false } }) { inside().background { Found(place: place).accessibilityHidden(true) } }.id(round) } }
                .onChange(of: open) { Task { late = open; if !open { round += 1 } } }
        } else if flagged("nudge") {
            content.popover(isPresented: $open) { inside().background { Found(place: place).accessibilityHidden(true) } }
                .background { Color.clear.opacity(round % 2 == 0 ? 0 : 0.01) }
        } else if flagged("first") {
            content.popover(isPresented: $open) { inside().background { Found(place: place).accessibilityHidden(true) } }
                .onReceive(Turning.soon) { _ in
                    guard open, let there = place.controller, let under = there.presentingViewController else { return }
                    Trial.hands += 1
                    under.dismiss(animated: false)
                    Task {
                        try? await Task.sleep(for: .seconds(0.15))
                        if open { mutter("SwiftUI didn't notice it"); open = false }
                    }
                }
        } else {
            content.popover(isPresented: $open) { inside().background { Found(place: place).accessibilityHidden(true) } }
        }
    }

    func body(content: Content) -> some View {
        there(content)
            .onChange(of: open) {
                guard !open, !flagged("plain") else { return }
                Task {
                    try? await Task.sleep(for: .seconds(flagged("slow") ? 0.8 : 0.1))
                    guard !open, let there = place.controller, there.viewIfLoaded?.window != nil, let under = there.presentingViewController, let window = under.presentedViewController, !window.isBeingDismissed else { return }
                    mutter("closed by hand, under it \(type(of: under))")
                    Trial.hands += 1
                    under.dismiss(animated: !flagged("unanimated"))
                    if flagged("renew") || flagged("nudge") {
                        for _ in 1...40 where window.presentingViewController != nil { try? await Task.sleep(for: .seconds(0.05)) }
                        round += 1
                    }
                }
            }
    }
}

extension View {
    /// A small window with an arrow. It is gone before the window under it changes.
    func bubble<Inside: View>(_ open: Binding<Bool>, @ViewBuilder inside: @escaping () -> Inside) -> some View {
        modifier(Closing(open: open, inside: inside)).onReceive(Turning.soon) { _ in
            guard open.wrappedValue, !flagged("first") else { return }
            var quick = Transaction()
            quick.disablesAnimations = !flagged("gentle")
            withTransaction(quick) { open.wrappedValue = false }
        }
    }
}
