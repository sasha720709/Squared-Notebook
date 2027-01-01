import SwiftUI
import UIKit

/// Only for a test: what the focus looks for when the app closes, and ways around it.
enum Around {
    static let way = UserDefaults.standard.integer(forKey: "around")

    static func begin() {}

    static func letGo() { if way == 1 { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) } }
}

/// Takes the list beside it out of the system that moves the focus.
struct Unfocused: UIViewRepresentable {
    final class Finder: UIView {
        override func didMoveToWindow() { super.didMoveToWindow(); look(); Task { look() } }
        override func layoutSubviews() { super.layoutSubviews(); look() }
        private func look() {
            guard window != nil else { return }
            var up: UIView? = superview
            while let now = up {
                if let list = find(now) { list.allowsFocus = false; list.remembersLastFocusedIndexPath = false; return }
                up = now.superview
            }
        }
        private func find(_ view: UIView) -> UICollectionView? {
            if let list = view as? UICollectionView { return list }
            for one in view.subviews { if let list = find(one) { return list } }
            return nil
        }
    }
    func makeUIView(context: Context) -> Finder { Finder() }
    func updateUIView(_ view: Finder, context: Context) {}
}

struct AroundIt: ViewModifier {
    func body(content: Content) -> some View {
        switch Around.way {
        case 1: content.onAppear { Around.letGo() }.onDisappear { Around.letGo() }
        case 2: content.background { Unfocused() }
        case 3: content.focusable(false)
        default: content
        }
    }
}
