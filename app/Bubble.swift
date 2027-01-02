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

func flagged(_ name: String) -> Bool { CommandLine.arguments.contains(name) }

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

    func body(content: Content) -> some View {
        content.popover(isPresented: $open) { inside().background { Found(place: place).accessibilityHidden(true) } }
            .onChange(of: open) {
                guard !open else { return }
                Task {
                    try? await Task.sleep(for: .seconds(0.1))
                    guard !open, let there = place.controller, there.viewIfLoaded?.window != nil, let under = there.presentingViewController, let window = under.presentedViewController, !window.isBeingDismissed else { return }
                    print("Z W   closed by hand, under it \(type(of: under))")
                    under.dismiss(animated: true)
                }
            }
    }
}

extension View {
    /// A small window with an arrow. It is gone before the window under it changes.
    func bubble<Inside: View>(_ open: Binding<Bool>, @ViewBuilder inside: @escaping () -> Inside) -> some View {
        modifier(Closing(open: open, inside: inside)).onReceive(Turning.soon) { _ in
            guard open.wrappedValue else { return }
            var quick = Transaction()
            quick.disablesAnimations = !flagged("gentle")
            withTransaction(quick) { open.wrappedValue = false }
        }
    }
}
