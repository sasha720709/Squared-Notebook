import SwiftUI
import UIKit

/// The round button of the iPhone's home screen, with a made-up AI.
private struct Files: View {
    static var path: [Route] = []
    @State private var path: [Route] = []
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
        .onChange(of: path) { Self.path = path }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("go"))) { path = $0.object as? [Route] ?? [] }
    }
}

extension Try {
    func talking() async {
        let key = CommandLine.arguments.contains("key"), dark = CommandLine.arguments.contains("dark")
        Key.allow(.claude, key ? true : nil)
        UserDefaults.standard.set(true, forKey: "welcomed")
        LocalModel.usual.here = CommandLine.arguments.contains("qwen")
        UserDefaults.standard.set(false, forKey: "talk.hint")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), stage = Stage(), pad = CommandLine.arguments.contains("pad"), own = Talk()
        Stage.now = stage
        high = true
        let size = pad ? CGSize(width: 820, height: 900) : CGSize(width: 393, height: 852)
        // What the line before has left behind would be meant as well.
        for old in store.notebooks { store.update(old.id) { $0.name = "Older" } }
        let term = store.addFolder("Semester 1", in: nil), algebra = store.addFolder("Algebra", in: nil)
        for (name, folder, cover) in [("Optics", term.id, "waves.navy"), ("Linear algebra", algebra.id, nil), ("Eigenvalues lecture", nil, "stripes.sand"), ("Exercise sheet 4", nil, nil), ("Mechanics", term.id, nil)] as [(String, UUID?, String?)] {
            let book = make(3, down: false)
            store.update(book) { ($0.name, $0.folder, $0.cover) = (name, folder, cover) }
            store.touch(book)
        }
        First.shared.begin(store)
        func put() -> UIViewController {
            let host = UIHostingController(rootView: AnyView((pad ? AnyView(LibraryView()) : AnyView(Files().environment(own))).environment(store).environment(cloud).environment(icloud).environment(reading).environment(Tabs())))
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = pad ? .regular : .compact
            host.traitOverrides.verticalSizeClass = .regular
            host.traitOverrides.userInterfaceStyle = dark ? .dark : .light
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            return host
        }
        let host = put()
        await wait(1)
        guard let talk = pad ? Talk.last : own else { return check(false, "there is no button") }
        var row: [UIImage] = []
        func shot() {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            row.append(UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) })
        }
        func sheet(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: Double(row.count) * (size.width + 12) - 12, height: size.height), format: format).image { _ in
                for (index, one) in row.enumerated() { one.draw(at: CGPoint(x: Double(index) * (size.width + 12), y: 0)) }
            }))
        }
        func fields(_ view: UIView) -> [UIView] { (view is UITextField || view is UITextView ? [view] : []) + view.subviews.flatMap(fields) }
        func hold() {
            // No microphone here: as if somebody were speaking.
            talk.hold()
            talk.voice.state = .listening
            talk.voice.levels = (0..<70).map { 0.12 + 0.75 * abs(sin(Double($0) * 0.55) * cos(Double($0) * 0.17)) }
        }
        await wait(2)
        shot()
        if CommandLine.arguments.contains("qwen") {
            check(!Talk.able && Talk.some && Job.organizing.model.here, "the AI on this device is taken for another")
            talk.show()
            await wait(1.6)
            shot()
            talk.close()
            let at = store.recent.firstIndex { $0.name == "Eigenvalues lecture" }!, loose = store.recent[at].id
            // One of them is the right one: the others don't fit tag and name.
            let all = (1...8).map { #"{"tag": "n\#($0)", "title": "Eigenvalues lecture", "folder": ["Algebra"]}"# }.joined(separator: ", ")
            stage.plain = #"{"changes": [\#(all)]}"#
            Organizing.shared.start("", store, reading)
            await wait(2)
            check(store[loose]?.folder == algebra.id, "it wasn't tidied up")
            check(Home.shared.word?.undo != nil, "nothing says that it was tidied up")
            shot()
            talk.show()
            await wait(1.6)
            shot()
            talk.close()
            Organizing.shared.undo()
            check(store[loose]?.folder == nil && Organizing.shared.last == nil, "the tidying up wasn't taken back")
            sheet("with the AI on this device")
            say("talk: \(wrong) things wrong")
            return
        }
        if !key {
            check(!Talk.able, "nobody can answer, and it says somebody can")
            NotificationCenter.default.post(name: Notification.Name("seek"), object: nil)
            _ = fields(host.view).first?.becomeFirstResponder()
            await wait(1.2)
            shot()
            (fields(host.view).first as? UITextField)?.insertText("eigen")
            await wait(1.5)
            shot()
            sheet("without an AI")
            say("talk: \(wrong) things wrong")
            return
        }
        check(Talk.able, "Claude is there, and it says nobody is")
        store.update(store.notebooks.first { $0.name == "Exercise sheet 4" }!.id) { $0.quick = true }
        let begun = CACurrentMediaTime()
        talk.show()
        for _ in 0..<2 {
            await wait(1.2)
            shot()
            say("shown after \(CACurrentMediaTime() - begun): open \(talk.open), fields \(fields(host.view).map { "\(type(of: $0)) \($0.convert($0.bounds, to: host.view))" })")
        }
        talk.close()
        await wait(0.6)
        hold()
        await wait(1.6)
        check(talk.held && talk.open, "it isn't held")
        shot()
        // The words come, and the finger is gone.
        talk.voice.state = .off
        _ = await talk.letGo([])
        func ask(_ words: String, in folder: UUID? = nil, _ script: [(String, [(String, [String: Any])])]) async {
            stage.script = script
            talk.show()
            talk.ask(words, in: folder, store, cloud, reading)
            for _ in 0..<100 { await wait(0.1); if !talk.chat.busy { break } }
            check(!talk.chat.busy, "it never ends: \(words)")
            await wait(1)
        }
        func tag(_ name: String) -> String {
            let text = String(describing: stage.around)
            guard let at = text.range(of: "“\(name)”") else { return "?" }
            return String(text[..<at.lowerBound].split(separator: "[").last?.split(separator: "]").first ?? "?")
        }
        // Once, so that the list was seen.
        await ask("Hello", [("Hello.", [])])
        say("tools \(stage.tools)")
        check(!stage.tools.contains("page") && !stage.tools.contains("point") && stage.tools.contains("new") == pad && stage.tools.contains("offer"), "wrong tools")
        say("the list: \(stage.around.suffix(900))")
        check(stage.around.contains("Today is 20") && stage.around.contains(", changed 20") && stage.around.contains(", a quick note"), "no dates in the list")
        let sheet4 = store.notebooks.first { $0.name == "Exercise sheet 4" }!.id, eigen = store.notebooks.first { $0.name == "Eigenvalues lecture" }!.id, linear = store.notebooks.first { $0.name == "Linear algebra" }!.id
        await ask("Put the eigenvalues lecture into Algebra", [("", [("arrange", ["changes": [["item": tag("Eigenvalues lecture"), "title": "Eigenvalues lecture", "folder": ["Algebra"]]]])]), ("Done, it is in Algebra now.", [])])
        check(store[eigen]?.folder == algebra.id, "it wasn't moved")
        check(talk.chat.deeds.count == 1, "\(talk.chat.deeds.count) deeds")
        shot()
        if let deed = talk.chat.deeds.first { talk.chat.takeBack(deed) }
        check(store[eigen]?.folder == nil, "it wasn't taken back")
        await ask("Where did I write about eigenvalues?", [("", [("offer", ["places": [["item": tag("Eigenvalues lecture"), "page": 2], ["item": tag("Linear algebra"), "page": 3]]])]), ("In two places: the lecture defines them, and your notes have an example.", [])])
        await wait(1.5)
        check(talk.chat.deeds.count == 2 && talk.chat.deeds.last?.goal == .notebook(linear, page: 2), "the places are wrong: \(talk.chat.deeds.map(\.text))")
        shot()
        if !pad {
        // Another theme from here, with the way back. What belongs to the iPad stays as it is.
        await ask("Make it mint, and get rid of the tabs", [("", [("customize", ["settings": ["theme": "mint", "tabs": false], "buttons": [["button": "ruler", "do": "put"]]])]), ("It is mint now. Tabs and the ruler are set up on your iPad.", [])])
        check(stage.tools.contains("customize") && ColorTheme.now == .mint && UserDefaults.standard.object(forKey: Tabs.key) == nil && UserDefaults.standard.object(forKey: TopBar.key) == nil, "it isn't mint, or more was changed: \(ColorTheme.now)")
        check(talk.chat.deeds.count == 1, "mint: \(talk.chat.deeds.map(\.text))")
        shot()
        if let deed = talk.chat.deeds.last { talk.chat.takeBack(deed) }
        check(ColorTheme.now == .classic, "mint isn't taken back: \(ColorTheme.now)")
        }
        sheet("with an own AI" + (dark ? ", dark" : ""))
        // Tidying up: the card goes, and what was done can still be taken back from the card.
        if pad {
            say("talk: \(wrong) things wrong")
            return
        }
        // A file goes into the folder on the screen.
        NotificationCenter.default.post(name: Notification.Name("go"), object: [Route.folder(term.id)])
        await wait(1.5)
        await ask("Write a list of formulas", in: term.id, [("", [("write", ["name": "Formulas", "text": "\\section*{Formulas}\n$a^2$"])]), ("Saved.", [])])
        check(store.documents(in: term.id).contains { $0.name.hasPrefix("Formulas") }, "the file isn't in the folder on the screen: \(store.documents.map { "\($0.name) \(String(describing: $0.folder))" })")
        // Put away while it works: said on the home screen, with the way back, and nothing opens by itself.
        stage.script = [("", [("arrange", ["changes": [["item": tag("Exercise sheet 4"), "title": "Exercise sheet 4", "folder": ["Algebra"]]]]), ("open", ["item": tag("Exercise sheet 4")])]), ("Moved.", [])]
        talk.show()
        talk.ask("Move the sheet", in: term.id, store, cloud, reading)
        talk.close()
        await wait(3.5)
        check(store[sheet4]?.folder == algebra.id, "not moved while the card was away")
        check(Home.shared.word?.undo != nil, "nothing was said on the home screen")
        check(Files.path == [.folder(term.id)], "it opened something though the card was away: \(Files.path)")
        check(talk.unread, "nothing says that the answer is there")
        // Opened.
        await ask("Open page 3 of linear algebra", [("", [("open", ["item": tag("Linear algebra"), "page": 3])]), ("Here it is.", [])])
        await wait(2.5)
        check(Files.path == [.folder(algebra.id), .notebook(linear)] && store[linear]?.open == 2, "it isn't open: \(Files.path), page \(store[linear]?.open ?? -1)")
        check(!talk.open, "the card is still there")
        say("talk: \(wrong) things wrong")
    }
}
