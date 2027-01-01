import PDFKit
import SwiftUI
import UIKit

/// A made-up AI: the check says what it answers, and sees what it was told.
@MainActor final class Stage {
    static var now: Stage?
    /// What is selected on the home screen from the start.
    static var chosen: Set<Item>?
    /// One after the other: what it says, and the tools that it calls. Typing is answered apart.
    var script: [(String, [(String, [String: Any])])] = []
    var typed = "\\section*{Waves}\nSome text with $x^2$ and more of it."
    var slow = 0.1
    var heard: [[[String: Any]]] = []
    var tools: [String] = []
    /// What went along with the last question.
    var around = ""
    /// What it answers where it has no tools.
    var plain = "-"
    var typings = 0
    var plains = 0
    var sheets = 0
    private var count = 0

    func play(_ system: [[String: Any]], _ messages: [[String: Any]], _ tools: [[String: Any]], _ piece: (String) async -> Void) async throws -> AI.Reply {
        if system.compactMap({ $0["text"] as? String }).joined().contains("You type a student's pages in LaTeX") {
            typings += 1
            try await Task.sleep(for: .seconds(slow))
            await piece(typed)
            return AI.Reply(parts: [["type": "text", "text": typed]])
        }
        // Other jobs of the AI, such as reading a page that was closed, get nothing of what was written for the question.
        if let said = Saves.answer(system) {
            try await Task.sleep(for: .seconds(0.3))
            await piece(said)
            return AI.Reply(parts: [["type": "text", "text": said]])
        }
        guard !tools.isEmpty else {
            plains += 1
            await piece(plain)
            return AI.Reply(parts: [["type": "text", "text": plain]])
        }
        heard.append(messages)
        around = system.compactMap { $0["text"] as? String }.last ?? ""
        self.tools = tools.compactMap { $0["name"] as? String }
        guard !script.isEmpty else {
            await piece("Nothing left to say.")
            return AI.Reply(parts: [["type": "text", "text": "Nothing left to say."]])
        }
        let (text, calls) = script.removeFirst()
        var reply = AI.Reply()
        if !text.isEmpty {
            await piece(text)
            reply.parts.append(["type": "text", "text": text])
        }
        for (name, input) in calls {
            count += 1
            reply.parts.append(["type": "tool_use", "id": "t\(count)", "name": name, "input": input])
            reply.calls.append((id: "t\(count)", name: name, input: input))
        }
        return reply
    }
}

extension Try {
    /// What the AI in a notebook does with files, and sharing from the home screen. No AI is asked: a made-up one calls the tools.
    func deeds() async {
        Key.allow(.claude, true)
        for key in ["welcomed"] { UserDefaults.standard.set(true, forKey: key) }
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), stage = Stage()
        Stage.now = stage
        high = true
        func put(_ all: some View, _ size: CGSize, _ language: String = "en", dark: Bool = false) -> UIViewController {
            let right = ["he", "ar"].contains(language)
            let host = UIHostingController(rootView: AnyView(all.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Talk())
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
        func shot(_ host: UIViewController, _ part: CGRect? = nil) -> UIImage {
            let format = UIGraphicsImageRendererFormat(), part = part ?? host.view.bounds
            format.scale = 1
            return UIGraphicsImageRenderer(size: part.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds.offsetBy(dx: -part.minX, dy: -part.minY), afterScreenUpdates: false) }
        }
        /// Several pictures below each other.
        func column(_ name: String, _ some: [UIImage]) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let wide = some.map(\.size.width).max() ?? 1, tall = some.reduce(0) { $0 + $1.size.height + 6 }
            shots.append((name, UIGraphicsImageRenderer(size: CGSize(width: wide, height: tall), format: format).image { _ in
                var y = 0.0
                for one in some { one.draw(at: CGPoint(x: 0, y: y)); y += one.size.height + 6 }
            }))
        }

        // What an earlier check left.
        for folder in store.folders(in: nil) { store.delete(.folder(folder.id)) }
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        for one in store.documents { store.delete(.document(one.id)) }
        // Algorithms with Graphs in it, and Optics.
        let algorithms = store.addFolder("Algorithms", in: nil), graphs = store.addFolder("Graphs", in: algorithms.id), optics = store.addFolder("Optics", in: nil)
        func book(_ name: String, _ folder: UUID?, _ count: Int = 3) -> UUID {
            let one = make(count, down: true)
            store.update(one) { ($0.name, $0.folder) = (name, folder) }
            store.touch(one)
            return one
        }
        let other = book("Lecture 6", graphs.id), light = book("Light", optics.id), long = book("Long", nil, 18), lecture = book("Lecture 5", graphs.id)
        let board = store.add("Board", in: graphs.id, board: true).id
        /// One change, as a model writes it.
        func change(_ item: String, _ title: String, name: String? = nil, folder: [String]? = nil, pin: Bool? = nil) -> [String: Any] {
            var all: [String: Any] = ["item": item, "title": title]
            if let name { all["name"] = name }
            if let folder { all["folder"] = folder }
            if let pin { all["pin"] = pin }
            return all
        }

