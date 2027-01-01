import SwiftUI
import UIKit

extension Try {
    /// The home screen of an iPad with notebooks in it: at rest, moved up, pulled down, and a folder.
    func shelf() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        func put(_ all: some View, _ size: CGSize, dark: Bool = false) -> UIViewController {
            // "right": as in Hebrew and Arabic.
            let way = CommandLine.arguments.contains("right") ? LayoutDirection.rightToLeft : .leftToRight
            let host = UIHostingController(rootView: AnyView(all.environment(store).environment(cloud).environment(icloud).environment(reading).environment(\.layoutDirection, way)))
            host.traitOverrides.layoutDirection = way == .rightToLeft ? .rightToLeft : .leftToRight
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = size.width < 600 ? .compact : .regular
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
        func shot(_ host: UIViewController) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }
        }
        func all<Kind: UIView>(_ kind: Kind.Type, in view: UIView) -> [Kind] { view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? [] + all(kind, in: $0) } }
        let term = store.addFolder("Semester 1", in: nil)
        for (name, folder, cover) in [("Optics", term.id, "waves.navy"), ("Linear algebra", term.id, nil), ("Thermodynamics", nil, "stripes.sand"), ("Quick note 3", nil, nil), ("Mechanics", nil, nil), ("Statistics", nil, "dots.sage"), ("Chemistry", nil, nil), ("Drafts", nil, nil)] as [(String, UUID?, String?)] {
            let book = make(3, down: false)
            store.update(book) { ($0.name, $0.folder, $0.cover) = (name, folder, cover) }
            store.touch(book)
        }
        // "compact": how close everything stands, with more in it and names of every length.
        if CommandLine.arguments.contains("compact") {
            for name in ["Physics", "Mathematics", "Economics"] { _ = store.addFolder(name, in: nil) }
            for (name, wide) in [("Lecture 4", true), ("Introduction to quantum mechanics", false), ("Notes for the exam in linear algebra with answers", true), ("Weekend", false), ("Дифференциальные уравнения", false), ("Электродинамика", false), ("Wahrscheinlichkeitsrechnung", false)] {
                let book = make(2, down: false)
                store.update(book) { ($0.name, $0.folder, $0.wides) = (name, nil, wide ? Set($0.pages.map(\.uuidString)) : nil) }
                store.touch(book)
            }
            for (name, size, open) in [("iPad 13", CGSize(width: 1032, height: 1376), true), ("iPad 13 without the menu", CGSize(width: 1032, height: 1100), false), ("iPad 11", CGSize(width: 834, height: 1100), true)] {
                if Home.shared.isOpen(false) != open { Home.shared.toggle(false) }
                let host = put(AnyView(LibraryView()), size)
                await wait(2.5)
                shots.append((name, shot(host)))
                away(host)
            }
            for name in ["Дифференциальные уравнения", "Электродинамика", "Thermodynamics", "Wahrscheinlichkeitsrechnung", "Weekend", "Introduction to quantum mechanics", "מבוא לאלגוריתמים"] {
                say("\(name): " + [118.0, 126, 129, 156].map { "\(Int($0)) wide \(TileShape.fit(name, $0))" }.joined(separator: ", "))
            }
            // Drawn and measured: how much longer a word is than it was thought to be.
            for word in ["Дифференциальные", "Электродинамика", "Thermodynamics", "לאלגוריתמים"] {
                let both = [11.5, 12, 13, 14.5, 15].map { size -> String in
                    let drawn = UIHostingController(rootView: Text(word).font(.system(size: size, weight: .semibold)).fixedSize()).sizeThatFits(in: CGSize(width: 1000, height: 100)).width
                    let thought = (word as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .semibold)]).width
                    return "\(size): \((drawn * 100).rounded() / 100) for \((thought * 100).rounded() / 100)"
                }
                say("\(word) drawn and measured: " + both.joined(separator: ", "))
            }
            // In the bin they still stand on one line.
            for one in store.notebooks where ["Lecture 4", "Statistics", "Weekend", "Thermodynamics"].contains(one.name) { store.delete(.notebook(one.id)) }
            let bin = put(AnyView(TrashView()), CGSize(width: 820, height: 420))
            await wait(2)
            shots.append(("the bin", shot(bin)))
            away(bin)
            say("shelf compact: \(wrong) things wrong")
            high = true
            return
        }
        for (name, one, size) in [("the home screen", AnyView(LibraryView()), CGSize(width: 1180, height: 820)),
                                  ("a narrow window", AnyView(LibraryView()), CGSize(width: 420, height: 820)),
                                  ("a folder", AnyView(NavigationStack { FolderView(id: term.id, path: .constant([.folder(term.id)])).environment(Talk()) }), CGSize(width: 820, height: 700))] {
            let host = put(one, size)
            await wait(0.25)
            shots.append((name + " as it comes", shot(host)))
            await wait(1.2)
            // The menu goes away and comes back.
            if size.width > 1000 {
                Home.shared.toggle(false)
                await wait(0.15)
                shots.append((name + ", the menu on its way", shot(host)))
                await wait(1)
                shots.append((name + ", menu closed", shot(host)))
                Home.shared.toggle(false)
                await wait(1.2)
                shots.append((name + ", menu open again", shot(host)))
            }
            guard let pages = all(UIScrollView.self, in: host.view).filter({ $0.refreshControl != nil }).max(by: { $0.bounds.width < $1.bounds.width }) else { check(false, name + ": nothing to scroll"); away(host); continue }
            say("\(name) at rest: offset \(pages.contentOffset.y), insets \(pages.contentInset.top) and \(pages.adjustedContentInset.top), high \(pages.contentSize.height) in \(pages.bounds.height)")
            pages.setContentOffset(CGPoint(x: 0, y: -pages.adjustedContentInset.top + 90), animated: true)
            await wait(1)
            shots.append((name + " moved up", shot(host)))
            pages.setContentOffset(CGPoint(x: 0, y: -pages.adjustedContentInset.top), animated: true)
            await wait(1)
            pages.refreshControl?.beginRefreshing()
            pages.setContentOffset(CGPoint(x: 0, y: -pages.adjustedContentInset.top), animated: false)
            await wait(0.8)
            shots.append((name + " pulled down", shot(host)))
            pages.refreshControl?.endRefreshing()
            await wait(0.8)
            say("\(name) afterwards: offset \(pages.contentOffset.y), insets \(pages.adjustedContentInset.top)")
            away(host)
        }
        say("shelf: \(wrong) things wrong")
        high = true
    }
}
