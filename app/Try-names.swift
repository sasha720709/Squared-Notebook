import SwiftUI
import UIKit

extension Try {
    /// "names": long names of folders in the header and in the menu on the left, in every width a window can have, at the
    /// top and moved up. Pictures: no name may end with three dots, and a short one has to be as large as ever.
    func names() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), home = Home.shared, kept = UserDefaults.standard
        kept.set(true, forKey: "welcomed")
        kept.set(News.updates.count, forKey: "news")
        First.shared.done()
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        for one in store.folders(in: nil) { store.delete(.folder(one.id)) }
        home.pinsOpen = false
        home.foldersOpen = true

        let all = ["Linear algebra and its many applications in economics", "Математический анализ и дифференциальные уравнения", "אלגברה לינארית ויישומיה הרבים בכלכלה ובמדעי המחשב", "Optics"]
        let folders = all.map { name in store.addFolder(name, in: nil).id }
        for folder in folders {
            for index in 0..<9 {
                let book = make(1, down: false)
                store.update(book) { ($0.name, $0.folder) = ("Notes \(index + 1)", folder) }
            }
        }

        func show(_ name: String, _ folder: UUID, _ width: Double, open: Bool, low: Bool, right: Bool = false) async {
            let size = CGSize(width: width, height: open ? 560 : 300), narrow = width < 600
            (home.open, home.over) = (open && !narrow, open && narrow)
            home.top.low = false
            let page = NavigationStack { FolderView(id: folder, path: .constant([.folder(folder)])) }
            let host = UIHostingController(rootView: AnyView(page.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Talk()).environment(Tabs())
                .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
            host.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = narrow ? .compact : .regular
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(1)
            if low {
                func scrolls(_ root: UIView) -> [UIScrollView] { ((root as? UIScrollView).map { [$0] } ?? []) + root.subviews.flatMap(scrolls) }
                let most = scrolls(host.view).max { $0.contentSize.height < $1.contentSize.height }
                most?.setContentOffset(CGPoint(x: 0, y: 60), animated: false)
                await wait(1)
                check(home.top.low, "\(name): it isn't moved up")
            }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1.5
            shots.append((name, UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }

        for width in [375.0, 507, 834] {
            await show("\(Int(width)), long", folders[0], width, open: false, low: false)
            await show("\(Int(width)), long, moved up", folders[0], width, open: false, low: true)
        }
        await show("375, Russian", folders[1], 375, open: false, low: false)
        await show("507, Hebrew", folders[2], 507, open: false, low: false, right: true)
        await show("507, Hebrew, moved up", folders[2], 507, open: false, low: true, right: true)
        await show("507, short", folders[3], 507, open: false, low: false)
        await show("507, short, moved up", folders[3], 507, open: false, low: true)
        await show("507, the menu", folders[0], 507, open: true, low: false)
        await show("834, the menu", folders[0], 834, open: true, low: false)
        await show("834, the menu, Hebrew", folders[2], 834, open: true, low: false, right: true)
        (home.open, home.over) = (true, false)
        say("NAMES \(shots.count) pictures")
    }
}
