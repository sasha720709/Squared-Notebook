import SwiftUI
import UIKit

/// Stands in for the folder of the app group, and for the AI that finds a place.
@MainActor enum Saves {
    nonisolated static let group = URL.temporaryDirectory.appending(path: "group")
    static var answer = ""
    static var asked: [String] = []
    static var save: (() -> Void)?
    static func answer(_ system: [[String: Any]]) -> String? {
        let words = system.compactMap { $0["text"] as? String }.joined()
        guard words.contains("leaves it to you where it goes") else { return nil }
        asked.append(words)
        return answer
    }
}

extension Try {
    /// Files from other apps: the window in the share menu and in the app, and where they end up.
    func saves() async {
        Key.allow(.claude, true)
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        try? FileManager.default.removeItem(at: Saves.group)
        try! FileManager.default.createDirectory(at: Saves.group, withIntermediateDirectories: true)
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), home = Home.shared
        Stage.now = Stage()
        Handed.listen()
        high = true
        func put(_ all: some View, _ size: CGSize, _ language: String = "en", dark: Bool = false) -> UIViewController {
            let right = ["he", "ar"].contains(language)
            let host = UIHostingController(rootView: AnyView(all.environment(store).environment(cloud).environment(icloud).environment(reading).environment(\.scenePhase, .active)
                .environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
            host.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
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
        func shot(_ view: UIView) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }
        }
        func beside(_ name: String, _ some: [UIImage]) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let wide = some.reduce(0) { $0 + $1.size.width + 12 }, tall = some.map(\.size.height).max() ?? 1
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: wide, height: tall), format: format).image { _ in
                var x = 0.0
                for one in some { one.draw(at: CGPoint(x: x, y: 0)); x += one.size.width + 12 }
            }))
        }
        for folder in store.folders(in: nil) { store.delete(.folder(folder.id)) }
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        let algorithms = store.addFolder("Algorithms", in: nil), graphs = store.addFolder("Graphs", in: algorithms.id), optics = store.addFolder("Optics", in: nil)
        for name in ["Linear algebra", "Physics lab", "Statistics"] { store.addFolder(name, in: nil) }
        let lecture = make(3, down: true), old = make(2, down: true)
        store.update(old) { ($0.name, $0.folder, $0.seen) = ("Old", optics.id, .now - 100) }
        store.update(lecture) { ($0.name, $0.folder, $0.seen, $0.open) = ("Shortest path", graphs.id, .now, 1) }
        func pdf(_ words: String, _ pages: Int = 2) -> URL {
            let file = URL.temporaryDirectory.appending(path: "\(words).pdf")
            try! UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 420, height: 594)).pdfData { page in
                for number in 1...pages { page.beginPage(); ("\(words), \(number)" as NSString).draw(at: CGPoint(x: 40, y: 60), withAttributes: [.font: UIFont.systemFont(ofSize: 20)]) }
            }.write(to: file)
            return file
        }
        func place(_ id: UUID?) -> String { store.parent(.notebook(id ?? UUID())).map { store.path($0).map(\.name).joined(separator: "/") } ?? "main" }
        func named(_ name: String) -> Notebook? { store.notebooks.first { $0.name == name } }
        func share(_ all: [(URL, Wish)]) async {
            for (file, wish) in all { try! Handed.put(try! Handed.draft(file, named: nil), wish) }
            Handed.call()
            await wait(1.6)
        }
        func left() -> Int { ((try? FileManager.default.contentsOfDirectory(at: Saves.group.appending(path: "Handed"), includingPropertiesForKeys: nil)) ?? []).count }

        let host = put(LibraryView(), CGSize(width: 840, height: 900))
        await wait(1)
        var rack = Rack.read()
        say("the share menu knows \(rack.folders.map(\.name)), \(rack.book?.name ?? "no notebook"), \(rack.ai ?? "no AI")")
        check(rack.folders.count == 6 && rack.book?.id == lecture && rack.ai == "Claude", "the share menu knows the wrong things")
        check(rack.usual == .ai, "the first time it is \(rack.usual)")
        for goal in [Wish.Goal.folder(nil), .folder(optics.id), .ai] {
            Rack.keep(goal)
            check(rack.usual == goal, "\(goal) came back as \(rack.usual)")
        }
        Rack.keep(.folder(optics.id)); Rack.keep(.book(lecture))
        check(rack.usual == .folder(optics.id), "a notebook was kept: \(rack.usual)")
        Rack.keep(.folder(UUID()))
        check(rack.usual == .ai, "a folder that is gone: \(rack.usual)")

        // What was given up is not taken in.
        let draft = try! Handed.draft(pdf("Given up"), named: "Given up.pdf")
        check(draft.name == "Given up" && Handed.take().isEmpty, "something not saved yet was taken")
        Handed.drop(draft)
        check(left() == 0, "\(left()) left after it was given up")

        UserDefaults.standard.set(false, forKey: "import.opens")
        await share([(pdf("Waves"), Wish(goal: .folder(optics.id), name: "Lecture 7: Light/Waves"))])
        check(place(named("Lecture 7: Light/Waves")?.id) == "Optics" && named("Lecture 7: Light/Waves")?.pages.count == 2, "a folder: \(store.notebooks.map(\.name)), \(place(named("Lecture 7: Light/Waves")?.id))")
        check(left() == 0, "\(left()) left over")
        await share([(pdf("Gone"), Wish(goal: .folder(UUID()), name: "Gone"))])
        check(named("Gone") != nil && place(named("Gone")?.id) == "main", "a folder that is gone: \(place(named("Gone")?.id))")

        // Two files behind the page that was open, one after the other.
        let before = store[lecture]!.pages
        await share([(pdf("First", 2), Wish(goal: .book(lecture), name: "First")), (pdf("Second", 3), Wish(goal: .book(lecture), name: "Second"))])
        let book = store[lecture]!, files = book.pages.map { book.print($0).map { "\($0.file.suffix(8).prefix(4))\($0.page)" } ?? "-" }
        say("into the notebook: \(files), open \(book.open), says \(home.word?.text ?? "nothing")")
        check(book.pages.count == 8 && Array(book.pages.prefix(2)) == Array(before.prefix(2)) && book.pages.last == before.last && book.open == 2, "the pages are in the wrong places")
        check(Set(files[2...3].map { $0.prefix(4) }).count == 1 && Set(files[4...6].map { $0.prefix(4) }).count == 1 && files[2].hasSuffix("0") && files[6].hasSuffix("2"), "the files are mixed")
        check(named("First") == nil, "it became a notebook too")
        await share([(pdf("Third", 1), Wish(goal: .book(UUID()), name: "Third"))])
        check(named("Third") != nil && place(named("Third")?.id) == "main", "a notebook that is gone")

        // The AI.
        let tags = store.foldersTopDown
        Saves.answer = "{\"folder\": \"f\(tags.firstIndex { $0.id == graphs.id }! + 1)\"}"
        await share([(pdf("Dijkstra"), Wish(goal: .ai, name: "Dijkstra's way"))])
        say("AI: \(home.word?.text ?? "nothing"), asked: \(Saves.asked.last?.replacingOccurrences(of: "\n", with: " / ").suffix(420) ?? "-")")
        check(place(named("Dijkstra's way")?.id) == "Algorithms/Graphs", "the AI: \(place(named("Dijkstra's way")?.id))")
        check(home.word?.undo != nil, "it can't be taken back")
        await wait(0.6)
        shots.append(("said on the home screen", shot(host.view)))
        home.word?.undo?()
        check(place(named("Dijkstra's way")?.id) == "main", "not taken back")
        Saves.answer = "Sure: {\"name\": \"Light \\\"and\\\" waves\", \"folder\": \"f\(tags.firstIndex { $0.id == optics.id }! + 1)\"}"
        await share([(pdf("30.12"), Wish(goal: .ai, name: nil))])
        check(place(named("Light \"and\" waves")?.id) == "Optics", "without a name: \(store.notebooks.map(\.name))")
        home.word?.undo?()
        check(named("30.12") != nil, "the name wasn't taken back")
        Saves.answer = "{\"folder\": null}"
        await share([(pdf("Cooking"), Wish(goal: .ai, name: "Cooking"))])
        check(place(named("Cooking")?.id) == "main" && home.word?.undo == nil, "nothing fits: \(place(named("Cooking")?.id))")
        say("nothing fits: \(home.word?.text ?? "nothing")")
        let count = Saves.asked.count
        await Organizer.tidy(store, reading)
        await wait(0.3)
        check(Saves.asked.count == count, "it is asked again")
        // As when somebody has moved it before the AI answers.
        store.move(.notebook(named("Cooking")!.id), to: optics.id)
        Organizer.house(named("Cooking")!.id, naming: false, store)
        await wait(0.3)
        check(place(named("Cooking")?.id) == "Optics" && Saves.asked.count == count, "it was moved although somebody had put it somewhere")

        // Another app opens a file here.
        home.word = nil
        NotificationCenter.default.post(name: Notification.Name("opened"), object: pdf("Opened"))
        await wait(1.2)
        check(presentedViewController != nil || host.presentedViewController != nil, "no window came")
        if let over = presentedViewController ?? host.presentedViewController { over.traitOverrides.activeAppearance = .active; await wait(0.6); say("window \(over.view.bounds.size)"); shots.append(("another app opens a file here", shot(over.view))) }
        let sheet = named("Opened")
        check(sheet == nil, "it was taken in without asking")
        Saves.save?()
        await wait(2)
        check(named("Opened") != nil && presentedViewController == nil, "after Save: \(store.notebooks.map(\.name))")
        UserDefaults.standard.set(true, forKey: "import.opens")
        await share([(pdf("Fourth", 1), Wish(goal: .book(lecture), name: nil))])
        await wait(1)
        let desk = Desk.opened.last
        say("open: \(desk?.notebook.flatMap { store[$0]?.name } ?? "nothing"), page \(desk?.at ?? -1) of \(desk?.count ?? 0)")
        check(desk?.notebook == lecture && desk?.at == 3 && desk?.count == 9, "it isn't open at the new page")
        await share([(pdf("Fifth", 2), Wish(goal: .book(lecture), name: nil))])
        check(Desk.opened.last?.at == 4 && Desk.opened.last?.count == 11 && store[lecture]?.pages.count == 11, "into an open notebook: page \(Desk.opened.last?.at ?? -1) of \(Desk.opened.last?.count ?? 0)")
        away(host)
        await wait(0.5)

        // The window in the share menu.
        rack = Rack.read()
        func window(_ rack: Rack, _ files: [String], _ goal: Wish.Goal?, _ size: CGSize = CGSize(width: 540, height: 620), _ language: String = "en", dark: Bool = false, step: Handing.Step = .asking) async -> UIImage {
            let state = Handing(), choice = Choice(rack, files.map { Choice.File(id: $0, name: $0) })
            if let goal { choice.goal = goal }
            (state.choice, state.step) = (choice, step)
            let one = put(HandingView(state: state) {} save: {}.background(Color(.systemBackground)), size, language, dark: dark)
            await wait(0.6)
            defer { away(one) }
            return shot(one.view)
        }
        beside("the share menu: the AI, a folder", [await window(rack, ["30.12"], .ai), await window(rack, ["30.12"], .folder(graphs.id))])
        beside("into the notebook, dark; done", [await window(rack, ["30.12"], .book(lecture), dark: true), await window(rack, ["30.12"], .folder(graphs.id), step: .done)])
        beside("no name, many files", [await window(rack, [""], .ai), await window(rack, ["Lecture 1", "Lecture 2", "Lecture 3", "Lecture 4", "Lecture 5"], .folder(nil))])
        var many = rack
        for number in 1...30 { many.folders.append(.init(id: UUID(), name: "Course number \(number) with quite a long name that goes on and on", parent: number % 3 == 0 ? optics.id : nil)) }
        many.ai = nil
        beside("many folders without an AI; Hebrew", [await window(many, ["30.12"], .folder(graphs.id)), await window(rack, ["30.12"], .folder(graphs.id), CGSize(width: 540, height: 620), "he")])
        beside("iPhone; Russian, German", [await window(rack, ["30.12"], .ai, CGSize(width: 375, height: 640)), await window(rack, [""], .ai, CGSize(width: 375, height: 640), "ru"), await window(.empty, ["30.12"], nil, CGSize(width: 375, height: 640), "de")])
        say("saves: \(wrong) things wrong")
    }
}
