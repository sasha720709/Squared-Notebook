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
        for left in [Tabs.key, TopBar.key] { UserDefaults.standard.removeObject(forKey: left) }
        for old in store.notebooks { store.update(old.id) { $0.name = "Older" } }
        for old in store.folders { store.update(folder: old.id) { $0.name = "Older" } }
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
            talk.hold([])
            talk.voice.state = .listening
            talk.voice.levels = (0..<70).map { 0.12 + 0.75 * abs(sin(Double($0) * 0.55) * cos(Double($0) * 0.17)) }
        }
        await wait(2)
        shot()
        if CommandLine.arguments.contains("touch"), Talk.some {
            await touched(talk, host.view, store, shot)
            sheet("touched")
            say("talk: \(wrong) things wrong")
            return
        }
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
            for (words, yes) in [("Tidy up my files", true), ("Please organize all my notes by course.", true), ("Наведи порядок в файлах", true), ("סדר את הקבצים שלי", true), ("רוצה לסדר את המחברות", true), ("Räum meine Dateien auf", true), ("Range mes fichiers", true), ("رتّب ملفاتي", true), ("Ordena mis archivos", true), ("Riordina i miei file", true),
                                ("sorting algorithms", false), ("greedy algorithms", false), ("dynamic range notes", false), ("organic chemistry notes", false), ("порядок элементов группы", false), ("משוואות מסדר שני", false), ("notas del sistema operativo", false), ("the order of a group", false)] { check(Asked.tidying(words) == yes, "tidying: \(words)") }
            check(Asked.back("Undo that") && Asked.back("בטל") && Asked.back("Отмени") && !Asked.back("greedy") && !Asked.back("how do I undo a commit in git"), "undo is taken wrongly")
            Organizing.shared.start("Tidy up my files", store, reading)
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
            func pads(_ view: UIView) -> Int { ("\(type(of: view))" == "Pad" ? 1 : 0) + view.subviews.reduce(0) { $0 + pads($1) } }
            check(pads(host.view) == 0, "there is a round button without an AI")
            shot()
            func field() -> UITextField? { fields(host.view).compactMap { $0 as? UITextField }.first }
            func tap(_ at: CGPoint) async {
                await play([Glide(from: at, to: at, start: 0.05, long: 0.02, lift: 0)])
                await wait(0.8)
            }
            for (name, at) in [("first", CGPoint(x: pad ? 560 : 195, y: 560)), ("at the edge", CGPoint(x: size.width - 30, y: 560)), ("on a file", CGPoint(x: pad ? 430 : 90, y: 300)), ("beside the title", CGPoint(x: size.width - 60, y: 150))] {
                field()?.becomeFirstResponder()
                await wait(0.9)
                check(field()?.isFirstResponder == true, "\(name): it can't be typed in")
                if let one = field() { await tap(one.convert(CGPoint(x: 30, y: one.bounds.midY), to: nil)) }
                check(field()?.isFirstResponder == true, "\(name): a tap in the field takes the keyboard away")
                // A picture keeps the app busy for a moment; the same place is then tapped without one. Not on the bar for
                // scrolling: on a Mac it takes taps itself and scrolls the page.
                if name == "first" { shot(); await wait(0.6) }
                await tap(at)
                check(field()?.isFirstResponder != true, "\(name): the keyboard stays")
                if field()?.isFirstResponder == true, let window = host.view.window {
                    var one = Finger.under(at, window), chain = ""
                    while let view = one { chain += "\(type(of: view)) [\((view.gestureRecognizers ?? []).map { "\(type(of: $0)) \($0.isEnabled) \($0.state.rawValue)" }.joined(separator: ", "))] < "; one = view.superview }
                    say("under it: \(chain)")
                }
            }
            field()?.becomeFirstResponder()
            await wait(0.9)
            field()?.insertText("eigen")
            await wait(1.5)
            shot()
            await tap(CGPoint(x: size.width - 30, y: 640))
            check(field()?.isFirstResponder != true && field()?.text == "eigen", "with results: the keyboard stays, or the word is gone: \(field()?.text ?? "nothing")")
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
        var wishes: [String] = []
        func ask(_ words: String, in folder: UUID? = nil, _ script: [(String, [(String, [String: Any])])]) async {
            stage.script = script
            talk.show()
            talk.ask(words, in: folder, store, cloud, reading, tidy: { talk.close(); wishes.append($0) })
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
        await ask("Put the eigenvalues lecture into Algebra", [("", [("arrange", ["changes": [["item": tag("Eigenvalues lecture"), "title": "Eigenvalues lecture", "folder": ["Algebra"]]]])]), ("", [])])
        check(store[eigen]?.folder == algebra.id, "it wasn't moved")
        check(talk.chat.deeds.count == 1, "\(talk.chat.deeds.count) deeds")
        shot()
        if let deed = talk.chat.deeds.first { talk.chat.takeBack(deed) }
        check(store[eigen]?.folder == nil, "it wasn't taken back")
        await ask("What is an eigenvalue?", [("I look first.", [("find", ["words": "eigenvalues"])]), ("An eigenvalue says by how much $A$ stretches its eigenvector: $Av = \\lambda v$.", [("offer", ["places": [["item": tag("Eigenvalues lecture"), "page": 2], ["item": tag("Linear algebra"), "page": 3]]])]), ("", [])])
        check(talk.chat.turns.last?.answer.hasPrefix("An eigenvalue") == true && talk.chat.turns.last?.answer.hasSuffix("$.") == true, "the answer is wrong: \(talk.chat.turns.last?.answer ?? "")")
        await wait(1.5)
        check(talk.chat.deeds.count == 2 && talk.chat.deeds.last?.goal == .notebook(linear, page: 2), "the places are wrong: \(talk.chat.deeds.map(\.text))")
        shot()
        // Several at once: what each is called and where it is.
        let optics = store.notebooks.first { $0.name == "Optics" }!.id
        await ask("Name the sheet and put the optics into Algebra", [("I'll do that.", [("arrange", ["changes": [["item": tag("Exercise sheet 4"), "title": "Exercise sheet 4", "name": "Eigenvalues, exercises"], ["item": tag("Optics"), "title": "Optics", "folder": ["Algebra"]]]])]), ("", [])])
        check(talk.chat.turns.last?.answer == "" && talk.chat.deeds.last?.more == ["“Exercise sheet 4” → “Eigenvalues, exercises”", "“Optics” → Algebra"], "it doesn't say what it did: \(talk.chat.deeds.last?.more ?? []), \(talk.chat.turns.last?.answer ?? "")")
        shot()
        if let deed = talk.chat.deeds.last { talk.chat.takeBack(deed) }
        check(store[optics]?.folder == term.id && store[sheet4]?.name == "Exercise sheet 4", "several aren't taken back")
        // Everything: that goes on in the bar.
        await ask("Tidy up my files, by course", [("", [("tidy", ["wish": "by course"])]), ("Not asked for.", [])])
        check(wishes == ["by course"] && stage.script.count == 1 && !talk.open && !talk.unread && !talk.out, "it isn't tidied up: \(wishes), \(stage.script.count), \(talk.open), \(talk.unread), \(talk.out)")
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
        stage.script = [("", [("arrange", ["changes": [["item": tag("Exercise sheet 4"), "title": "Exercise sheet 4", "folder": ["Algebra"]]]]), ("open", ["item": tag("Exercise sheet 4")])]), ("Not asked for.", [])]
        talk.show()
        talk.ask("Move the sheet", in: term.id, store, cloud, reading)
        talk.close()
        await wait(3.5)
        check(store[sheet4]?.folder == algebra.id, "not moved while the card was away")
        check(Home.shared.word?.undo != nil, "nothing was said on the home screen")
        check(Files.path == [.folder(term.id)], "it opened something though the card was away: \(Files.path)")
        check(!talk.unread && stage.script.count == 1, "it was asked for more, though it is there: \(stage.script.count)")
        stage.script = [("Seven.", [])]
        talk.show()
        talk.ask("How many are there?", in: term.id, store, cloud, reading)
        talk.close()
        await wait(1.5)
        check(talk.unread, "nothing says that the answer is there")
        // What was done takes many lines: the button keeps above all of them.
        Home.shared.say(plain: "Organized: 4 changes", more: (1...4).map { "“Exercise sheet \($0)” → “Eigenvalues and diagonalization, exercises \($0)”, Linear algebra" }, undo: {})
        await wait(1)
        shot()
        func pads(_ view: UIView) -> [UIView] { ("\(type(of: view))" == "Pad" ? [view] : []) + view.subviews.flatMap(pads) }
        let low = pads(host.view).map { $0.convert($0.bounds, to: host.view).maxY }.max() ?? 0, free = size.height - host.view.safeAreaInsets.bottom - 20 - Home.shared.tall
        say("the bar is \(Home.shared.tall) high, the button ends at \(low) and has room until \(free)")
        check(Home.shared.tall > 90 && low > 0 && low <= free, "the button lies over what was done: it ends at \(low), the bar begins at \(free)")
        Home.shared.word = nil
        // Opened.
        await ask("Open page 3 of linear algebra", [("Let me look.", [("find", ["words": "algebra"])]), ("Here it is:", [("open", ["item": tag("Linear algebra"), "page": 3])]), ("Not asked for.", [])])
        check(talk.chat.turns.last?.answer == "" && stage.script.count == 1, "it talks instead of going there: \(talk.chat.turns.last?.answer ?? "")")
        await wait(1.5)
        check(Files.path == [.folder(algebra.id), .notebook(linear)] && store[linear]?.open == 2, "it isn't open: \(Files.path), page \(store[linear]?.open ?? -1)")
        check(!talk.open, "the card is still there")
        say("talk: \(wrong) things wrong")
    }
}