        // The bar for several, in the widths of iPhones and an iPad.
        Stage.chosen = [.notebook(long), .folder(optics.id)]
        for (width, languages) in [(320.0, ["en", "de", "ru"]), (375, ["en", "de", "ru", "fr", "it", "es", "he", "ar"]), (393, ["de", "ru", "fr"]), (820, ["en", "de", "ru", "he"])] {
            var some: [UIImage] = []
            for language in languages {
                let host = put(NavigationStack { FolderView(id: nil, path: .constant([])) }, CGSize(width: width, height: 560), language)
                await wait(0.7)
                some.append(shot(host, CGRect(x: 0, y: 470, width: width, height: 90)))
                away(host)
            }
            column("the bar for several, \(Int(width)) wide: \(languages.joined(separator: ", "))", some)
        }
        Stage.chosen = nil

        // What can be asked right away.
        let sizes = Phone.here ? [CGSize(width: 393, height: 760), CGSize(width: 320, height: 568)] : [CGSize(width: 1180, height: 820), CGSize(width: 420, height: 800)]
        for size in sizes {
            let host = put(NavigationStack { NotebookView(id: lecture, path: .constant([.notebook(lecture)])).id(lecture) }, size, size.width == 320 ? "de" : "en")
            await wait(1)
            Desk.opened.last?.togglePanel()
            await wait(2.5)
            shots.append(("not asked yet, \(Int(size.width)) wide", shot(host)))
            away(host)
            await wait(0.5)
        }
        // An answer that types up a notebook, with the notebook on the screen.
        for (index, size) in sizes.enumerated() {
            let chat = Chat()
            chat.open(lecture)
            stage.slow = 7
            stage.script = [("", [("transcribe", ["item": "this", "name": "Lecture 5, typed \(index)", "remarks": "Leave out the last line."]), ("arrange", ["changes": [change("this", "Lecture 5", folder: ["Optics"])]])]),
                            ("The notebook is typed up and lies in “Optics” now.", [])]
            let shelf = Shelf(store: store, cloud: cloud, reading: reading, id: lecture)
            chat.ask(Turn(text: "Type up this whole notebook and move it to Optics"), page: Task { Data() }, along: shelf.along(at: 0, for: "").texts, shelf: shelf)
            let host = put(NavigationStack { NotebookView(id: lecture, path: .constant([.notebook(lecture)])).id(lecture) }, size, dark: index == 1)
            await wait(1)
            if Desk.opened.last?.panel == false { Desk.opened.last?.togglePanel() }
            await wait(3)
            var some = [shot(host)]
            say("on the way: \(chat.doing ?? "nothing")")
            check(chat.doing != nil, "it doesn't say what it is doing")
            for _ in 0..<60 where chat.busy { await wait(0.5) }
            await wait(1)
            some.append(shot(host))
            say("answer: \(chat.turns.last?.answer ?? "none"), trouble \(chat.turns.last?.trouble ?? "none"), done \(chat.deeds.map(\.text))")
            check(!chat.busy && chat.deeds.count == 2, "\(chat.deeds.count) things were done and not 2")
            check(store.parent(.notebook(lecture)) == optics.id, "the notebook wasn't moved")
            for deed in chat.deeds.reversed() { chat.takeBack(deed) }
            await wait(0.5)
            some.append(shot(host))
            check(chat.deeds.isEmpty && store.parent(.notebook(lecture)) == graphs.id && store.documents(in: graphs.id).isEmpty, "it wasn't all taken back: \(store.documents(in: graphs.id).map(\.name))")
            chat.clear()
            away(host)
            await wait(0.5)
            column("asked for it, \(Int(size.width)) wide: on the way, done, taken back", some)
        }
        stage.slow = 0.1
        guard !Phone.here else { return say("deeds: \(wrong) things wrong") }

