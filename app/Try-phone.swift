import SwiftUI
import UIKit

/// The home screen with folders and a notebook on top of it.
private struct Way: View {
    @State var path: [Route]
    var body: some View {
        NavigationStack(path: $path) {
            FolderView(id: nil, path: $path)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .folder(let id): FolderView(id: id, path: $path)
                    case .notebook(let id): NotebookView(id: id, path: $path).id(id)
                    }
                }
        }
        .onChange(of: path) { say("the way is now \(path.count) long") }
    }
}

/// Whether what comes up as a sheet knows what the page below it knows, and from the start.
private struct Probe: View {
    @Environment(Store.self) private var store: Store?
    @State private var open = false
    let name: String
    var low = true
    var body: some View {
        Color.yellow.onAppear { open = true }
            .sheet(isPresented: $open) { if low { Inner(name: name).presentationDetents([.medium, .large]) } else { Inner(name: name) } }
    }
    struct Inner: View {
        @Environment(Store.self) private var store: Store?
        let name: String
        var body: some View {
            let _ = say("\(name): asked for its body, knows the store: \(store != nil)")
            Color.green
        }
    }
}

extension Try {
    /// The app as on an iPhone: its welcome, its home screen, and whether the sign of the AI jumps in a notebook.
    func phone() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        for key in ["welcomed", "news", "clues", "ai.asked"] { UserDefaults.standard.removeObject(forKey: key) }
        let first = First.shared
        check(Phone.here && !LibraryView.pad, "this isn't an iPhone")
        func put(_ all: some View, _ size: CGSize, dark: Bool = false) -> UIViewController {
            let host = UIHostingController(rootView: AnyView(all.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Talk())))
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = .compact
            host.traitOverrides.verticalSizeClass = size.height < 500 ? .compact : .regular
            host.traitOverrides.userInterfaceStyle = dark ? .dark : .light
            if CommandLine.arguments.contains("island"), size.height > 700 { host.additionalSafeAreaInsets.top = 18 }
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
        func shot(_ host: UIViewController, _ part: CGRect? = nil, _ scale: CGFloat = 1) -> UIImage {
            let format = UIGraphicsImageRendererFormat(), part = part ?? host.view.bounds
            format.scale = scale
            return UIGraphicsImageRenderer(size: part.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds.offsetBy(dx: -part.minX, dy: -part.minY), afterScreenUpdates: false) }
        }
        func all<Kind: UIView>(_ kind: Kind.Type, in view: UIView) -> [Kind] { view.subviews.flatMap { ($0 as? Kind).map { [$0] } ?? [] + all(kind, in: $0) } }
        /// Several pictures beside each other.
        func sheet(_ name: String, _ some: [UIImage]) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let wide = some.reduce(0) { $0 + $1.size.width + 12 }, tall = some.map(\.size.height).max() ?? 0
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: wide, height: tall), format: format).image { context in
                UIColor.gray.setFill()
                context.fill(CGRect(x: 0, y: 0, width: wide, height: tall))
                var x = 0.0
                for one in some { one.draw(at: CGPoint(x: x, y: 0)); x += one.size.width + 12 }
            }))
        }
        let small = CGSize(width: 375, height: 667), usual = CGSize(width: 393, height: 852)

        if CommandLine.arguments.contains("hello") {
            var upright: [UIImage] = [], low: [UIImage] = []
            for (size, dark) in [(small, false), (CGSize(width: 320, height: 568), true), (usual, false), (CGSize(width: 440, height: 956), true)] {
                let one = put(Welcome(), size, dark: dark)
                await wait(4)
                upright.append(shot(one))
                away(one)
            }
            sheet("the welcome upright", upright)
            for (size, dark) in [(CGSize(width: 667, height: 375), true), (CGSize(width: 852, height: 393), false)] {
                let one = put(Welcome(), size, dark: dark)
                await wait(4)
                low.append(shot(one))
                away(one)
            }
            sheet("the welcome on its side", low)
            var others: [UIImage] = []
            for language in ["de", "ru", "fr", "he"] {
                let one = put(Welcome().environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, language == "he" ? .rightToLeft : .leftToRight), small)
                await wait(4)
                others.append(shot(one))
                if let scroll = all(UIScrollView.self, in: one.view).first { say("\(language): \(Int(scroll.contentSize.height)) high in \(Int(scroll.bounds.height - scroll.adjustedContentInset.top - scroll.adjustedContentInset.bottom))") }
                away(one)
            }
            sheet("the welcome in German, Russian, French and Hebrew", others)
            let large = put(Welcome().dynamicTypeSize(.accessibility1), usual)
            await wait(4)
            let one = shot(large)
            if let scroll = all(UIScrollView.self, in: large.view).first { say("large letters: \(Int(scroll.contentSize.height)) high in \(Int(scroll.bounds.height))") }
            away(large)
            sheet("very large letters", [one])
            say("phone: \(wrong) things wrong")
            high = true
            return
        }

        // Some notebooks and folders.
        let term = store.addFolder("Semester 1", in: nil), lab = store.addFolder("Physics lab with a long name", in: term.id)
        for (name, folder, cover) in [("Optics", term.id, "waves.navy"), ("Linear algebra", term.id, nil), ("Thermodynamics", nil, "stripes.sand"), ("Quick note 3", nil, nil), ("Mechanics", lab.id, nil)] as [(String, UUID?, String?)] {
            let book = make(3, down: false)
            store.update(book) { ($0.name, $0.folder, $0.cover) = (name, folder, cover) }
            store.touch(book)
        }
        first.begin(store)
        check(!first.open, "the welcome lies over notebooks that are there already")
        if CommandLine.arguments.contains("inside") {
            // What is done with a notebook on an iPhone: asking, its pages, typing it up, and the settings.
            let book = store.recent[0].id
            Key.allow(.claude, CommandLine.arguments.contains("key") ? true : nil)
            let turns = [Turn(text: "Is this right?", answer: "Almost. The sign in the second line is wrong:\n\n$$\\int_0^1 x^2\\,dx = \\left[\\frac{x^3}{3}\\right]_0^1 = \\frac13$$\n\nThe rest is **right**, and $e^{i\\pi} = -1$ was used well."),
                         Turn(text: "Explain this page", answer: "It shows where the light bends.\n\n1. Snell's law: $n_1 \\sin\\alpha = n_2 \\sin\\beta$\n2. The limit for total reflection\n3. An example with glass")]
            try! Disk.write(JSONEncoder().encode(turns), to: Disk.folder(book).appending(path: "chat.json"))
            func window() -> UIImage {
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let window = view.window!
                return UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
            }
            for (name, one, overrides) in [("nothing set, low", AnyView(Probe(name: "nothing set, low")), 0), ("nothing set, whole", AnyView(Probe(name: "nothing set, whole", low: false)), 0), ("narrow", AnyView(Probe(name: "narrow")), 1), ("light", AnyView(Probe(name: "light")), 2), ("active", AnyView(Probe(name: "active")), 3), ("in a stack", AnyView(NavigationStack { Probe(name: "in a stack") }), 0)] {
                let page = UIHostingController(rootView: AnyView(one.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Talk())))
                if overrides == 1 { page.traitOverrides.horizontalSizeClass = .compact }
                if overrides == 2 { page.traitOverrides.userInterfaceStyle = .light }
                if overrides == 3 { page.traitOverrides.activeAppearance = .active }
                addChild(page)
                page.view.frame = CGRect(origin: .zero, size: usual)
                view.addSubview(page.view)
                page.didMove(toParent: self)
                await wait(1.5)
                say("\(name): over it \(String(describing: page.presentedViewController.map { type(of: $0) }))")
                page.dismiss(animated: false)
                await wait(0.5)
                away(page)
            }
            say("system \(ProcessInfo.processInfo.operatingSystemVersionString)")
            for (size, dark) in [(usual, false), (small, true)] {
                let open = put(NavigationStack { NotebookView(id: book, path: .constant([.notebook(book)])).id(book) }, size, dark: dark)
                await wait(1.5)
                var some = [shot(open)]
                say("opened")
                Desk.opened.last?.togglePanel()
                await wait(2.5)
                some.append(shot(open))
                say("asked")
                Desk.opened.last?.togglePanel()
                await wait(0.6)
                say("answers closed")
                Desk.opened.last?.toggleOverview()
                say("opening the pages")
                await wait(1.5)
                say("overview, over it \(String(describing: open.presentedViewController.map { type(of: $0) }))")
                let whole = window()
                some.append(whole)
                Desk.opened.last?.toggleOverview()
                await wait(1.5)
                say("overview closed")
                Desk.opened.last?.toggleStill()
                await wait(1)
                some.append(shot(open))
                Desk.opened.last?.toggleStill()
                away(open)
                sheet("a notebook, asking, its pages, reading \(Int(size.width))", some)
            }
            var others: [UIImage] = []
            for (one, name) in [(AnyView(CopyView(id: book)), "typing"), (AnyView(SettingsView()), "settings"), (AnyView(AISheet()), "the AI")] {
                say(name)
                let page = put(one, usual)
                await wait(1.2)
                others.append(shot(page))
                away(page)
            }
            sheet("typing it up, settings, the AI", others)
            say("phone: \(wrong) things wrong")
            high = true
            return
        }
        if CommandLine.arguments.contains("back") {
            // Going back by swiping: who decides about it, and is the bar there only in a notebook?
            let book = store.recent[0].id
            for (name, path) in [("home", []), ("a folder in a folder", [.folder(term.id), .folder(lab.id)]), ("a notebook", [.folder(term.id), .folder(lab.id), .notebook(book)])] as [(String, [Route])] {
                let host = put(Way(path: path), usual)
                await wait(1.5)
                func stacks(_ one: UIViewController) -> [UINavigationController] { ((one as? UINavigationController).map { [$0] } ?? []) + one.children.flatMap(stacks) }
                guard let stack = stacks(host).first else { check(false, name + ": no stack"); away(host); continue }
                func state() -> String {
                    let swipe = stack.interactivePopGestureRecognizer
                    var more = ""
                    if #available(iOS 26, *) { let other = stack.interactiveContentPopGestureRecognizer; more = ", from anywhere: \(other.map { "\($0.isEnabled) \($0.delegate.map { String(describing: type(of: $0)) } ?? "nobody")" } ?? "none")" }
                    return "\(stack.viewControllers.count) pages, bar hidden \(stack.isNavigationBarHidden), swipe from the edge \(swipe?.isEnabled == true) asks \(swipe?.delegate.map { String(describing: type(of: $0)) } ?? "nobody") which says \(swipe.flatMap { $0.delegate?.gestureRecognizerShouldBegin?($0) }.map(String.init) ?? "nothing")" + more
                }
                say("\(name): " + state())
                check(stack.viewControllers.count == path.count + 1, name + ": wrong number of pages")
                check(stack.interactivePopGestureRecognizer.flatMap { $0.delegate?.gestureRecognizerShouldBegin?($0) } == !path.isEmpty, name + ": the swipe back is wrong")
                while stack.viewControllers.count > 1 {
                    stack.popViewController(animated: true)
                    await wait(1.2)
                    say("\(name), one back: " + state())
                }
                shots.append((name + ", back at home", shot(host)))
                away(host)
            }
            say("phone: \(wrong) things wrong")
            high = true
            return
        }
        let home = put(LibraryView(), usual)
        var early: [UIImage] = []
        for _ in 0..<4 { await wait(0.12); early.append(shot(home)) }
        sheet("the home screen as it comes", early)
        await wait(1.5)
        var pages = [shot(home)]
        first.done()
        let start = CACurrentMediaTime()
        await wait(1.8)
        var frames: [(Double, UIImage)] = []
        while CACurrentMediaTime() - start < 2.9 {
            let now = CACurrentMediaTime() - start
            if now > 1.9 { frames.append((now, shot(home, CGRect(x: 193, y: 0, width: 200, height: 76)))) }
            await wait(0.03)
        }
        func strip(_ name: String, _ frames: [(Double, UIImage)]) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: 1236, height: Double((frames.count + 5) / 6) * 80), format: format).image { _ in
                for (index, one) in frames.enumerated() {
                    let at = CGPoint(x: Double(index % 6) * 206, y: Double(index / 6) * 80)
                    one.1.draw(at: at)
                    (String(format: "%.2f", one.0) as NSString).draw(at: CGPoint(x: at.x + 4, y: at.y + 58), withAttributes: [.font: UIFont.systemFont(ofSize: 12)])
                }
            }))
        }
        strip("the settings jump", frames)
        say("settings jumped \(first.jumps[.settings] ?? 0) times")
        check((first.jumps[.settings] ?? 0) > 0, "the settings never jumped")
        // Moved up, the header is small.
        func scroll(_ host: UIViewController) -> UIScrollView? { all(UIScrollView.self, in: host.view).filter { $0.bounds.height > 300 }.last }
        scroll(home)?.setContentOffset(CGPoint(x: 0, y: 160), animated: true)
        await wait(1.2)
        pages.append(shot(home))
        scroll(home)?.setContentOffset(CGPoint(x: 0, y: -(scroll(home)?.adjustedContentInset.top ?? 0)), animated: true)
        await wait(1.2)
        // Pulled down.
        if let view = scroll(home) {
            say("at rest: offset \(view.contentOffset.y), insets \(view.contentInset.top) and \(view.adjustedContentInset.top), a sign for pulling \(view.refreshControl != nil)")
            view.refreshControl?.beginRefreshing()
            view.setContentOffset(CGPoint(x: 0, y: -view.adjustedContentInset.top), animated: false)
            await wait(0.8)
            say("pulled: offset \(view.contentOffset.y), insets \(view.contentInset.top) and \(view.adjustedContentInset.top), the sign at \(view.refreshControl.map { $0.convert($0.bounds, to: home.view) } ?? .zero)")
            pages.append(shot(home))
            view.refreshControl?.endRefreshing()
            await wait(0.8)
        }
        // Searching.
        if let field = all(UITextField.self, in: home.view).first {
            _ = field.becomeFirstResponder()
            await wait(0.5)
            field.insertText("opt")
            await wait(1.2)
            pages.append(shot(home))
        } else { check(false, "there is no search field") }
        away(home)
        sheet("the home screen: at first, moved up, pulled down, searching", pages)

        // A folder in a folder, and small and sideways.
        var others: [UIImage] = []
        for (id, size, dark, moved) in [(term.id, usual, false, false), (lab.id, usual, true, true), (term.id, usual, false, true), (term.id, small, false, true)] as [(UUID, CGSize, Bool, Bool)] {
            let one = put(NavigationStack { FolderView(id: id, path: .constant([.folder(id)])) }, size, dark: dark)
            await wait(1)
            if moved {
                scroll(one)?.setContentOffset(CGPoint(x: 0, y: 90), animated: false)
                await wait(1)
            }
            others.append(shot(one))
            away(one)
        }
        sheet("folders", others)
        let wide = put(LibraryView(), CGSize(width: 852, height: 393))
        await wait(1)
        sheet("the home screen on its side", [shot(wide)])
        away(wide)

        // A notebook: the sign of the AI jumps in the bar at the top.
        let book = store.recent[0].id
        for (size, name) in [(usual, "upright"), (CGSize(width: 852, height: 393), "on its side")] {
            first.done()
            let open = put(NavigationStack { NotebookView(id: book, path: .constant([.notebook(book)])).id(book) }, size)
            let before = first.jumps[.ask] ?? 0
            await wait(0.6)
            first.leave()
            let start = CACurrentMediaTime()
            await wait(1.7)
            var frames: [(Double, UIImage)] = []
            while CACurrentMediaTime() - start < 2.9 {
                frames.append((CACurrentMediaTime() - start, shot(open, CGRect(x: size.width - 200, y: 0, width: 200, height: 76))))
                await wait(0.03)
            }
            say("\(name): the AI jumped \((first.jumps[.ask] ?? 0) - before) times, bars \(all(UINavigationBar.self, in: open.view).map { "\($0.frame) \($0.isHidden)" })")
            strip("the AI jumps, " + name, frames)
            sheet("a notebook " + name, [shot(open)])
            away(open)
            first.home()
        }
        // With the way back, as it stands in the app: is there room for every button on a small iPhone too?
        for size in [CGSize(width: 375, height: 667), usual, CGSize(width: 402, height: 874), CGSize(width: 440, height: 956)] {
            struct Inside: View {
                let book: UUID
                @State var path = [1]
                var body: some View { NavigationStack(path: $path) { Text(verbatim: "").navigationDestination(for: Int.self) { _ in NotebookView(id: book, path: .constant([.notebook(book)])).id(book) } } }
            }
            let open = put(Inside(book: book), size)
            await wait(1.6)
            func words(_ view: UIView) -> [String] {
                if view.isHidden || view.alpha < 0.05 { return [] }
                let own = view.isAccessibilityElement ? [view.accessibilityLabel].compactMap { $0 } : [], inner = (view.accessibilityElements ?? []).compactMap { ($0 as? NSObject)?.accessibilityLabel }
                return own + inner + view.subviews.flatMap(words)
            }
            let bar = all(UINavigationBar.self, in: open.view).first
            say("\(Int(size.width)) wide: \(bar.map { words($0) } ?? [])")
            sheet("a notebook \(Int(size.width)) wide", [shot(open, CGRect(x: 0, y: 0, width: size.width, height: 130), 2)])
            away(open)
        }
        say("phone: \(wrong) things wrong")
        high = true
    }
}
