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
        if CommandLine.arguments.contains("voice") {
            Voices.on()
            await wait(1)
            for state in ["at first", "closed", "open again", "closed again", "open once more"] {
                if state != "at first" { home.toggle(false) }
                await wait(2.6)
                let all = Voices.of(host.view), mine = all.filter { ["Open the menu", "Close the menu"].contains($0.name) }
                say("\(state), menu \(home.open ? "open" : "closed"): \(all.count) things to hear, " + mine.map { "“\($0.name)” \(Int($0.box.minX)),\(Int($0.box.minY)) \(Int($0.box.width))x\(Int($0.box.height))" }.joined(separator: ", "))
                if state == "at first" || state == "open again" { for one in all.prefix(14) { say("    \(one.name) \(Int(one.box.minX)),\(Int(one.box.minY)) \(Int(one.box.width))x\(Int(one.box.height))") } }
                check(!mine.isEmpty, "\(state): VoiceOver finds no button for the menu")
                for one in mine { check(one.box.width < 60 && one.box.height < 60, "\(state): “\(one.name)” is \(Int(one.box.width))x\(Int(one.box.height)) to VoiceOver") }
            }
            return say("lever: \(wrong) things wrong")
        }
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
    }
}

/// What VoiceOver would find, and where. It isn't running here, so SwiftUI is told that somebody listens. Only for this check.
@MainActor enum Voices {
    static func on() {
        for path in ["/System/iOSSupport/usr/lib/libAccessibility.dylib", "/usr/lib/libAccessibility.dylib"] {
            guard let library = dlopen(path, RTLD_NOW) else { continue }
            for name in ["_AXSSetAutomationEnabled", "_AXSApplicationAccessibilitySetEnabled"] {
                guard let code = dlsym(library, name) else { say("no \(name) in \(path)"); continue }
                unsafeBitCast(code, to: (@convention(c) (Int32) -> Void).self)(1)
            }
            return
        }
        say("no library for VoiceOver")
    }

    static func of(_ root: NSObject) -> [(name: String, box: CGRect)] {
        var all: [(name: String, box: CGRect)] = [], seen: Set<ObjectIdentifier> = []
        func look(_ thing: NSObject) {
            guard seen.insert(ObjectIdentifier(thing)).inserted, !thing.accessibilityElementsHidden else { return }
            if thing.isAccessibilityElement { return all.append((thing.accessibilityLabel ?? "?", thing.accessibilityFrame)) }
            if let inside = thing.accessibilityElements, !inside.isEmpty { return inside.forEach { if let one = $0 as? NSObject { look(one) } } }
            let count = thing.accessibilityElementCount()
            if count != NSNotFound, count > 0 { for index in 0..<count { if let one = thing.accessibilityElement(at: index) as? NSObject { look(one) } } }
            else if let view = thing as? UIView, !view.isHidden { view.subviews.forEach(look) }
        }
        look(root)
        return all
    }
}