        // The tools one by one, as a model calls them.
        open(lecture)
        await wait(0.8)
        var done: [Deed] = [], goals: [Goal] = []
        func shelf() -> Shelf {
            var one = Shelf(store: store, cloud: cloud, reading: reading, id: lecture)
            one.did = { done.append($0) }
            one.goes = { goals.append($0) }
            return one
        }
        let one = shelf()
        func tag(_ item: Item) -> String { one.tags.all.first { $0.item == item }?.tag ?? "?" }
        @discardableResult func act(_ tool: String, _ input: [String: Any]) async -> String {
            let said = await one.act(tool, input) { _ in }
            say("\(tool): \(said.replacingOccurrences(of: "\n", with: " / ").prefix(240))")
            return said
        }
        func place(_ item: Item) -> String { store.parent(item).map { store.path($0).map(\.name).joined(separator: "/") } ?? "main" }
        let list = one.list ?? ""
        say("list: " + list.replacingOccurrences(of: "\n", with: " / "))
        for item in [Item.folder(graphs.id), .folder(optics.id), .notebook(other), .notebook(light), .notebook(board)] { check(list.contains("[\(tag(item))]"), "\(store.name(item)) isn't in the list") }

        await act("arrange", ["changes": [change(tag(.notebook(other)), "Lecture 6", folder: ["Optics"])]])
        check(place(.notebook(other)) == "Optics" && done.count == 1 && done.last?.goal == .folder(optics.id), "moving: in \(place(.notebook(other))), \(done.count) done")
        say("said: \(done.last?.text ?? "")")
        done.last?.back?()
        check(place(.notebook(other)) == "Algorithms/Graphs", "taken back into \(place(.notebook(other)))")

        var before = done.count
        await act("arrange", ["changes": [change(tag(.notebook(other)), "Light", folder: ["Optics"]), change("n99", "Light", folder: [])]])
        check(place(.notebook(other)) == "Algorithms/Graphs" && done.count == before, "something with a wrong name was moved")

        await act("arrange", ["changes": [change("this", "Lecture 5", name: "Lecture 5: Trees", folder: ["Physics", "Waves"]), change(tag(.notebook(light)), "Light ", folder: ["Physics", "Waves"], pin: true)], "folders": [["Physics", "Sheets"], ["Optics"]]])
        check(place(.notebook(lecture)) == "Physics/Waves" && store.name(.notebook(lecture)) == "Lecture 5: Trees" && place(.notebook(light)) == "Physics/Waves" && store.pinned(.notebook(light)), "several at once went wrong")
        say("said: \(done.last?.text ?? ""), folders \(store.foldersTopDown.map(\.name))")
        done.last?.back?()
        check(place(.notebook(lecture)) == "Algorithms/Graphs" && store.name(.notebook(lecture)) == "Lecture 5" && place(.notebook(light)) == "Optics" && !store.pinned(.notebook(light)) && !store.foldersTopDown.contains { ["Physics", "Waves", "Sheets"].contains($0.name) }, "several at once came back wrong: \(store.foldersTopDown.map(\.name))")

        before = done.count
        await act("arrange", ["changes": [change(tag(.folder(algorithms.id)), "Algorithms", folder: ["Algorithms", "Graphs"])]])
        say("a folder into itself: \(store.path(graphs.id).map(\.name)), done \(done.count - before) \(done.count > before ? done.last!.text : "")")
        check(store.path(graphs.id).map(\.name) == ["Algorithms", "Graphs"], "a folder went into itself")
        check(done.count == before, "it says that a folder was moved into itself")

        for kind in ["notebook", "whiteboard", "canvas"] {
            await act("new", ["name": "New \(kind)", "kind": kind, "folder": ["Optics", "New"]])
            let new = store.notebooks.first { $0.name == "New \(kind)" }
            check(new.map { place(.notebook($0.id)) == "Optics/New" && $0.isBoard == (kind == "whiteboard") && $0.isCanvas == (kind == "canvas") } == true, "a new \(kind) is wrong")
            done.last?.back?()
            check(!store.notebooks.contains { $0.name == "New \(kind)" } && !store.foldersTopDown.contains { $0.name == "New" }, "a new \(kind) wasn't taken back")
        }

