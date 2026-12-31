import SwiftUI
import UIKit

extension Try {
    /// The familiar layouts: chosen in Appearance or by asking, with what was arranged before kept, and how each looks.
    func layouts() async {
        Key.allow(.claude, true)
        let kept = UserDefaults.standard, cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        kept.set(true, forKey: "welcomed")
        kept.set(News.updates.count, forKey: "news")
        kept.set(true, forKey: TopBar.staysKey)
        First.shared.done()
        for key in Array(Setup.here.keys) + ["setup.past", "quick", Desk.besideKey] where key != TopBar.staysKey { kept.removeObject(forKey: key) }
        high = true
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        let book = make(3, down: true), second = make(2, down: true)
        store.update(book) { $0.name = "Optics" }
        store.update(second) { $0.name = "Analysis" }
        let tabs = Tabs()
        tabs.begin()
        tabs.came(second, store)
        func put(_ root: some View, _ size: CGSize, _ dark: Bool = false) -> UIViewController {
            let host = UIHostingController(rootView: AnyView(root.environment(store).environment(cloud).environment(icloud).environment(reading).environment(tabs).environment(\.scenePhase, .active)))
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = .regular
            host.traitOverrides.userInterfaceStyle = dark ? .dark : .light
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            return host
        }
        func away(_ host: UIViewController) {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        func shot(_ name: String, _ host: UIViewController) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            shots.append((name, UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        func appearance(_ name: String, _ language: String = "en") async {
            let host = put(Customize().environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, language == "he" ? .rightToLeft : .leftToRight), CGSize(width: 588, height: 620))
            await wait(1)
            shot(name, host)
            away(host)
        }
        func all() -> NSDictionary { Familiar.keys.reduce(into: [String: Any]()) { $0[$1] = kept.object(forKey: $1) } as NSDictionary }

        check(Familiar.now() == .one, "it doesn't begin with one bar")
        await appearance("Appearance, from the start")
        for one in Familiar.allCases {
            let (said, deed) = Tailor.change(["layout": one.rawValue], open: nil)
            check(one == .one ? deed == nil : deed != nil, "\(one): \(said.prefix(120))")
            check(Familiar.now() == one, "\(one) was chosen, and it is \(String(describing: Familiar.now()))")
            check(kept.object(forKey: Familiar.ownKey) == nil, "\(one): something was put aside that nobody arranged")
            for (width, dark) in [(1180.0, false), (744, true), (500, false)] {
                let host = put(NavigationStack { NotebookView(id: book, path: .constant([.notebook(book)])) }, CGSize(width: width, height: 300), dark)
                await wait(1.6)
                if let desk = Desk.opened.last {
                    say("\(one) \(Int(width)): page begins below \(short(desk.bar)), afloat \(short(desk.afloat))")
                    if one == .rows, width > 1000 {
                        desk.paint(desk.inks[2], .pen)
                        await wait(0.4)
                    }
                    if one == .rows, width == 744 {
                        desk.pick(.marker)
                        await wait(0.4)
                    }
                } else { check(false, "nothing is open") }
                shot("\(one.rawValue), \(Int(width))", host)
                away(host)
                await wait(0.4)
            }
        }
        // What somebody has arranged themselves.
        let mine = Data(#"{"numbers":true,"groups":{"middle":[{"item":"pen","size":1.3},{"item":"hologram","size":1},{"item":"colours","size":1},{"item":"eraser","size":1.3}],"left":[{"item":"home","size":1}],"right":[{"item":"ai","size":1}]}}"#.utf8)
        for key in Familiar.keys { kept.removeObject(forKey: key) }
        kept.set(mine, forKey: TopBar.key)
        kept.set("left", forKey: Dock.key)
        let before = all()
        check(Familiar.now() == nil, "an arranged bar passes for one of the layouts")
        await appearance("Appearance, with an arranged bar")
        let host = put(NavigationStack { NotebookView(id: book, path: .constant([.notebook(book)])) }, CGSize(width: 900, height: 500))
        await wait(1.6)
        shot("colours on the left side", host)
        let first = Tailor.change(["layout": "two_rows"], open: nil).deed
        await wait(0.8)
        check(Familiar.now() == .rows && Desk.opened.last?.dock == .top, "two rows over an arranged bar")
        first?.back?()
        await wait(0.6)
        check(all() == before && kept.object(forKey: Familiar.ownKey) == nil, "Undo left something")
        Tailor.change(["layout": "floating"], open: nil)
        Tailor.change(["layout": "two_rows"], open: nil)
        await wait(0.5)
        away(host)
        await appearance("Appearance, in Hebrew, with one put aside", "he")
        Tailor.change(["layout": "own"], open: nil)
        check(all() == before, "the own one didn't come back: \(all())")
        check(kept.data(forKey: TopBar.key) == mine, "not to the letter")
        say(Tailor.change(["layout": "goodnotes"], open: nil).said)
        let packed = try? Setup.unpack(Setup.pack(Setup.here))
        check(packed.map { Setup.print($0) == Setup.print(Setup.here) } == true, "the setup isn't the same after iCloud")
        // An AI may go on from a layout.
        Tailor.change(["layout": "floating", "buttons": [["button": "ruler", "do": "put"]]], open: nil)
        check(TopBar.kept(.book)[.middle].last?.item == .ruler || TopBar.kept(.book).place(of: .ruler) != nil, "no ruler in it")
        for key in Familiar.keys { kept.removeObject(forKey: key) }
        Tailor.change(["layout": "two_rows"], open: nil)
        let editor = put(BarEditor(), CGSize(width: 1000, height: 640))
        await wait(1)
        shot("arranging two rows", editor)
        away(editor)
        say("looks: \(wrong) things wrong")
    }
}
