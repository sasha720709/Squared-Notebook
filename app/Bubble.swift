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

extension View {
    /// A small window with an arrow. It is gone before the window under it changes.
    func bubble<Inside: View>(_ open: Binding<Bool>, @ViewBuilder inside: @escaping () -> Inside) -> some View {
        popover(isPresented: open, content: inside).onReceive(Turning.soon) { _ in
            guard open.wrappedValue else { return }
            var quick = Transaction()
            quick.disablesAnimations = true
            withTransaction(quick) { open.wrappedValue = false }
        }
    }
}