        // Covers: the one that most wear, one that was asked for, and another one later.
        let bare = store.notebooks.map { ($0.id, $0.cover) }
        for (id, _) in bare { store.update(id, quietly: true) { $0.cover = nil } }
        func made(_ more: [String: Any]) async -> Notebook? {
            await act("new", more.merging(["name": "Covered", "folder": ["Optics"]]) { $1 })
            let new = store.notebooks.first { $0.name == "Covered" }
            if let new { store.rename(.notebook(new.id), to: "Covered before") }
            return new
        }
        var fresh = await made([:])
        check(fresh != nil && fresh?.cover == nil, "nobody has a cover, and the new one has \(fresh?.cover ?? "nothing")")
        store.update(lecture, quietly: true) { $0.cover = "dots.rose" }
        store.update(light, quietly: true) { $0.cover = "dots.rose" }
        store.update(other, quietly: true) { $0.cover = "waves.navy" }
        fresh = await made([:])
        check(fresh?.cover == "dots.rose", "the usual cover: \(fresh?.cover ?? "none")")
        fresh = await made(["colour": "sage", "shape": "landscape", "scroll": "downwards", "sheet": "music", "tint": "gray"])
        check(fresh?.cover == "dots.sage" && fresh.map { $0.wide($0.pages[0]) && $0.down == true && $0.sheet($0.pages[0]) == .music && $0.grays?.count == 1 } == true, "asked for: \(fresh?.cover ?? "none"), \(String(describing: fresh))")
        fresh = await made(["cover": "none", "shape": "portrait", "scroll": "sideways", "sheet": "squares"])
        check(fresh != nil && fresh?.cover == nil && fresh.map { !$0.wide($0.pages[0]) && $0.down != true && $0.sheet($0.pages[0]) == .squares } == true, "asked for none: \(fresh?.cover ?? "none")")
        fresh = await made(["kind": "canvas", "cover": "waves", "shape": "portrait"])
        check(fresh?.isCanvas == true && fresh?.cover == nil && fresh.map { !$0.wide($0.pages[0]) } == true, "a canvas has \(fresh?.cover ?? "no cover")")
        let worn = one.list ?? ""
        check(worn.contains("cover waves navy"), "the list doesn't say the covers")
        await act("arrange", ["changes": [change(tag(.notebook(other)), store.name(.notebook(other))).merging(["colour": "plum"]) { $1 }]])
        check(store[other]?.cover == "waves.plum" && done.last?.goal == .folder(graphs.id), "another colour: \(store[other]?.cover ?? "none")")
        say("said: \(done.last?.text ?? "")")
        done.last?.back?()
        check(store[other]?.cover == "waves.navy", "taken back: \(store[other]?.cover ?? "none")")
        await act("arrange", ["changes": [change("this", store.name(.notebook(lecture))).merging(["cover": "none"]) { $1 }, change(tag(.notebook(light)), store.name(.notebook(light))).merging(["cover": "arches", "colour": "sky"]) { $1 }, change(tag(.notebook(board)), store.name(.notebook(board))).merging(["cover": "arches"]) { $1 }]])
        check(store[lecture]?.cover == nil && store[light]?.cover == "arches.sky" && store[board]?.cover == nil, "several covers: \(store[lecture]?.cover ?? "none"), \(store[light]?.cover ?? "none")")
        say("said: \(done.last?.text ?? ""), \(done.last?.more ?? [])")
        for gone in store.notebooks where gone.name == "Covered before" || gone.name == "Covered" { store.delete(.notebook(gone.id)) }
        for (id, cover) in bare { store.update(id, quietly: true) { $0.cover = cover } }

        let text = "\\section*{Wellen}\nEine Welle mit $\\lambda = \\frac{v}{f}$ hat ein Ende.\n\\[ \\int_0^1 x^2\\,dx = \\frac13 \\]\n\\section*{גלים}\nאור הוא גל.\n\\begin{itemize}\n\\item eins\n\\item zwei\n\\end{itemize}"
        await act("write", ["name": "Zusammenfassung", "text": text, "title": "Optik", "lines": "Vorlesung 5\nSommer"])
        func pdf(_ document: Document?) -> PDFDocument? { document.flatMap { try? cloud.file($0) }.flatMap { PDFDocument(url: $0) } }
        let sheet = store.documents(in: graphs.id).first
        check(sheet?.name == "Zusammenfassung.pdf", "it is called \(sheet?.name ?? "nothing")")
        if let made = pdf(sheet) {
            say("a PDF of \(made.pageCount) pages: \((made.string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(200))")
            check(made.pageCount == 2 && made.string?.contains("eins") == true, "the PDF isn't right")
            shots.append(("what was written", {
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                return UIGraphicsImageRenderer(size: CGSize(width: 820, height: 580), format: format).image { _ in
                    for index in 0..<made.pageCount { made.page(at: index)?.thumbnail(of: CGSize(width: 400, height: 570), for: .mediaBox).draw(at: CGPoint(x: Double(index) * 410, y: 0)) }
                }
            }()))
        } else { check(false, "there is no PDF") }
        await act("write", ["name": "Zusammenfassung", "text": text])
        check(store.documents(in: graphs.id).map(\.name) == ["Zusammenfassung 2.pdf", "Zusammenfassung.pdf"].sorted { $0.localizedStandardCompare($1) == .orderedAscending }, "twice the same name: \(store.documents(in: graphs.id).map(\.name))")
        done.last?.back?()
        check(store.documents(in: graphs.id).count == 1, "the second one wasn't taken back")
        await act("write", ["name": "Formeln", "text": text, "format": "tex", "folder": [String]()])
        if let tex = store.documents(in: nil).first(where: { $0.name == "Formeln.tex" }), let file = try? cloud.file(tex), let words = try? String(contentsOf: file, encoding: .utf8) {
            check(words.contains("\\begin{document}") && words.contains("גלים"), "the LaTeX file isn't whole")
            say("LaTeX of \(words.count) letters")
        } else { check(false, "there is no LaTeX file: \(store.documents(in: nil).map(\.name))") }