extension Try {
    /// A real touch on the button: short, long, slid away, taken away, and while the app is busy.
    func touched(_ talk: Talk, _ all: UIView, _ store: Store, _ shot: @escaping () -> Void) async {
        func writing(_ view: UIView) -> Bool { view is UITextView && view.isFirstResponder || view.subviews.contains(where: writing) }
        func pads(_ view: UIView) -> [UIView] { ("\(type(of: view))" == "Pad" ? [view] : []) + view.subviews.flatMap(pads) }
        let own = (all.window?.gestureRecognizers ?? []).filter { "\(type(of: $0))" == "Press" }
        check(!own.isEmpty, "the button has no gesture")
        let ear = Ear(), some = Talk.some
        // A swipe that lies around everything, as the one back does: a finger on the button doesn't begin it.
        let around = Around(), pan = UIPanGestureRecognizer(target: around, action: #selector(Around.seen))
        all.addGestureRecognizer(pan)
        defer { all.removeGestureRecognizer(pan) }
        if let pad = pads(all).last {
            // It would, if the button didn't keep its touch.
            own.forEach { $0.isEnabled = false }
            let at = pad.convert(CGPoint(x: pad.bounds.midX, y: pad.bounds.midY), to: nil)
            await play([Glide(from: at, to: CGPoint(x: at.x - 120, y: at.y - 20))], ear)
            check(around.began == 1, "the swipe around everything doesn't work here, so it can't be tried")
            own.forEach { $0.isEnabled = true }
            around.began = 0
            await wait(0.5)
        }
        func go(_ name: String, long: Double, by: CGSize = .zero, cancelled: Bool = false, busy: Double = 0, half: (() -> Void)? = nil) async {
            guard let pad = pads(all).last else { return check(false, "\(name): no button to touch") }
            let at = pad.convert(CGPoint(x: pad.bounds.midX, y: pad.bounds.midY), to: nil)
            ear.told = []
            ear.listen(to: all.window ?? all)
            var done = false
            await play([Glide(from: at, to: CGPoint(x: at.x + by.width, y: at.y + by.height), start: long * 0.7, long: long * 0.3, lift: 0, cancelled: cancelled)], ear) { now in
                if busy > 0, now < 0.03 { Thread.sleep(forTimeInterval: busy) }
                if !done, now > long * 0.65 { done = true; half?() }
            }
            await wait(0.15)
            say("\(name): open \(talk.open), held \(talk.held), voice \(talk.voice.state), asked \(talk.chat.turns.map(\.text)), at \(at)")
            if name == "a tap" || name == "held 1" || name == "slid away" { for line in ear.told { say("    " + line) } }
        }
        func away() async {
            talk.close()
            talk.chat.stop()
            await wait(0.8)
        }
        for (name, long, busy) in [("a tap", 0.08, 0.0), ("a very quick tap", 0.015, 0), ("a tap while the app is busy", 0.08, 0.25), ("a slow tap", 0.22, 0), ("a tap again", 0.08, 0)] {
            await go(name, long: long, busy: busy)
            if some { check(talk.open && !talk.held && talk.voice.state == .off, "\(name) doesn't open the card") } else { check(!talk.open, "\(name) opens a card without an AI") }
            if some, name == "a tap" { await wait(0.6); check(writing(all), "a tap brings no keyboard") }
            if name == "a tap" { await wait(1); shot() }
            await away()
            if !some { all.endEditing(true); NotificationCenter.default.post(name: Notification.Name("go"), object: [Route]()); await wait(0.5) }
        }
        guard Talk.able else { return }
        for round in 1...3 {
            let before = talk.chat.turns.count
            await go("held \(round)", long: 1.3) {
                check(talk.open && talk.held && talk.voice.state == .listening, "held \(round): it doesn't listen")
                if round == 1 { shot() }
            }
            check(!talk.held && talk.open && talk.voice.state == .off, "held \(round): it isn't over")
            check(talk.chat.turns.count == before + 1 && talk.chat.turns.last?.text == "Where is Optics?", "held \(round): nothing was asked")
            for _ in 0..<60 where talk.chat.busy { await wait(0.1) }
            if round == 1 { await wait(0.8); shot() }
            await away()
        }
        let before = talk.chat.turns.count
        await go("slid away", long: 1.3, by: CGSize(width: -60, height: -160))
        check(!talk.open && !talk.held && talk.voice.state == .off && talk.chat.turns.count == before, "slid away: it isn't called off")
        check(around.began == 0, "slid away: a swipe around it began too")
        await away()
        await go("a little to the side", long: 1.3, by: CGSize(width: -30, height: -30))
        check(talk.chat.turns.count == before + 1, "a little to the side: nothing was asked")
        check(around.began == 0, "a little to the side: a swipe around it began too")
        for _ in 0..<60 where talk.chat.busy { await wait(0.1) }
        await away()
        await go("taken away by the system", long: 1.3, cancelled: true)
        check(talk.open && !talk.held && talk.voice.state == .listening && talk.chat.turns.count == before + 1, "taken away: it doesn't go on listening")
        shot()
        await away()
        await go("a tap at the end", long: 0.08)
        check(talk.open && !talk.held, "a tap at the end doesn't open the card")
    }
}

private final class Around: NSObject {
    var began = 0
    @objc func seen(_ pan: UIPanGestureRecognizer) { if pan.state == .began { began += 1 } }
}
