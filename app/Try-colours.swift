import SwiftUI
import UIKit

extension Try {
    /// A notebook, the AI beside it, the bar editor and small windows in some of the themes.
    func colours() async {
        let book = make(3, down: false)
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        store.update(book) { $0.name = "Optics" }
        UserDefaults.standard.set(true, forKey: "welcomed")
        func snap(_ all: some View, _ size: CGSize, _ seconds: Double = 0.9) async -> UIImage {
            let root = all.environment(store).environment(cloud).environment(icloud).environment(reading).tint(ColorTheme.now == .classic ? nil : Color.vivid)
            let host = UIHostingController(rootView: root)
            addChild(host)
            host.traitOverrides.activeAppearance = .active
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(seconds)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
            return image
        }
        // The page about the AI and its settings, in some languages.
        if CommandLine.arguments.contains("ai") {
            for (theme, dark, language) in [(ColorTheme.classic, false, "en"), (.classic, true, "ru"), (.mint, false, "he"), (.classic, false, "de")] {
                Themes.shared.now = theme
                view.overrideUserInterfaceStyle = dark ? .dark : .light
                await wait(0.3)
                let size = CGSize(width: 588, height: 700), way: LayoutDirection = language == "he" ? .rightToLeft : .leftToRight
                func said(_ one: some View) -> some View { one.environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, way) }
                Key.allow(.claude, CommandLine.arguments.contains("key") ? true : nil)
                let parts = [await snap(said(NavigationStack { YourAI() }), size), await snap(said(NavigationStack { AISettings() }), CGSize(width: 588, height: 1150)), await snap(said(SettingsView()), size), await snap(said(NavigationStack { YourAI() }), CGSize(width: 375, height: 700)), await snap(said(NavigationStack { RemoteSettings() }), size), await snap(said(NavigationStack { LocalSettings() }), CGSize(width: 588, height: 1150)), await snap(said(Customize()), CGSize(width: 588, height: 1150)), await snap(said(NavigationStack { KeepingPage() }), size)]
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                shots.append(("your AI " + language, UIGraphicsImageRenderer(size: CGSize(width: 2368, height: 2320), format: format).image { _ in for (at, image) in parts.enumerated() { image.draw(at: CGPoint(x: at % 4 * 592, y: at / 4 * 1160)) } }))
            }
            high = true
            return say("colours: \(wrong) things wrong")
        }
        let some: [(ColorTheme, Bool)] = CommandLine.arguments.contains("light") ? [(.classic, false), (.mint, false), (.orange, false)] : [(.classic, true), (.purple, true), (.cyberpunk, true)]
        for (theme, dark) in some {
            Themes.shared.now = theme
            UserDefaults.standard.set(dark ? "dark" : "light", forKey: Look.key)
            view.overrideUserInterfaceStyle = dark ? .dark : .light
            Look.use()
            await wait(0.3)
            let desk = Desk(), chat = Chat()
            desk.open(book, in: store, reading: false)
            chat.open(book)
            let room = CGSize(width: 360, height: 420)
            let parts: [(UIImage, CGPoint)] = [
                (await snap(NotebookView(id: book, path: .constant([])), CGSize(width: 820, height: 420), 1.2), .zero),
                (await snap(AskPanel(id: book, desk: desk, chat: chat, form: .column, area: room), room), CGPoint(x: 820, y: 0)),
                (await snap(BarEditor(), CGSize(width: 744, height: 440)), CGPoint(x: 0, y: 424)),
                (await snap(ZStack { Color.desk; NewNotebook(namer: nil) { _, _ in }.background(Color.card.opacity(0.6), in: RoundedRectangle(cornerRadius: 30)) }, CGSize(width: 432, height: 440)), CGPoint(x: 748, y: 424)),
                (await snap(Customize(), CGSize(width: 588, height: 560)), CGPoint(x: 0, y: 868)),
                (await snap(SettingsView(), CGSize(width: 588, height: 560)), CGPoint(x: 592, y: 868)),
            ]
            desk.close()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((theme.rawValue + (dark ? ", dark" : ", light"), UIGraphicsImageRenderer(size: CGSize(width: 1180, height: 1428), format: format).image { _ in for (image, at) in parts { image.draw(at: at) } }))
        }
        high = true
        say("colours: \(wrong) things wrong")
    }
}