        // Reading, changing and typing.
        guard let sheet else { return say("deeds: \(wrong) things wrong") }
        await act("find", ["words": "Zusammenfassung"])
        let its = one.tags.all.first { $0.item == .document(sheet.id) }?.tag ?? "?"
        let read = await one.look("read", ["item": its]).compactMap { $0["text"] as? String }.joined()
        check(read.contains("\\lambda"), "it reads its own file as \(read.prefix(80))")
        stage.typed = "\\section*{Wellen}\nKurz."
        await act("change", ["item": its, "remarks": "Kürzer"])
        let new = store.documents(in: graphs.id)
        check(new.count == 1 && new[0].name == "Zusammenfassung.pdf" && new[0].id != sheet.id && Typed.of(new[0].id)?.body.contains("Kurz") == true && Typed.of(new[0].id)?.title == "Optik", "changing: \(new.map(\.name))")
        done.last?.back?()
        let back = store.documents(in: graphs.id)
        check(back.count == 1 && back[0].name == "Zusammenfassung.pdf" && Typed.of(back[0].id)?.body == text && pdf(back[0])?.string?.contains("eins") == true, "changing wasn't taken back: \(back.map(\.name))")

        stage.typed = "\\section*{גלים}\nאור הוא גל."
        stage.typings = 0
        await act("transcribe", ["item": tag(.notebook(other)), "name": "Lecture 6/typed", "remarks": "בלי ציורים", "handwriting": true, "folder": ["Optics", "Typed"]])
        let typed = store.documents.first { $0.name.hasPrefix("Lecture 6") }
        say("typed: \(typed?.name ?? "nothing") in \(typed.map { place(.document($0.id)) } ?? "-"), \(pdf(typed)?.pageCount ?? 0) pages, asked \(stage.typings) times")
        check(typed.map { place(.document($0.id)) } == "Optics/Typed" && pdf(typed)?.pageCount == 4 && stage.typings == 4, "typing up went wrong")
        await act("transcribe", ["item": tag(.notebook(other)), "name": "x", "from": 2, "to": 9])
        await act("transcribe", ["item": tag(.notebook(board)), "name": "x"])
        stage.typed = "%"
        await act("transcribe", ["item": "this", "name": "Empty"])
        check(!store.documents.contains { $0.name.hasPrefix("Empty") || $0.name.hasPrefix("x") }, "a file was made of nothing")

