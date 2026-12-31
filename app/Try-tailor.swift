import SwiftUI
import UIKit

extension Try {
    /// The app set up by asking: what a model calls, what is kept, and that the way back is exact.
    func tailor() async {
        Key.allow(.claude, true)
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        let kept = UserDefaults.standard, cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), stage = Stage()
        for key in Array(Setup.here.keys) + ["setup.past", Desk.besideKey, "quick", "eraser", "eraser.kind"] { kept.removeObject(forKey: key) }
        Stage.now = stage
        high = true
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        let book = make(3, down: true), second = make(2, down: true), board = store.add("Board", in: nil, board: true).id
        store.update(book) { $0.name = "Analysis" }
        let tabs = Tabs()
        tabs.begin()
        tabs.came(second, store)
        func put(_ id: UUID, _ size: CGSize, _ dark: Bool = false) -> UIViewController {
            let host = UIHostingController(rootView: AnyView(NavigationStack { NotebookView(id: id, path: .constant([.notebook(id)])).id(id) }
                .environment(store).environment(cloud).environment(icloud).environment(reading).environment(tabs).environment(\.scenePhase, .active)))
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
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
        }
        /// Everything that is kept, but for what only counts what was asked.
        func all() -> NSDictionary {
            (kept.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]).filter { !["setup.past", "tabs.open", "answers.beside", "clues"].contains($0.key) && !$0.key.hasPrefix("NS") } as NSDictionary
        }
        func differs(_ one: NSDictionary, _ other: NSDictionary) -> [String] {
            Set((one.allKeys + other.allKeys).compactMap { $0 as? String }).filter { (one[$0] as? NSObject) != (other[$0] as? NSObject) }.sorted()
        }
        func row(_ kind: TopBar.Kind = .book, _ zone: TopBar.Zone = .middle) -> [BarItem] { TopBar.kept(kind)[zone].map(\.item) }

        var host = put(book, CGSize(width: 1180, height: 820))
        await wait(1.5)
        guard let desk = Desk.opened.last else { return check(false, "nothing is open") }
        var done: [Deed] = []
        var one = Shelf(store: store, cloud: cloud, reading: reading, id: book)
        one.did = { done.append($0) }
        @discardableResult func act(_ input: [String: Any], _ tool: String = "customize") async -> String {
            let said = await one.act(tool, input) { _ in }
            say("\(input.keys.sorted()): \(said.replacingOccurrences(of: "\n", with: " / ").prefix(220))")
            await wait(0.6)
            return said
        }
        /// Does it, looks, and takes it back: nothing may be left of it.
        func round(_ name: String, _ input: [String: Any], picture: Bool = false, _ right: () -> Bool) async {
            let before = all(), count = done.count
            await act(input)
            check(right(), "\(name): not as asked")
            check(done.count == count + 1, "\(name): \(done.count - count) things were told")
            say("  told: \(done.last?.text ?? "-")")
            if picture { shot(name, host) }
            done.last?.back?()
            await wait(0.6)
            let other = differs(before, all())
            check(other.isEmpty, "\(name): \(other) didn't come back")
        }

        // The usual bar, and what isn't there.
        let story = await act([:], "setup")
        print(story.split(separator: "\n").map { "Z W   | " + $0 }.joined(separator: "\n"))
        check(story.contains("This one is open now") && story.contains("- tabs: on") && story.contains("bookmark"), "the story isn't whole")
        await round("a bookmark before the eraser", ["buttons": [["button": "bookmark", "do": "put", "next_to": "eraser", "side": "before"]]], picture: true) {
            let row = row(); return row.firstIndex(of: .bookmark).map { row[$0 + 1] == .eraser } == true && row.count == TopBar.tools.count + 1
        }
        await round("the ruler beside the pen", ["buttons": [["button": "ruler", "do": "put", "next_to": "pen"]]]) { row().prefix(2) == [.pen, .ruler] && row().count == TopBar.tools.count }
        await round("tools on the left, no tabs, mint", ["settings": ["tools_side": "left", "tabs": false, "theme": "mint", "light_or_dark": "light"]], picture: true) {
            desk.dock == .left && ColorTheme.now == .mint && kept.object(forKey: Tabs.key) as? Bool == false
        }
        check(desk.dock == .top && ColorTheme.now == .classic, "the open notebook didn't follow back: \(desk.dock), \(ColorTheme.now)")
        await round("no bar", ["settings": ["top_bar": false, "glass": 60]], picture: true) { kept.object(forKey: TopBar.solidKey) as? Bool == false && kept.double(forKey: TopBar.glassKey) == 0.6 }
        await round("a thin blue pen", ["tools": [["tool": "pen", "colour": "#1a56db", "width": 0.4], ["tool": "highlighter", "width": 6], ["tool": "eraser", "size": "large", "erases": "whole_strokes"]]], picture: true) {
            desk.color == "1A56DB" && desk.inks.contains("1A56DB") && abs(Pen.width(.pen) - 1.6) < 0.01 && Pen.width(.marker) == 24 && desk.eraser == 70 && desk.erases == .stroke
        }
        check(desk.color == "000000" && desk.eraser == 32 && !desk.inks.contains("1A56DB"), "the pen in the hand didn't follow back: \(desk.color), \(desk.eraser)")
        await round("only two colours", ["pen_colours": ["2338B8", "C42B30"]]) { desk.inks == ["2338B8", "C42B30", "000000"] }
        await round("for a whiteboard and a canvas", ["for": "all", "buttons": [["button": "laser_pointer", "do": "remove"]], "button_size": 120]) {
            !row().contains(.laser) && !row(.board).contains(.laser) && TopBar.kept(.canvas).common == 1.2 && TopBar.kept(.board).common == 1.2
        }
        await round("the other colour of a canvas", ["for": "canvas", "tools": [["tool": "brush", "colour": "8A5A3B", "width": 10]]]) { kept.string(forKey: "canvas.brush.color") == "8A5A3B" && kept.double(forKey: "canvas.brush.width") == 40 && kept.object(forKey: "brush.color") == nil }
        await round("in Hebrew", ["settings": ["app_language": "he"]]) { Tongue.chosen == "he" }

        // A bar that somebody arranged, with a button of a later version in it: every letter of it has to come back.
        let own = Data(#"{"numbers":true,"groups":{"middle":[{"item":"pen","size":1.3},{"item":"hologram","size":1},{"item":"eraser","size":1.3}],"left":[{"item":"home","size":1}]}}"#.utf8)
        kept.set(own, forKey: TopBar.key)
        await wait(0.5)
        await round("an arranged bar", ["buttons": [["button": "lasso", "do": "put"], ["button": "pen", "do": "remove"]]], picture: true) { row() == [.eraser, .lasso] && desk.tool == .pen }
        check(kept.data(forKey: TopBar.key) == own, "the arranged bar isn't the same any more")
        await round("back to the usual one", ["usual": ["buttons"]]) { TopBar.kept(.book).looks(like: .usual) }

        // Undo after something was changed by hand.
        await act(["buttons": [["button": "ruler", "do": "put"]], "settings": ["tabs": false]])
        let byHand = Data(#"{"numbers":true,"groups":{"middle":[{"item":"brush","size":1}],"left":[{"item":"home","size":1}]}}"#.utf8), undo = done.last
        kept.set(byHand, forKey: TopBar.key)
        undo?.back?()
        await wait(0.4)
        check(kept.data(forKey: TopBar.key) == byHand && kept.object(forKey: Tabs.key) == nil, "Undo went over what was arranged by hand")
        check(done.last?.back == nil && done.last?.sign == "hand.raised", "nobody says that it stays")
        say("  told: \(done.last?.text ?? "-")")
        kept.removeObject(forKey: TopBar.key)

        // “As it was before”, twice, also without the buttons below the answer.
        let start = all()
        await act(["settings": ["theme": "rose"]])
        await act(["settings": ["theme": "blue"], "buttons": [["button": "undo", "do": "remove"]]])
        await act(["back": true])
        check(ColorTheme.now == .rose && row(.book, .below) == [.undo, .redo], "one step back: \(ColorTheme.now)")
        await act(["back": true])
        check(differs(start, all()).isEmpty && ColorTheme.now == .classic, "two steps back: \(differs(start, all()))")
        await act(["back": true])

        // Nonsense, and what is so already.
        let count = done.count, quiet = all()
        for input: [String: Any] in [["buttons": [["button": "hologram", "do": "put"]]], ["buttons": [["button": "home", "do": "remove"]]], ["settings": ["tabs": true, "theme": "pink", "api_key": "x"]], [:], ["buttons": [["button": "show_all", "do": "put"]], "for": "notebook"],
                                      ["tools": [["tool": "pen", "colour": "blue"], ["tool": "lasso", "colour": "000000"]]], ["buttons": [["button": "pen", "do": "put"]]]] { await act(input) }
        check(done.count == count && differs(quiet, all()).isEmpty, "nonsense changed \(differs(quiet, all()))")

        // The ruler lies on the page, and its button goes away.
        desk.rule()
        await round("no ruler", ["buttons": [["button": "ruler", "do": "remove"]]]) { !desk.ruled }

        // Two changes for one question are one below the answer, and one tap takes both back.
        let chat = Chat(), before = all()
        chat.open(book, on: desk)
        stage.script = [("", [("customize", ["settings": ["theme": "purple"]])]), ("", [("customize", ["settings": ["theme": "orange", "light_or_dark": "dark"], "buttons": [["button": "zoom_in", "do": "put"], ["button": "zoom_out", "do": "put"]]])]), ("Done: orange, dark, with zoom buttons.", [])]
        chat.ask(Turn(text: "Make it orange and dark, with zoom buttons"), page: Task { Data() }, along: [], shelf: Shelf(store: store, cloud: cloud, reading: reading, id: book))
        for _ in 0..<60 where chat.busy { await wait(0.2) }
        say("below the answer: \(chat.deeds.map(\.text))")
        check(chat.deeds.count == 1 && ColorTheme.now == .orange, "\(chat.deeds.count) below the answer")
        if let deed = chat.deeds.first { chat.takeBack(deed) }
        await wait(0.5)
        check(differs(before, all()).isEmpty && ColorTheme.now == .classic, "both back: \(differs(before, all()))")

        // From outside: told over the open page.
        Remote.shared.begin(store, cloud, reading)
        one.did = { Remote.shared.deeds.append($0) }
        await act(["buttons": [["button": "bookmark", "do": "put"]]])
        await wait(1)
        shot("asked for in the Claude app", host)
        check(Remote.shared.deeds.isEmpty, "it wasn't told over the page")
        away(host)
        await wait(0.5)

        // The same with the answer beside the page.
        kept.removeObject(forKey: TopBar.key)
        let asked = Chat()
        asked.open(book)
        stage.script = [("", [("customize", ["settings": ["tabs": false], "buttons": [["button": "bookmark", "do": "put", "next_to": "eraser", "side": "after"]], "tools": [["tool": "pen", "colour": "2338B8"]]])]), ("The tabs are gone, there is a bookmark next to the eraser, and your pen is blue.", [])]
        asked.ask(Turn(text: "Get rid of the tabs, put a bookmark next to the eraser and make my pen blue"), page: Task { try? await Task.sleep(for: .seconds(2)); return Data() }, along: [], shelf: Shelf(store: store, cloud: cloud, reading: reading, id: book))
        host = put(book, CGSize(width: 1180, height: 820))
        await wait(1)
        if Desk.opened.last?.panel == false { Desk.opened.last?.togglePanel() }
        for _ in 0..<60 where asked.busy { await wait(0.2) }
        await wait(2)
        shot("asked for beside the page", host)
        for deed in asked.deeds { asked.takeBack(deed) }
        away(host)
        await wait(0.5)

        host = put(board, CGSize(width: 1000, height: 700), true)
        await wait(1)
        one = Shelf(store: store, cloud: cloud, reading: reading, id: board)
        one.did = { done.append($0) }
        await round("on a whiteboard", ["buttons": [["button": "zoom_level", "do": "put"], ["button": "pages", "do": "put"]]], picture: true) { row(.board, .right).contains(.zoom) && !TopBar.kept(.book)[.right].contains { $0.item == .zoom } }
        away(host)
        say("tailor: \(wrong) things wrong")
    }
}
