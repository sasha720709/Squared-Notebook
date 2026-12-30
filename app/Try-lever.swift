import SwiftUI
import UIKit

/// A view that lies behind something and knows by name whether it is still there, and where.
struct Behind: UIViewRepresentable {
    let name: String
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        Self.all[name, default: []].append(Held(view: view))
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {}

    final class Held { weak var view: UIView?; init(view: UIView) { self.view = view } }
    static var all: [String: [Held]] = [:]
    static func here(_ name: String) -> [UIView] { (all[name] ?? []).compactMap(\.view).filter { $0.window != nil } }
}

extension Try {
    /// The button of the left menu, tapped again and again: does the one in the header really go when the menu opens?
    func lever() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), home = Home.shared
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        for name in ["Optics", "Linear algebra", "Thermodynamics", "Mechanics"] {
            let book = make(3, down: false)
            store.update(book) { $0.name = name }
            store.touch(book)
        }
        let host = UIHostingController(rootView: AnyView(LibraryView().environment(store).environment(cloud).environment(icloud).environment(reading)))
        host.traitOverrides.activeAppearance = .active
        host.traitOverrides.horizontalSizeClass = .regular
        addChild(host)
        host.view.frame = view.bounds
        view.addSubview(host.view)
        host.didMove(toParent: self)
        await wait(1.5)
        func places(_ name: String) -> String {
            Behind.here(name).map { one in
                let box = one.convert(one.bounds, to: view)
                var clear = 1.0, up: UIView? = one
                while let now = up { clear *= Double(now.layer.presentation()?.opacity ?? now.layer.opacity); up = now.superview }
                return "\(Int(box.midX)),\(Int(box.midY)) seen \(short(clear))"
            }.joined(separator: " and ")
        }
        func tell(_ when: String) { say("\(when): menu \(home.open ? "open" : "closed"), in the header [\(places("header"))], in the menu [\(places("menu"))]") }
        tell("at first")
        var heard = 0
        for round in 1...12 {
            let was = home.open
            // The one that can be seen, where it is: as a finger does.
            if let one = Behind.here(was ? "menu" : "header").last {
                let at = one.convert(CGPoint(x: one.bounds.midX, y: one.bounds.midY), to: nil)
                await play([Glide(from: at, to: at, start: 0.02, long: 0.05)])
            }
            await wait(0.1)
            if home.open != was { heard += 1 } else { home.toggle(false) }
            await wait(0.7)
            tell("\(round), after 0.8 s")
            await wait(1.7)
            let left = Behind.here("header").count
            if home.open { check(left == 0, "\(round): the menu is open for 2.5 s, and \(left) buttons are still in the header") } else { check(left == 1, "\(round): the menu is closed, and \(left) buttons are in the header") }
            if left != (home.open ? 0 : 1) { tell("\(round), after 2.5 s") }
        }
        say("\(heard) of 12 taps were heard")
        say("lever: \(wrong) things wrong")
        high = true
    }
}