        // Deleting: into the trash, and back.
        let paper = back[0], itsTag = one.tags.tag(.document(paper.id)), typedOne = typed!
        before = done.count
        await act("trash", ["items": [change(tag(.notebook(light)), "Lecture 6"), change("n99", "Light")]])
        await act("trash", [:])
        check(store[light] != nil && done.count == before, "something with a wrong name was deleted")
        await act("trash", ["items": [change(itsTag, paper.name), change(itsTag, paper.name)]])
        check(store.document(paper.id) == nil && store.thrownFiles.first?.id == paper.id && done.count == before + 1 && done.last?.more.isEmpty == true, "the document isn't in the trash")
        say("said: \(done.last?.text ?? "")")
        done.last?.back?()
        check(store.document(paper.id) == paper && !store.thrownFiles.contains { $0.id == paper.id } && pdf(paper)?.string?.contains("eins") == true && Typed.of(paper.id)?.body == text, "the document came back wrong")
        await act("trash", ["items": [change(tag(.folder(optics.id)), "Optics"), change(tag(.notebook(other)), "Lecture 6")]])
        check(store.folder(optics.id) == nil && store[light] == nil && store[other] == nil && store.document(typedOne.id) == nil && done.last?.more == ["Optics", "Lecture 6"], "a folder and a notebook: \(done.last?.more ?? [])")
        say("said: \(done.last?.text ?? "")")
        done.last?.back?()
        check(place(.notebook(light)) == "Optics" && place(.notebook(other)) == "Algorithms/Graphs" && place(.document(typedOne.id)) == "Optics/Typed" && pdf(typedOne)?.pageCount == 4, "a folder came back wrong: \(place(.notebook(light))), \(place(.document(typedOne.id)))")
        // By hand, looked at in the trash, and put back from there after the app was opened again.
        store.delete(.document(paper.id))
        store.delete(.notebook(light))
        let bin = put(TrashView(), CGSize(width: 820, height: 560))
        await wait(1)
        shots.append(("the trash with a notebook and a file", shot(bin)))
        away(bin)
        Disk.queue.sync {}
        let again = Store()
        check(again.thrownFiles.map(\.id) == store.thrownFiles.map(\.id) && again.thrownFiles.contains { $0.id == paper.id }, "the trash isn't kept")
        let list2 = try! Data(contentsOf: Disk.library)
        var older = try! JSONSerialization.jsonObject(with: list2) as! [String: Any]
        older["thrownFiles"] = nil
        try! JSONSerialization.data(withJSONObject: older).write(to: Disk.library)
        let earlier = Store()
        check(earlier.documents.map(\.id) == store.documents.map(\.id) && !earlier.folders.isEmpty && earlier.thrownFiles.isEmpty, "a list of an older build isn't read")
        // What has been there for more than 30 days goes.
        var old = try! JSONSerialization.jsonObject(with: list2) as! [String: Any]
        old["thrownFiles"] = (old["thrownFiles"] as! [[String: Any]]).map { $0["id"] == nil && ($0["document"] as? [String: Any])?["id"] as? String != paper.id ? $0.merging(["date": 0]) { $1 } : $0 }
        try! JSONSerialization.data(withJSONObject: old).write(to: Disk.library)
        let later = Store()
        Disk.queue.sync {}
        check(later.thrownFiles.map(\.id) == [paper.id], "\(later.thrownFiles.count) files are left in the trash after 30 days")
        try! list2.write(to: Disk.library)
        store.putBack(document: paper.id)
        store.putBack(light)
        check(pdf(paper)?.string?.contains("eins") == true && store[light] != nil, "it isn't put back")

        // Opening, finding, pages.
        await act("open", ["item": tag(.notebook(other)), "page": 2])
        check(goals.last == .notebook(other, page: 1), "it opens \(String(describing: goals.last))")
        let opened = goals.count
        await act("open", ["item": tag(.notebook(other)), "page": 9])
        await act("open", ["item": "this"])
        await act("open", ["item": "n99"])
        check(goals.count == opened, "it opens what isn't there")
        await act("open", ["item": "[\(tag(.folder(optics.id)))]"])
        check(goals.last == .folder(optics.id), "it opens \(String(describing: goals.last))")
        let found = await act("find", ["words": "Light"])
        check(found.contains("[\(tag(.notebook(light)))]"), "it doesn't find Light")
        await act("find", ["words": "qqqqqq"])
        await act("page", ["do": "add_after"])
        await wait(1)
        check(store[lecture]?.pages.count == 4, "\(store[lecture]?.pages.count ?? 0) pages and not 4")
        await act("page", ["do": "bookmark", "page": 2])
        check(store[lecture].map { $0.marks == [$0.pages[1]] } == true, "the bookmark is wrong")
        await act("page", ["do": "bookmark", "page": 2])
        check(store[lecture]?.marks?.count == 1, "bookmarking twice took it away")
        await act("page", ["do": "paper", "sheet": "lines", "tint": "dark", "everywhere": true])
        await wait(0.5)
        check(store[lecture].map { book in book.pages.allSatisfy { book.sheet($0) == .lines && book.tint($0) == .dark } } == true, "the paper is wrong")
        let upright = desk.wide
        await act("page", ["do": "landscape"])
        check(desk.wide && !upright, "the page doesn't lie")
        await act("page", ["do": "portrait"])
        await act("page", ["do": "downwards"])
        check(!desk.wide && desk.down && store[lecture]?.down == true, "the page isn't upright, or its pages don't go down")
        await act("page", ["do": "sideways"])
        check(!desk.down && store[lecture]?.down == nil, "its pages don't go sideways")
        await act("page", ["do": "burn"])
        await act("nonsense", [:])

