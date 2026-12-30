import SwiftUI
import UIKit

extension Try {
    /// Every theme, light and dark: the home screen, the page where it is chosen, and a notebook.
    func hello() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        First.shared.done()
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        for key in ["bar", "bar.board", "bar.canvas", "dock", "bar.solid", "bar.glass"] { UserDefaults.standard.removeObject(forKey: key) }
        let maths = store.addFolder("Maths", in: nil).id, physics = store.addFolder("Physics", in: nil).id
        _ = store.addFolder("Empty one", in: nil).id
        let book = make(3, down: false)
        store.update(book) { $0.name = "Linear algebra" }
        _ = store.add("Optics", in: physics, cover: Painted.cover(.waves, .plum))
        _ = store.add("Analysis", in: maths)
        _ = store.add("Algorithms", in: nil, cover: Painted.cover(.grid, .sky))
        Home.shared.open = true
        Home.shared.foldersOpen = true
        func put(_ all: some View, _ size: CGSize, dark: Bool) -> UIViewController {
            let host = UIHostingController(rootView: AnyView(all.tint(Color.accent).environment(store).environment(cloud).environment(icloud).environment(reading)))
            addChild(host)
            host.overrideUserInterfaceStyle = dark ? .dark : .light
            host.traitOverrides.activeAppearance = .active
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
        let more = CommandLine.arguments.contains("more")
        let home = more ? nil : put(LibraryView(), CGSize(width: 1100, height: 720), dark: false)
        for dark in [false, true] {
            for theme in ColorTheme.allCases where dark || !theme.night {
                if more, ![.classic, .mint, .orange, .cyberpunk].contains(theme) { continue }
                // The same screen all the time: does it follow by itself?
                Themes.shared.now = theme
                if let home {
                    home.overrideUserInterfaceStyle = dark ? .dark : .light
                    await wait(0.9)
                    shots.append(("\(theme.rawValue) \(dark ? "dark" : "light")", shot(home)))
                    continue
                }
                let sheet = put(Customize(), CGSize(width: 620, height: 640), dark: dark)
                await wait(1)
                shots.append(("\(theme.rawValue), chosen", shot(sheet)))
                away(sheet)
                let page = put(NotebookView(id: book, path: .constant([])), CGSize(width: 1100, height: 400), dark: dark)
                await wait(1.4)
                shots.append(("\(theme.rawValue), a notebook", shot(page)))
                away(page)
                guard theme != .classic else { continue }
                let settings = put(SettingsView(), CGSize(width: 620, height: 500), dark: dark)
                await wait(0.8)
                shots.append(("\(theme.rawValue), settings", shot(settings)))
                away(settings)
                let organize = put(ZStack { Color.desk; OrganizeView() }, CGSize(width: 620, height: 260), dark: dark)
                await wait(0.8)
                shots.append(("\(theme.rawValue), organize", shot(organize)))
                away(organize)
            }
        }
        Themes.shared.now = .classic
        high = true
    }
}

enum Painted { static func cover(_ pattern: CoverArt.Pattern, _ tone: CoverArt.Tone) -> String { CoverArt(pattern: pattern, tone: tone).kept } }