        // The way of a question: tools in turn, saying nothing at the end, tools without an end, and stopping.
        func ask(_ words: String, _ seconds: Int = 20) async -> Chat {
            let chat = Chat()
            chat.open(lecture, on: desk)
            chat.clear()
            await wait(0.2)
            stage.heard = []
            let shelf = Shelf(store: store, cloud: cloud, reading: reading, id: lecture)
            chat.ask(Turn(text: words), page: Task { Data() }, along: shelf.along(at: 0, for: words).texts, shelf: shelf)
            for _ in 0..<seconds * 5 where chat.busy { await wait(0.2) }
            return chat
        }
        stage.script = [("I look first.", [("find", ["words": "Light"])]), ("", [("open", ["item": tag(.notebook(light)), "page": 3])]), ("Page 3 has it.", [])]
        var chat = await ask("Open Light at the last page")
        check(chat.turns.last?.answer == "I look first.\n\nPage 3 has it.", "the answer is \(chat.turns.last?.answer ?? "none")")
        let results = stage.heard.last?.flatMap { $0["content"] as? [[String: Any]] ?? [] }.filter { $0["type"] as? String == "tool_result" } ?? []
        check(stage.heard.count == 3 && results.count == 2 && results.allSatisfy { $0["tool_use_id"] is String }, "\(stage.heard.count) rounds, \(results.count) results")
        check(chat.goal == nil, "it goes there before the answer can be read")
        await wait(1.6)
        check(chat.goal == .notebook(light, page: 2), "it goes to \(String(describing: chat.goal))")
        say("tools: \(stage.tools)")

        stage.script = [("", [("arrange", ["folders": [["Silent"]]])]), ("", [])]
        chat = await ask("Make a folder")
        check(chat.turns.last?.trouble == nil && chat.deeds.count == 1, "without a word: \(chat.turns.last?.trouble ?? "no trouble"), \(chat.deeds.count) done")
        chat.deeds.first.map(chat.takeBack)
        check(!store.foldersTopDown.contains { $0.name == "Silent" }, "the folder is still there")

        stage.script = [("", []), ("", [])]
        chat = await ask("Say nothing")
        check(chat.turns.last?.trouble != nil, "no answer, and it doesn't say so")

        stage.script = Array(repeating: ("", [("find", ["words": "Light"])]), count: 30)
        chat = await ask("Without an end", 40)
        say("without an end: \(stage.heard.count) rounds, trouble \(chat.turns.last?.trouble ?? "none")")
        check(stage.heard.count == 14, "\(stage.heard.count) rounds and not 14")

        stage.typed = "\\section*{Stopped}\nToo late."
        stage.slow = 3
        stage.script = [("", [("transcribe", ["item": "this", "name": "Stopped"])]), ("Done.", [])]
        chat = Chat()
        chat.open(lecture, on: desk)
        let all = Shelf(store: store, cloud: cloud, reading: reading, id: lecture)
        chat.ask(Turn(text: "Type it up"), page: Task { Data() }, along: [], shelf: all)
        await wait(1)
        chat.stop()
        for _ in 0..<50 where chat.busy { await wait(0.2) }
        await wait(3)
        say("stopped: trouble \(chat.turns.last?.trouble ?? "none"), answer \(chat.turns.last?.answer ?? "none")")
        check(chat.deeds.isEmpty && !store.documents.contains { $0.name.hasPrefix("Stopped") }, "it went on after Stop")
        stage.slow = 0.1

        // The notebook is closed while it types: then the home screen says it.
        stage.slow = 1.5
        stage.script = [("", [("transcribe", ["item": "this", "name": "Closed"])]), ("Done.", [])]
        chat = Chat()
        chat.open(lecture, on: desk)
        chat.ask(Turn(text: "Type it up"), page: Task { Data() }, along: [], shelf: Shelf(store: store, cloud: cloud, reading: reading, id: lecture))
        await wait(0.5)
        desk.close()
        desk.strip.removeFromSuperview()
        for _ in 0..<100 where chat.busy { await wait(0.2) }
        say("closed: the home screen says \(Home.shared.word?.text ?? "nothing")")
        check(Home.shared.word?.undo != nil && store.documents(in: graphs.id).contains { $0.name == "Closed.pdf" }, "nothing is said after the notebook was closed")
        Home.shared.word?.undo?()
        check(!store.documents.contains { $0.name == "Closed.pdf" }, "it wasn't taken back from the home screen")
        Home.shared.word = nil

        // Sharing: the line goes away, whatever comes next.
        stage.sheets = 0
        Share.files([store[long]!], [], cloud) { say("trouble: \($0)") }
        check(Home.shared.word?.stop != nil, "nothing says that it is getting ready")
        Share.files([store[light]!], [], cloud) { say("trouble: \($0)") }
        check(Home.shared.word == nil, "the line stays after something short was shared")
        for _ in 0..<60 where stage.sheets == 0 { await wait(0.2) }
        await wait(2)
        check(stage.sheets == 1, "\(stage.sheets) sheets and not 1")
        Share.files([store[long]!, store[light]!], store.documents(in: graphs.id), cloud) { say("trouble: \($0)") }
        Home.shared.word?.stop?()
        check(Home.shared.word == nil, "the line stays after Stop")
        await wait(3)
        check(stage.sheets == 1, "it goes on after Stop")
        Share.files([store[long]!, store[light]!], store.documents(in: graphs.id), cloud) { say("trouble: \($0)") }
        Home.shared.say("Something else")
        for _ in 0..<100 where stage.sheets == 1 { await wait(0.2) }
        await wait(0.5)
        check(stage.sheets == 2 && Home.shared.word?.text == "Something else", "\(stage.sheets) sheets, and it says \(Home.shared.word?.text ?? "nothing")")
        Home.shared.word = nil

        // The open notebook: it stays until the answer is there, and is closed then.
        open(lecture)
        await wait(0.8)
        stage.script = [("", [("trash", ["items": [change("this", store.name(.notebook(lecture)))]])]), ("It is in the trash.", [])]
        chat = await ask("Delete this notebook")
        check(store[lecture] != nil && chat.turns.last?.answer == "It is in the trash.", "it is gone before the answer can be read")
        await wait(1.8)
        check(store[lecture] == nil && store.bin.contains { $0.id == lecture } && desk.gone, "the open notebook isn't in the trash")
        say("the home screen says \(Home.shared.word?.text ?? "nothing")")
        Home.shared.word?.undo?()
        check(store[lecture] != nil && place(.notebook(lecture)) == "Algorithms/Graphs", "the open notebook wasn't taken back")
        Home.shared.word = nil
        // Stopped before the end: nothing is deleted.
        open(lecture)
        await wait(0.8)
        stage.script = [("", [("trash", ["items": [change(tag(.folder(algorithms.id)), "Algorithms")]])]), ("Done.", [])]
        chat = await ask("Delete the folder with this")
        chat.stop()
        await wait(1.8)
        check(store.folder(algorithms.id) != nil && store[lecture] != nil, "deleted although it was stopped")

        // A long file, and a notebook made of it, are read while somebody may be writing.
        let thick = FileManager.default.temporaryDirectory.appending(path: "Thick.pdf")
        try? UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { context in
            for page in 1...60 {
                context.beginPage()
                NSString(string: "Leaf \(page). " + String(repeating: "The wave equation has two solutions that run apart. ", count: 60)).draw(in: CGRect(x: 40, y: 40, width: 500, height: 760), withAttributes: [.font: UIFont.systemFont(ofSize: 11)])
            }
        }.write(to: thick)
        if let id = try? store.put(thick, into: nil), let printed = try? await store.importPages(thick, in: nil) {
            for (name, item) in [("the file", Item.document(id)), ("the notebook", Item.notebook(printed.id))] {
                func read(_ more: [String: Any]) async -> String { await one.look("read", ["item": one.tags.tag(item)].merging(more) { $1 }).compactMap { $0["text"] as? String }.joined() }
                let still = Still(), some: String, from = CACurrentMediaTime()
                still.start()
                let all = await read([:])
                still.stop()
                say("\(name): \(all.count) letters in \(Int((CACurrentMediaTime() - from) * 1000)) ms, longest stops \(still.longest) ms")
                some = await read(["from": 3, "to": 5])
                check(all.contains("Leaf 1.") && all.contains("Leaf 15.") && all.contains("There was no room for pages") && all.count < 70_000, "\(name) isn't read as far as there is room: \(all.prefix(60)) … \(all.suffix(90))")
                check(some.contains("## Page 3 of 60\nLeaf 3.") && some.contains("## Page 5 of 60\nLeaf 5.") && !some.contains("Leaf 6.") && !some.contains("Leaf 2."), "\(name): pages 3 to 5 are \(some.prefix(80)) … \(some.count)")
            }
            store.delete(.document(id))
            store.delete(.notebook(printed.id))
        } else { check(false, "a long file can't be taken in") }
        say("deeds: \(wrong) things wrong")
    }
}
