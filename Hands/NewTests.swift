import PencilKit
import XCTest
import PDFKit

/// What came on the last day of 2026: the round button, asking the AI to do things, familiar layouts, new tools, the library over a page, homework from a (made-up) university, typed documents.
final class NewTests: HandsCase {
    // MARK: Helpers

    var buttons: String { app.buttons.allElementsBoundByIndex.prefix(70).map(\.label).filter { !$0.isEmpty }.joined(separator: " | ") }
    /// What Apple's own windows ask, such as for the microphone.
    func allow(_ yes: Bool) -> Int {
        var count = 0
        for _ in 0..<3 {
            let window = board.alerts.firstMatch; guard window.waitForExistence(timeout: 2.5) else { break }
            count += 1; note("the system asks: \(window.label)")
            let one = (yes ? ["Allow", "Allow While Using App", "OK"] : ["Don’t Allow", "Don't Allow"]).map { window.buttons[$0].firstMatch }.first { $0.exists }
            (one ?? window.buttons.element(boundBy: yes ? 1 : 0)).tap(); Thread.sleep(forTimeInterval: 0.8)
        }
        return count
    }
    /// Until the AI has finished.
    func settle() { let stop = app.buttons["Stop"].firstMatch; for _ in 0..<30 where stop.exists { Thread.sleep(forTimeInterval: 0.5) }; Thread.sleep(forTimeInterval: 0.6) }
    /// Says something to the round button.
    func errand(_ text: String, _ wait: Double = 3) {
        let round = any("talk"); guard round.waitForExistence(timeout: 8) else { shot("no-round-button"); return XCTFail("no round button for “\(text)”: \(buttons)") }
        let type = any("talk-type"); if !type.exists { round.tap() }
        guard type.waitForExistence(timeout: 5) else { shot("no-card"); return XCTFail("a tap on the round button opens nothing") }
        type.tap(); type.typeText(text)
        let send = any("talk-send"); guard send.waitForExistence(timeout: 3) else { shot("no-send"); return XCTFail("nothing to send with") }
        send.tap(); Thread.sleep(forTimeInterval: wait); settle()
    }
    /// Says something to the AI in an open notebook.
    func ask(_ text: String, _ wait: Double = 4) {
        if !any("type").exists { let ai = app.buttons.matching(NSPredicate(format: "label IN {'Claude', 'ChatGPT', 'Gemini', 'DeepSeek', 'Kimi', 'Ask'}")).firstMatch; if ai.waitForExistence(timeout: 4) { ai.tap() } else { shot("no-ai"); return XCTFail("no button for the AI: \(buttons)") } }
        let field = any("type"); guard field.waitForExistence(timeout: 5) else { shot("no-line"); return XCTFail("nowhere to type a question") }
        field.tap(); field.typeText(text); any("send").tap(); Thread.sleep(forTimeInterval: wait); if wait > 1 { settle() }
    }
    func undo() { let one = app.buttons["Undo"]; let all = app.buttons.matching(NSPredicate(format: "label == 'Undo'")).allElementsBoundByIndex.filter { $0.isHittable && $0.isEnabled }; if let last = all.max(by: { $0.frame.minY < $1.frame.minY }) { last.tap() } else { shot("no-undo"); XCTFail("no Undo to tap: \(one.exists)") }; Thread.sleep(forTimeInterval: 1.5) }
    func putAway() { if any("talk-type").exists || app.buttons["Close"].firstMatch.exists { at(0.7, 0.55).tap(); Thread.sleep(forTimeInterval: 0.8) } }
    /// A picture from while a finger is still down.
    func during(_ seconds: Double, _ what: String) { DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { [weak self] in self?.shot(what, wait: 0) } }
    var bins: Int { ((try? FileManager.default.contentsOfDirectory(at: (documents ?? URL(filePath: "/none")).appending(path: "Trash"), includingPropertiesForKeys: nil)) ?? []).count }
    func file(_ name: String) -> [String] { let all = FileManager.default.enumerator(at: documents ?? URL(filePath: "/none"), includingPropertiesForKeys: nil)?.compactMap { ($0 as? URL)?.lastPathComponent } ?? []; return all.filter { $0.contains(name) } }

    // MARK: The round button

    func testNewRoundButton() {
        for (name, key) in [("without", String?.none), ("with", "sk-ant-demo")] {
            app.resetAuthorizationStatus(for: .microphone)
            begin(key); make("Notebook", "Linear algebra"); home(); make("Folder", "Physics"); if any("home").exists { home() }
            let round = any("talk"); guard round.waitForExistence(timeout: 6) else { shot("no-button"); XCTFail("no round button \(name) an AI"); continue }
            note("\(name): the button at \(round.frame), \(round.label)"); shot(name + "-home")
            let f = round.frame, size = app.windows.firstMatch.frame.size, place: (Double, Double) = (Double(f.midX / size.width), Double(f.midY / size.height))
            // A real tap, by place and not by name.
            at(place.0, place.1).tap(); Thread.sleep(forTimeInterval: 1.5); shot(name + "-tapped")
            if key == nil { XCTAssertTrue(app.keyboards.firstMatch.exists, "a tap without an AI doesn't lead to the search"); app.typeText("linear"); shot("without-search", wait: 2); XCTAssertTrue(button(from: "Linear algebra").exists); again() } else {
                XCTAssertTrue(any("talk-type").exists, "a tap opens no card"); XCTAssertTrue(app.keyboards.firstMatch.exists, "a tap doesn't bring the keyboard"); putAway(); XCTAssertFalse(any("talk-type").exists, "a tap beside the card doesn't close it")
            }
            // Held, the first time: the system asks for the microphone.
            during(1.5, name + "-held-first"); at(place.0, place.1).press(forDuration: 2.2); let asked = allow(false); shot(name + "-not-allowed", wait: 1); note("\(name): \(asked) questions of the system"); here("the microphone isn't allowed"); again()
            during(1.5, name + "-held-again"); at(place.0, place.1).press(forDuration: 2.2); shot(name + "-held-lifted", wait: 1); here("held without the microphone"); again()
            // Held and slid away, quick taps, a held one while the card is open.
            during(1.2, name + "-slid"); touch([[place, place, place, (place.0 - 0.3, place.1 - 0.3)]], seconds: 2); shot(name + "-slid-away", wait: 1); XCTAssertFalse(any("talk-type").exists, "sliding away leaves the card open"); here("slid away")
            for _ in 0..<7 { at(place.0, place.1).tap() }; shot(name + "-many-taps"); here("many quick taps"); again()
        }
        // In a folder, sideways, and above the bar that shows after something was done.
        open("Physics"); shot("in-a-folder"); XCTAssertTrue(any("talk").isHittable); XCUIDevice.shared.orientation = .landscapeLeft; shot("lying", wait: 1.5); errand("Open Linear algebra"); shot("went-there", wait: 1); XCTAssertTrue(any("home").waitForExistence(timeout: 6), "asked for a notebook it doesn't go there")
        XCUIDevice.shared.orientation = .portrait; home(); hold("Linear algebra"); tap("Delete"); Thread.sleep(forTimeInterval: 0.5); shot("above-the-bar", wait: 0.3)
        let undo = app.buttons["Undo"].firstMatch, round = any("talk"); if undo.exists, round.exists { XCTAssertFalse(undo.frame.intersects(round.frame), "the round button lies on Undo") }
    }
    /// With the microphone allowed, and nobody saying a word.
    func testNewRoundButtonHears() {
        app.resetAuthorizationStatus(for: .microphone); begin("sk-ant-demo"); make("Notebook", "Waves"); home()
        let f = any("talk").frame, size = app.windows.firstMatch.frame.size, x = Double(f.midX / size.width), y = Double(f.midY / size.height)
        at(x, y).press(forDuration: 1); _ = allow(true); shot("allowed", wait: 1); again()
        for (n, long) in [0.5, 1, 3].enumerated() { during(long * 0.8, "hears-\(n)"); at(x, y).press(forDuration: long); shot("silence-\(n)", wait: 2.5); let red = says("didn't work", 0.5) || says("couldn't", 0.5); XCTAssertFalse(red, "silence for \(long) s shows an error"); here("silence"); again() }
        any("talk").tap(); tap("Say it"); shot("listening", wait: 1.5); if app.buttons["Cancel"].firstMatch.exists { tap("Cancel") }; shot("cancelled", wait: 1); here("cancelled")
    }
    /// Files are found, opened, named, moved, pinned, covered and deleted by asking. Whatever was done can be taken back.
    func testNewErrands() {
        begin("sk-ant-demo"); make("Folder", "Physics"); if any("home").exists { home() }; for name in ["Waves", "Optics", "Lists"] { make("Notebook", name); word(0.2, 0.3, 0.4); home() }
        Thread.sleep(forTimeInterval: 1.5); let ink = book("Waves")?.bytes ?? 0; XCTAssertGreaterThan(ink, 0)
        errand("Rename Waves to Oscillations"); shot("renamed"); XCTAssertNotNil(book("Oscillations")); undo(); shot("renamed-back"); XCTAssertNotNil(book("Waves"), "Undo doesn't bring the name back"); again()
        errand("Move Waves to Physics"); shot("moved"); putAway(); open("Physics"); shot("in-physics"); XCTAssertTrue(button(from: "Waves").exists); again()
        errand("Give Optics a rose cover"); shot("cover"); undo(); shot("cover-back"); again()
        errand("Make a folder Chemistry"); shot("folder"); putAway(); XCTAssertTrue(button(from: "Chemistry").waitForExistence(timeout: 3)); again()
        errand("Pin Lists"); shot("pinned"); again()
        errand("Open Lists"); shot("opened"); XCTAssertTrue(any("home").waitForExistence(timeout: 4), "it doesn't go there"); home()
        // A notebook, then a folder with one in it.
        errand("Delete Lists"); shot("deleted"); XCTAssertNil(book("Lists")); undo(); XCTAssertNotNil(book("Lists"), "Undo doesn't bring the notebook back"); again()
        errand("Delete Lists and Physics"); shot("two-deleted"); XCTAssertNil(book("Lists")); XCTAssertNil(book("Waves"), "what was in the folder is still there"); undo(); shot("two-back"); XCTAssertNotNil(book("Lists")); XCTAssertEqual(book("Waves")?.bytes, ink, "the ink of what was in the folder isn't what it was"); again()
        open("Physics"); XCTAssertTrue(button(from: "Waves").waitForExistence(timeout: 4), "it isn't in its folder any more"); again()
        // Deleted and left like that: the trash gives it back.
        errand("Delete Waves"); XCTAssertNil(book("Waves")); again(); settings(); for _ in 0..<5 where !(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Trash'")).firstMatch.isHittable) { app.swipeUp() }; app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Trash'")).firstMatch.tap(); shot("trash", wait: 1.5); open("Waves"); tap("Put back"); Thread.sleep(forTimeInterval: 1); XCTAssertEqual(book("Waves")?.bytes, ink, "the trash doesn't give the ink back"); again()
        // What isn't there, a tool that isn't there, and both at once.
        errand("Delete Nothing like this"); shot("nothing"); XCTAssertEqual(books.count, 3); again(); errand("Use a tool that is not there"); shot("no-tool"); here("a tool that isn't there"); again()
        errand("Make a whiteboard called Plans", 4); shot("whiteboard"); XCTAssertNotNil(book("Plans")); here("errands")
    }
    /// The open notebook is deleted by asking in it, and comes back whole.
    func testNewDeleteTheOpenOne() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); word(0.2, 0.25, 0.4); Thread.sleep(forTimeInterval: 1.5); let ink = book("Waves")?.bytes ?? 0; word(0.2, 0.35, 0.4)
        ask("Delete Waves", 0.4); shot("asked"); Thread.sleep(forTimeInterval: 5); shot("gone", wait: 1); XCTAssertNil(book("Waves"), "the open notebook is not deleted"); here("the open notebook is deleted"); undo(); shot("back"); XCTAssertGreaterThan(book("Waves")?.bytes ?? 0, ink, "the last words are lost"); open("Waves"); shot("open-again", wait: 1.5)
        ask("Rename Waves to Optics"); shot("renamed-open"); ask("Add a page"); shot("page-added"); XCTAssertEqual(book("Optics")?.pages.count, 2); ask("Where is the mistake"); shot("remarks", wait: 1.5); word(0.3, 0.6, 0.2); shot("wrote-with-remarks"); home(); shot("home"); here("asking in a notebook")
    }

    // MARK: Set up by asking, layouts, new tools

    func testNewSetUp() {
        begin("sk-ant-demo"); make("Notebook", "One"); home(); make("Notebook", "Waves"); word(0.2, 0.3, 0.4)
        ask("Put the timer in the bar"); shot("timer"); XCTAssertTrue(app.buttons["Timer"].firstMatch.exists, "no timer in the bar"); undo(); shot("timer-back"); XCTAssertFalse(app.buttons["Timer"].firstMatch.exists, "Undo leaves the timer")
        ask("Get rid of the tabs"); shot("no-tabs"); XCTAssertFalse(any("tabs").exists); undo(); shot("tabs-back"); XCTAssertTrue(any("tabs").exists, "Undo doesn't bring the tabs back")
        ask("Make it dark"); shot("dark"); undo(); shot("light")
        ask("Two rows"); shot("two-rows"); undo(); shot("one-row"); ask("Two rows"); ask("I want it like it was"); shot("like-it-was"); word(0.2, 0.5, 0.3); shot("written"); home(); open("Waves"); shot("again", wait: 1); here("set up by asking")
    }
    func testNewLayouts() {
        begin("sk-ant-demo"); for name in ["One", "Two", "Three"] { make("Notebook", name); word(0.2, 0.35, 0.3); home() }
        for (n, layout) in ["two_rows", "floating", "one_bar", "two_rows"].enumerated() {
            appearance(); let card = any("layout-" + layout); for _ in 0..<6 where !(card.exists && card.isHittable) { app.swipeUp(velocity: .slow) }
            guard card.exists else { shot("no-layouts"); return XCTFail("no familiar layouts in Appearance") }
            card.tap(); shot("\(n)-\(layout)-chosen", wait: 0.8); XCTAssertTrue(card.isSelected, "\(layout) isn't marked"); clear(); open("Two"); shot("\(n)-\(layout)-open", wait: 1)
            let before = book("Two")?.bytes ?? 0; word(0.3, 0.5, 0.3); shot("\(n)-\(layout)-written"); Thread.sleep(forTimeInterval: 1.5); XCTAssertGreaterThan(book("Two")?.bytes ?? 0, before, "in \(layout) a word isn't kept")
            XCUIDevice.shared.orientation = .landscapeLeft; shot("\(n)-\(layout)-lying", wait: 1.5); word(0.4, 0.6, 0.2); XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 1)
            if layout == "two_rows" {
                for name in ["Colours", "Width"] { let one = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch; note("\(name): \(one.exists)") }; note("two rows: \(buttons)")
                if n == 3 { for tool in ["marker", "pen", "eraser", "pen"] { any("tool-" + tool).tap(); shot("two-rows-" + tool); word(0.2, 0.7, 0.3) } }
            }
            home()
        }
        // Something of it is changed: then it is "Yours", and stays that after another one was tried.
        open("Two"); ask("Take the tape out of the bar"); home(); appearance(); let own = any("layout-own"); for _ in 0..<6 where !(own.exists && own.isHittable) { app.swipeUp(velocity: .slow) }; XCTAssertTrue(own.exists, "a changed bar isn't “Yours”"); shot("yours"); if own.exists { any("layout-one_bar").tap(); Thread.sleep(forTimeInterval: 0.8); own.tap(); shot("yours-again", wait: 0.8); XCTAssertTrue(own.isSelected) }; clear(); open("Two"); shot("yours-open", wait: 1); here("layouts")
    }
    func testNewTools() {
        begin("sk-ant-demo", ["-AppleLocale", "en_US"]); make("Notebook", "Extras"); word(0.2, 0.4, 0.4); ask("Put the tape, stickers, timer, speech to text, colours and widths in the bar"); shot("bar"); note("bar: \(buttons)")
        if app.buttons["Close"].firstMatch.exists, app.buttons["Close"].firstMatch.isHittable { app.buttons["Close"].firstMatch.tap() } else { home(); open("Extras") }; Thread.sleep(forTimeInterval: 1); shot("room")
        let tape = any("tool-tape"); if tape.waitForExistence(timeout: 3) {
            tape.tap(); line((0.15, 0.4), (0.65, 0.4), .slow); shot("taped", wait: 1); any("tool-pen").tap(); at(0.4, 0.4).tap(); shot("lifted", wait: 1); at(0.4, 0.4).tap(); shot("down-again", wait: 1); tape.tap(); at(0.4, 0.4).tap(); shot("in-the-hand", wait: 1); at(0.5, 0.85).tap(); tap("Undo"); shot("undone", wait: 1); tap("Redo"); shot("redone", wait: 1)
            tape.tap(); shot("tape-choices", wait: 1); at(0.5, 0.85).tap(); Thread.sleep(forTimeInterval: 0.6)
        } else { XCTFail("no tape in the bar") }
        any("tool-pen").tap(); let stickers = app.buttons["Stickers"].firstMatch; if stickers.waitForExistence(timeout: 3) {
            let things = book("Extras")?.things ?? 0; stickers.tap(); shot("stickers", wait: 1); let one = app.popovers.buttons.element(boundBy: 4); if one.exists { note("sticker \(one.label)"); one.tap() } else { note("no popover: \(buttons)"); at(0.5, 0.2).tap() }; shot("stuck", wait: 1.5); note("things: \(things) then \(book("Extras")?.things ?? -1)"); at(0.5, 0.9).tap()
        } else { XCTFail("no stickers") }
        let timer = app.buttons["Timer"].firstMatch; if timer.waitForExistence(timeout: 3) {
            timer.tap(); shot("timer", wait: 1); let wheel = app.pickerWheels.firstMatch; if wheel.exists { wheel.adjust(toPickerWheelValue: "1 min") }; tap("Start"); _ = allow(true); shot("running", wait: 1.5); word(0.2, 0.6, 0.3); home(); shot("home-while-running"); again(); open("Extras"); shot("still-running", wait: 1); let began = Date.now
            for _ in 0..<70 { Thread.sleep(forTimeInterval: 1); if board.otherElements["NotificationShortLookView"].exists || app.alerts.firstMatch.exists || says("Time", 0.1) { break } }; shot("rings", wait: 0); note("something after \(Date.now.timeIntervalSince(began)) s"); clear(); shot("after-the-ring", wait: 3)
        } else { XCTFail("no timer") }
        let speech = app.buttons["Speech"].firstMatch; if speech.waitForExistence(timeout: 3) { app.resetAuthorizationStatus(for: .microphone); app.activate(); Thread.sleep(forTimeInterval: 2); if !speech.exists { again(); open("Extras") }; speech.tap(); _ = allow(false); shot("speech-not-allowed", wait: 1.5); here("speech without the microphone") } else { XCTFail("no speech") }
        // All of it is still there after the next start.
        again(); open("Extras"); shot("next-start", wait: 1.5)
    }

    // MARK: The library over a page, pages at both ends, the menu

    func testNewLibraryPanel() {
        for (name, more, edge, far) in [("left", [String](), 0.004, 0.55), ("hebrew", ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"], 0.996, 0.45)] {
            begin(); make("Folder", "Physics"); if any("home").exists { home() }; for n in 1...4 { make("Notebook", "Book \(n)"); word(0.2, 0.3, 0.4); home() }; make("Notebook", "Down", ["Downwards"]); word(0.2, 0.3, 0.4); home()
            again(more); if button(from: "Book 2").waitForExistence(timeout: 8) { open("Book 2") } else { shot(name + "-no-book"); XCTFail("no Book 2"); continue }
            let pages = book("Book 2")?.pages.count ?? 0, bytes = book("Book 2")?.bytes ?? 0
            /// A folder: the notebooks have tabs of the same names.
            func there() -> Bool { let folder = button(from: "Physics"); return folder.exists && folder.isHittable }
            for (n, speed) in [XCUIGestureVelocity.slow, .default, .fast].enumerated() {
                line((edge, 0.5), (far, 0.5), speed); shot("\(name)-pulled-\(n)", wait: 1); let came = there(); note("\(name), pull \(n): the files are \(came ? "there" : "not there")"); XCTAssertTrue(came, "\(name): pull \(n) from the edge doesn't bring the files")
                if came { if n == 0 { line((edge == 0.004 ? 0.05 : 0.95, 0.6), (far, 0.6), .default); shot(name + "-folders", wait: 1); line((edge == 0.004 ? 0.3 : 0.7, 0.6), (edge == 0.004 ? 0.03 : 0.97, 0.6), .default); shot(name + "-folders-away", wait: 1) }; for _ in 0..<2 where there() { at(edge == 0.004 ? 0.95 : 0.05, 0.6).tap(); Thread.sleep(forTimeInterval: 1) }; XCTAssertFalse(there(), "\(name): a tap beside doesn't close them") }
            }
            // Only a little, and back.
            line((edge, 0.5), (edge == 0.004 ? 0.1 : 0.9, 0.5), .slow); shot(name + "-a-little", wait: 1); XCTAssertFalse(there(), "\(name): a small pull opens the files"); XCTAssertEqual(book("Book 2")?.pages.count, pages, "\(name): a pull from the edge makes a page"); XCTAssertEqual(book("Book 2")?.bytes, bytes, "\(name): a pull from the edge writes")
            line((edge, 0.5), (far, 0.5)); Thread.sleep(forTimeInterval: 1); if there() { button(from: "Book 3").tap(); shot(name + "-other", wait: 1.5); word(0.3, 0.6, 0.3); Thread.sleep(forTimeInterval: 1.5); XCTAssertGreaterThan(book("Book 3")?.bytes ?? 0, bytes, "\(name): after changing over the page nothing is written") }
            XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5); line((edge, 0.5), (far, 0.5)); shot(name + "-lying", wait: 1); XCUIDevice.shared.orientation = .portrait; again(more); open("Down"); line((edge, 0.5), (far, 0.5)); shot(name + "-downwards", wait: 1); here("the library over a page")
        }
    }
    func testNewPagesAtBothEnds() {
        for (name, more) in [("side", [String]()), ("down", ["Downwards"])] {
            begin(); make("Notebook", "Ends", more); word(0.3, 0.4, 0.3); Thread.sleep(forTimeInterval: 1); let first = book("Ends")?.pages.first ?? ""; again(["-pencil", "YES"]); open("Ends")
            func count() -> Int { book("Ends")?.pages.count ?? 0 }
            /// By one finger, as with a Pencil. Two of them, slowly, also zoom a little, and then no page comes where they lie below each other.
            func pull(_ a: (Double, Double), _ b: (Double, Double), _ seconds: Double, _ rest: Double = 0) { touch([[a, b]], seconds: seconds, rest: rest); Thread.sleep(forTimeInterval: 1.5) }
            let back: ((Double, Double), (Double, Double)) = name == "side" ? ((0.2, 0.5), (0.85, 0.5)) : ((0.5, 0.25), (0.5, 0.8)), on = (back.1, back.0)
            pull(back.0, back.1, 0.8, 0.3); shot(name + "-before-slowly"); note("\(name): \(count()) pages after a slow pull past the first"); XCTAssertEqual(count(), 2, "\(name): pulling past the first page adds none"); XCTAssertEqual(book("Ends")?.pages.last, first, "\(name): the new page isn't before the first")
            pull(on.0, on.1, 0.4); pull(on.0, on.1, 0.8, 0.3); shot(name + "-after"); note("\(name): \(count()) pages after going on past the last"); let now = count(); XCTAssertEqual(now, 3, "\(name): pulling past the last page")
            // Let go early, and very quickly.
            let short: (Double, Double) = name == "side" ? (on.0.0 - 0.1, on.0.1) : (on.0.0, on.0.1 - 0.08)
            touch([[on.0, short]], seconds: 0.5, rest: 0.3); Thread.sleep(forTimeInterval: 1.5); shot(name + "-early"); XCTAssertEqual(count(), now, "\(name): let go early, a page came all the same")
            for _ in 0..<4 { pull(on.0, on.1, 0.12) }; note("\(name): \(count()) pages after four flicks past the end"); shot(name + "-flicks"); word(0.3, 0.6, 0.2); home(); here("pages at both ends"); shot(name + "-home")
        }
    }
    func testNewSwipesOnTheHomeScreen() {
        for (name, more, way) in [("left", [String](), 1.0), ("hebrew", ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"], -1.0)] {
            begin(); make("Folder", "Physics"); open("Physics"); for n in 1...3 { make("Notebook", "Wave \(n)"); home() }; again(); for n in 1...5 { make("Notebook", "Book \(n)"); home() }; again(more); Thread.sleep(forTimeInterval: 1)
            func x(_ a: Double) -> Double { way > 0 ? a : 1 - a }
            func tile(_ n: Int) -> CGRect { button(from: "Book \(n)").frame }
            shot(name + "-start"); let closed = tile(1)
            // The menu may be open from the start: closed first.
            line((x(0.8), 0.7), (x(0.2), 0.7)); shot(name + "-closed", wait: 1); let away = tile(1)
            for (n, speed) in [XCUIGestureVelocity.slow, .default, .fast].enumerated() {
                line((x(0.3), 0.7), (x(0.8), 0.7), speed); shot("\(name)-menu-\(n)", wait: 1); let open = tile(1); note("\(name) \(n): start \(closed), closed \(away), open \(open)"); XCTAssertNotEqual(open.minX, away.minX, "\(name): the files don't move along with the menu, swipe \(n)")
                line((x(0.8), 0.7), (x(0.3), 0.7), speed); Thread.sleep(forTimeInterval: 1); XCTAssertEqual(tile(1).minX, away.minX, accuracy: 2, "\(name): the menu doesn't close, swipe \(n)")
            }
            line((x(0.3), 0.7), (x(0.36), 0.7), .slow); shot(name + "-half", wait: 1); XCTAssertEqual(tile(1).minX, away.minX, accuracy: 2)
            // Out of a folder, right after it was opened too.
            for (n, wait) in [1.0, 0].enumerated() { button(from: "Physics").tap(); Thread.sleep(forTimeInterval: wait); line((x(0.2), 0.7), (x(0.9), 0.7), n == 0 ? .slow : .fast); shot("\(name)-back-\(n)", wait: 1.2); if !button(from: "Book 1").exists { note("\(name) \(n): still in the folder"); if n == 0 { XCTFail("\(name): the swipe back doesn't leave the folder") }; again(more) } }
            // Two fingers, one later; and while the files move.
            touch([[(x(0.3), 0.7), (x(0.8), 0.7)], [(x(0.4), 0.5), (x(0.5), 0.5)]], late: 0.3); shot(name + "-two-fingers", wait: 1); app.swipeUp(velocity: .fast); line((x(0.3), 0.7), (x(0.8), 0.7), .fast); shot(name + "-scrolling", wait: 1); here("swipes on the home screen"); again(more); button(from: "Book 2").tap(); XCTAssertTrue(any("home").waitForExistence(timeout: 6), "\(name): after all that a notebook doesn't open")
        }
    }
    func testNewCircle() {
        begin("sk-ant-demo"); make("Notebook", "Ring"); word(0.35, 0.4, 0.15); word(0.35, 0.5, 0.15); Thread.sleep(forTimeInterval: 1)
        func ring(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) { touch([(0...36).map { let a = Double($0) / 36 * 2 * .pi - .pi / 2; return (x + rx * cos(a), y + ry * sin(a)) }], seconds: 1.2) }
        func way(_ name: String, _ tap: (Double, Double)) {
            note("ring, tapped \(name)"); ring(0.42, 0.4, 0.14, 0.035); let drawn = book("Ring")?.bytes ?? 0; at(tap.0, tap.1).tap(); Thread.sleep(forTimeInterval: 0.6); shot("tapped-" + name, wait: 0.6); note("\(name): buttons \(app.buttons.allElementsBoundByIndex.map(\.label).suffix(8)), ink \(drawn) then \(book("Ring")?.bytes ?? 0)")
            line((0.42, 0.4), (0.62, 0.6), .slow); shot("carried-" + name, wait: 1.2); at(0.5, 0.88).tap(); shot("put-down-" + name, wait: 1); again(); open("Ring"); any("tool-pen").tap(); Thread.sleep(forTimeInterval: 1); for _ in 0..<1 { tap2() }
        }
        /// A new page for the next one.
        func tap2() { self.tap("Page"); self.tap("Add after"); Thread.sleep(forTimeInterval: 1); word(0.35, 0.4, 0.15); word(0.35, 0.5, 0.15); Thread.sleep(forTimeInterval: 1) }
        way("on the line", (0.42, 0.366)); way("inside", (0.42, 0.4)); way("beside the words", (0.33, 0.4))
        // On an empty page nothing is circled, and the tap leaves a dot or nothing.
        ring(0.5, 0.75, 0.12, 0.04); at(0.5, 0.71).tap(); shot("empty", wait: 1.2)
        // Held.
        ring(0.42, 0.5, 0.14, 0.035); at(0.42, 0.466).press(forDuration: 1, thenDragTo: at(0.6, 0.7)); shot("held", wait: 1.5); here("circles")
        again(["-import", "/tmp/night/files/Lecture 5.pptx"]); choose(); for _ in 0..<60 where book("Lecture 5") == nil { Thread.sleep(forTimeInterval: 1) }; Thread.sleep(forTimeInterval: 2); if !any("home").exists { open("Lecture 5") }; ring(0.4, 0.53, 0.25, 0.05); at(0.4, 0.48).tap(); shot("on-a-slide", wait: 1.5); here("a circle on a slide")
    }

    // MARK: Files that come in, where notebooks are kept, your AI

    /// The window that asks where a file goes.
    func choose(_ place: String? = nil) {
        let save = app.buttons["Save"].firstMatch; guard save.waitForExistence(timeout: 8) else { return note("nobody asks where the file goes") }
        if let place { tap(place) }; save.tap(); Thread.sleep(forTimeInterval: 2)
    }
    func testNewImportChoices() {
        let file = "/tmp/night/files/Homework 3.pdf"
        begin("sk-ant-demo"); make("Folder", "Physics"); open("Physics"); make("Folder in here", "Waves"); again(); make("Notebook", "Lecture"); word(0.2, 0.3, 0.4); home(); let pages = book("Lecture")?.pages.count ?? 0
        again(["-asks", file]); shot("asks", wait: 1); note("choices: \(buttons)"); let name = app.textFields.firstMatch; if name.exists { name.tap(); app.buttons["Clear the name"].firstMatch.tap(); name.typeText("עבודה 3"); shot("named") }; choose("Physics"); shot("in-physics", wait: 1); XCTAssertNotNil(book("עבודה 3"), "it isn't there under its new name: \(books.map(\.name))"); XCTAssertEqual(book("עבודה 3")?.pages.count, 3)
        again(["-asks", "/tmp/night/files/Second.pdf"]); shot("asks-again", wait: 1); if let add = app.buttons.allElementsBoundByIndex.first(where: { $0.label.hasPrefix("Add to ") }) { XCTAssertTrue(add.label.contains("עבודה 3"), "not the last notebook: \(add.label)"); add.tap() } else { XCTFail("nothing to add it to") }; choose(); shot("added", wait: 1); XCTAssertEqual(book("Lecture")?.pages.count, pages); let second = PDFDocument(url: URL(fileURLWithPath: "/tmp/night/files/Second.pdf"))?.pageCount ?? 0; note("Second.pdf has \(second)"); XCTAssertEqual(book("עבודה 3")?.pages.count, 3 + second, "its pages don't come into the notebook")
        again(["-asks", "/tmp/night/files/שיעור 3.pdf"]); shot("asks-third", wait: 1); choose("Let Claude decide"); shot("claude-decides", wait: 5); note("then: \(books.map { "\($0.name): \($0.pages.count)" })"); XCTAssertEqual(books.count, 3, "the third file isn't there")
        again(["-asks", "/tmp/night/files/Second.pdf"]); Thread.sleep(forTimeInterval: 2); if app.buttons["Close"].firstMatch.exists { tap("Close") } else { clear() }; shot("not-taken", wait: 1); XCTAssertEqual(books.count, 3, "it came in although nobody saved it"); again(); XCTAssertFalse(app.buttons["Save"].firstMatch.waitForExistence(timeout: 3), "it asks again after the next start"); here("choices for a file")
    }
    func testNewKeeping() {
        begin(); make("Folder", "Physics"); if any("home").exists { home() }; for n in 1...3 { make("Notebook", "Book \(n)"); word(0.2, 0.3, 0.4); home() }; Thread.sleep(forTimeInterval: 2); let before = books.map { "\($0.name) \($0.bytes)" }.sorted()
        for (n, place) in ["Only on this device", "iCloud", "Only on this device", "iCloud"].enumerated() {
            settings("Your notebooks"); shot("\(n)-places"); if n == 0 { note("places: \(buttons)") }
            let row = app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", place == "iCloud" ? "iCloud" : "this device", place == "iCloud" ? "iCloud" : "this iPad")).firstMatch
            guard row.waitForExistence(timeout: 4) else { shot("no-\(place)"); XCTFail("no row for \(place): \(buttons)"); return }
            row.tap(); Thread.sleep(forTimeInterval: 0.8); shot("\(n)-asked"); let sure = app.buttons.matching(NSPredicate(format: "label == 'Only on this device'")).allElementsBoundByIndex.last; if place != "iCloud", app.alerts.firstMatch.exists || app.sheets.firstMatch.exists { (app.alerts.buttons["Only on this device"].firstMatch.exists ? app.alerts.buttons["Only on this device"].firstMatch : sure)?.tap() }
            shot("\(n)-chosen", wait: 1.5); again(); Thread.sleep(forTimeInterval: 2); XCTAssertEqual(books.map { "\($0.name) \($0.bytes)" }.sorted(), before, "after “\(place)” the notebooks aren't what they were"); shot("\(n)-home")
        }
        // Our cloud and Drive: seen, but nobody signs in.
        settings("Your notebooks"); for place in ["Open Write", "Google"] { let row = app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", place)).firstMatch; if row.exists { row.tap(); shot("place-" + place.filter(\.isLetter), wait: 1.5); board.buttons["Cancel"].firstMatch.exists ? board.buttons["Cancel"].firstMatch.tap() : clear() } }; again(); XCTAssertEqual(books.count, 3); here("where notebooks are kept")
    }
    func testNewYourAI() {
        for (name, more) in [("english", [String]()), ("german", ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]), ("hebrew", ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]), ("dark", ["-look", "dark"])] {
            begin(nil, more); let gear = app.buttons.matching(NSPredicate(format: "label IN {'Settings', 'Einstellungen', 'הגדרות'}")).firstMatch; guard gear.waitForExistence(timeout: 6) else { shot(name + "-no-settings"); XCTFail("no settings, \(name)"); continue }
            gear.tap(); shot(name + "-settings", wait: 1); app.collectionViews.buttons.element(boundBy: 1).exists ? note("\(name): \(app.collectionViews.buttons.allElementsBoundByIndex.prefix(14).map(\.label))") : ()
            let row = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your AI' OR label BEGINSWITH 'Deine KI' OR label BEGINSWITH 'ה-AI של' OR label CONTAINS 'AI' OR label CONTAINS 'KI'")).firstMatch; guard row.waitForExistence(timeout: 4) else { shot(name + "-no-ai"); XCTFail("no row for the AI, \(name)"); continue }
            row.tap(); shot(name + "-your-ai", wait: 1); any("ai.notebook").tap(); shot(name + "-keys", wait: 1.2); app.swipeUp(); shot(name + "-keys-below"); app.swipeUp(); app.navigationBars.buttons.firstMatch.tap(); Thread.sleep(forTimeInterval: 1); any("ai.app").tap(); shot(name + "-claude-app", wait: 1.2)
            let on = app.switches.firstMatch; if on.waitForExistence(timeout: 3) { on.coordinate(withNormalizedOffset: CGVector(dx: name == "hebrew" ? 0.07 : 0.93, dy: 0.5)).tap(); XCTAssertTrue(any("remote.code").waitForExistence(timeout: 6), "\(name): no code to connect Claude with"); shot(name + "-claude-on", wait: 1); drive("do=linked&to=1"); shot(name + "-claude-linked", wait: 1); drive("do=linked&to=0"); on.coordinate(withNormalizedOffset: CGVector(dx: name == "hebrew" ? 0.07 : 0.93, dy: 0.5)).tap(); shot(name + "-claude-off", wait: 1) } else { XCTFail("\(name): no switch for Claude") }; here("your AI, \(name)")
        }
        // A key of each company.
        begin(); make("Notebook", "Keys"); home()
        for (company, key) in [("Claude", "sk-ant-demo"), ("ChatGPT", "sk-proj-demo"), ("DeepSeek", "sk-demo"), ("Kimi", "sk-demo"), ("Gemini", "AIza-demo"), ("ChatGPT", "sk-proj-wrong")] {
            settings("Your AI"); any("ai.notebook").tap(); let field = app.secureTextFields["key"]; for _ in 0..<4 where !(field.exists && field.isHittable) { app.swipeUp(velocity: .slow) }; guard field.exists else { shot("no-field-" + company); XCTFail("nowhere to put the key of \(company)"); again(); continue }
            field.tap(); field.typeText(key); shot("typed-\(company)")
            if key == "sk-demo" { let from = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'This key is from'")).firstMatch; if from.waitForExistence(timeout: 3) { from.tap(); Thread.sleep(forTimeInterval: 0.6); shot("whose-" + company); tap(company) } else { XCTFail("it doesn't ask whose key it is") } }
            tap("Save"); shot("terms-" + company, wait: 1); let yes = app.alerts.buttons.matching(NSPredicate(format: "label != 'Not now'")).firstMatch; note("\(company) asks: \(app.alerts.firstMatch.label), \(yes.label)"); if yes.exists { yes.tap() }; shot("saved-" + company + (key.hasSuffix("wrong") ? "-wrong" : ""), wait: 2.5); XCTAssertEqual(app.alerts.firstMatch.exists, key.hasSuffix("wrong"), "\(company): \(app.alerts.firstMatch.label)"); again()
        }
        here("keys")
    }
    /// Every company's AI does what it is asked for with the app's tools.
    func testNewCompanies() {
        for key in ["chatgpt:sk-proj-demo", "deepseek:sk-demo", "kimi:sk-demo", "gemini:AIza-demo"] {
            let who = String(key.split(separator: ":")[0]); begin(key); make("Notebook", "Waves"); word(0.2, 0.3, 0.4); shot(who + "-notebook"); ask("What is x?"); shot(who + "-answer", wait: 2); if who != "gemini" { XCTAssertTrue(says("made-up AI", 5), "no answer from \(who)"); home(); errand("Rename Waves to Optics"); shot(who + "-renamed"); XCTAssertNotNil(book("Optics"), "\(who) can't use the app") }; here(who)
        }
        for key in ["chatgpt:sk-proj-wrong", "deepseek:sk-wrong", "kimi:sk-wrong"] { let who = String(key.split(separator: ":")[0]); begin(key); make("Notebook", "Waves"); ask("What is x?"); shot(who + "-wrong-key"); XCTAssertTrue(says("didn't accept", 4), "\(who): nobody says that the key is wrong") }
    }

    // MARK: Homework from the made-up university

    func testNewHomework() {
        drive("do=campus&valid=1&down=0&many=0&slow=0&graded=0&slides=0"); begin("sk-ant-demo", ["-moodle", "00c0ffee00c0ffee00c0ffee00c0ffee"]); XCTAssertTrue(says("Homework", 12), "no homework on the main page"); shot("list", wait: 1.5); note("home: \(buttons)")
        let all = app.buttons["Show all"].firstMatch; if all.exists { all.tap(); shot("all", wait: 1) }; app.swipeUp(); shot("all-below"); again()
        func row(_ name: String) -> XCUIElement { let one = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT label BEGINSWITH %@", name, name)).firstMatch; return one.exists ? one : app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch }
        func bring(_ name: String, _ wait: Double = 4) { let all = app.buttons["Show all"].firstMatch; if all.waitForExistence(timeout: 5) { all.tap(); Thread.sleep(forTimeInterval: 0.8) }; let one = row(name); for _ in 0..<5 where !(one.exists && one.isHittable) { app.swipeUp(velocity: .slow) }; guard one.exists else { shot("no-" + name.filter(\.isLetter)); return XCTFail("no homework “\(name)”: \(buttons)") }; one.tap(); if !fromTheWindow() { shot("no-window-" + name.filter(\.isLetter)); XCTFail("no window for “\(name)”: \(buttons)") }; Thread.sleep(forTimeInterval: wait) }
        bring("Homework 5"); shot("hw5", wait: 1); XCTAssertTrue(any("home").exists, "a tap doesn't open the homework"); note("after hw5: \(books.map { "\($0.name): \($0.pages.count)" })"); word(0.3, 0.5, 0.3); Thread.sleep(forTimeInterval: 1.5); let count = books.count, bytes = books.map(\.bytes).max() ?? 0; XCTAssertGreaterThan(bytes, 0)
        again(); bring("Homework 5"); shot("hw5-again"); XCTAssertEqual(books.count, count, "a second tap makes a second notebook"); XCTAssertEqual(books.map(\.bytes).max(), bytes)
        again(); bring("Homework 6", 3); shot("which-files"); if app.buttons["Open"].firstMatch.exists { tap("Open"); shot("hw6", wait: 3) } else { XCTFail("it doesn't ask which files belong to Homework 6") }
        for (name, what) in [("Jupyter", "jupyter"), ("Broken", "broken"), ("One missing", "one-missing"), ("Not really Jupyter", "odd"), ("Empty file", "empty-file"), ("Not a PDF", "liar"), ("תרגיל 3", "words-only"), ("עבודת בית", "long-hebrew")] {
            again(); let before = books.count; bring(name, 5); shot(what); note("\(name): \(books.count - before) new, alert “\(app.alerts.firstMatch.exists ? app.alerts.firstMatch.label + " " + app.alerts.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " / ") : "none")”"); if app.buttons["Open as notebook"].firstMatch.exists { note("\(name): the window says “\(app.popovers.firstMatch.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " / "))”") }; if app.alerts.buttons["OK"].firstMatch.exists { app.alerts.buttons["OK"].firstMatch.tap(); shot(what + "-then", wait: 1.5) }; if what == "jupyter" { line((0.8, 0.5), (0.2, 0.5)); shot("jupyter-2", wait: 1) }; here(name)
        }
        again(); shot("home-after", wait: 2); note("in the end: \(books.map { "\($0.name): \($0.pages.count)" })")
    }
    /// Leaves of a calendar, dragged into another order that stays.
    func testNewHomeworkOrder() {
        drive("do=campus&valid=1&down=0&many=0&slow=0&graded=0&slides=0"); begin("sk-ant-demo", ["-moodle", "00c0ffee00c0ffee00c0ffee00c0ffee"]); XCTAssertTrue(says("Homework", 12)); make("Notebook", "Waves"); home(); shot("start", wait: 1.5)
        func leaf(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch }
        func order() -> [String] { ["Homework 5", "עבודת בית", "תרגיל 3", "Homework 6"].filter { leaf($0).exists }.sorted { let a = leaf($0).frame, b = leaf($1).frame; return (a.minY, a.minX) < (b.minY, b.minX) } }
        let before = order(); note("order: \(before), \(before.map { leaf($0).frame })"); guard let first = before.first, let last = before.last, before.count > 2 else { shot("too-few"); return XCTFail("only \(before)") }
        for hold in [0.35, 0.55, 0.8] where order() == before { leaf(last).coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: hold, thenDragTo: leaf(first).coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.8); Thread.sleep(forTimeInterval: 1.5); note("held \(hold) s: \(order())"); if app.buttons["Hide"].firstMatch.exists { shot("menu-\(hold)"); at(0.5, 0.95).tap(); Thread.sleep(forTimeInterval: 1) } }; Thread.sleep(forTimeInterval: 1.5); shot("dragged"); let after = order(); note("dragged: \(after)"); XCTAssertNotEqual(after, before, "dragging changes nothing"); again(); Thread.sleep(forTimeInterval: 2); XCTAssertEqual(order(), after, "the order is gone after a restart"); shot("restarted")
        leaf(first).press(forDuration: 1.3); shot("held", wait: 1); if app.buttons["Sort by deadline"].firstMatch.exists { tap("Sort by deadline"); Thread.sleep(forTimeInterval: 1); XCTAssertEqual(order(), before) } else { XCTFail("no way back to the order by deadline"); at(0.5, 0.95).tap() }
        leaf(first).press(forDuration: 1.3); tap("Hide"); Thread.sleep(forTimeInterval: 1); if app.buttons["Hide"].firstMatch.exists { note("the first tap on Hide did nothing"); shot("hide-again"); app.buttons["Hide"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }; shot("hidden", wait: 1); XCTAssertFalse(leaf(first).exists, "it isn't hidden"); settings("Moodle"); tap("Show hidden homework"); again(); XCTAssertTrue(leaf(first).waitForExistence(timeout: 8), "it doesn't come back")
        // Onto a notebook and away: nothing is lost.
        leaf(first).press(forDuration: 1, thenDragTo: button(from: "Waves")); shot("on-a-notebook", wait: 1); XCTAssertTrue(leaf(first).exists); line((0.3, 0.7), (0.8, 0.7)); shot("with-the-menu", wait: 1); XCUIDevice.shared.orientation = .landscapeLeft; shot("lying", wait: 1.5); again(["-look", "dark"]); shot("dark", wait: 2); again(["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]); shot("hebrew", wait: 2); here("the order of the homework")
    }
    /// The university is slow, away, or doesn't take the sign-in any more. And the app is closed in the middle.
    func testNewHomeworkInTrouble() {
        drive("do=campus&valid=1&down=0&many=1&slow=0&graded=0&slides=0"); begin("sk-ant-demo", ["-moodle", "00c0ffee00c0ffee00c0ffee00c0ffee"]); XCTAssertTrue(says("Homework", 12)); let all = app.buttons["Show all"].firstMatch; if all.exists { all.tap() }; shot("many", wait: 1.5); for _ in 0..<4 { app.swipeUp() }; shot("many-below"); here("fifty of them")
        drive("do=campus&slow=2"); again(); make("Notebook", "Meanwhile"); word(0.2, 0.3, 0.5); word(0.2, 0.4, 0.5); Thread.sleep(forTimeInterval: 2); shot("writing-while-it-looks"); XCTAssertGreaterThan(book("Meanwhile")?.bytes ?? 0, 100); home()
        let one = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Homework 5'")).firstMatch; if one.waitForExistence(timeout: 20) { one.tap(); fromTheWindow(); Thread.sleep(forTimeInterval: 1); shot("being-brought", wait: 0); let books = self.books.count; app.terminate(); again(); shot("closed-in-the-middle", wait: 1); note("\(books) before, \(self.books.count) after closing in the middle"); drive("do=campus&slow=0"); Thread.sleep(forTimeInterval: 3); if one.waitForExistence(timeout: 15) { one.tap(); fromTheWindow(); shot("then-it-comes", wait: 4); XCTAssertTrue(any("home").exists) } } else { XCTFail("no homework while the university is slow") }
        drive("do=campus&slow=0&down=1"); again(); shot("down", wait: 3); here("the university is away"); home2(); settings("Moodle"); shot("settings-down", wait: 1); again()
        drive("do=campus&down=0&valid=0"); again(); shot("ended", wait: 4); settings("Moodle"); shot("settings-ended", wait: 1); let out = app.buttons["Sign out"].firstMatch; if out.waitForExistence(timeout: 3) { out.tap(); shot("signed-out", wait: 1) }; again(); shot("home-signed-out", wait: 2); XCTAssertFalse(app.staticTexts["Homework"].firstMatch.exists, "the homework is still there after signing out"); XCTAssertNotNil(book("Meanwhile")); drive("do=campus&valid=1&down=0&many=0&slow=0&graded=0&slides=0"); here("homework in trouble")
    }
    /// Since build 236 a tap on a homework opens a small window, and only its button brings something.
    @discardableResult func fromTheWindow() -> Bool {
        for name in ["Open as notebook", "Open notebook"] { let one = app.buttons[name].firstMatch; if one.waitForExistence(timeout: name == "Open as notebook" ? 3 : 1) { one.tap(); return true } }
        return false
    }
    private func home2() { if any("home").exists { home() } }
    func testNewHomeworkByAsking() {
        drive("do=campus&valid=1&down=0&many=0&slow=0&graded=0&slides=0"); begin("sk-ant-demo", ["-moodle", "00c0ffee00c0ffee00c0ffee00c0ffee"]); XCTAssertTrue(says("Homework", 12)); errand("What homework do I have?", 5); shot("told"); XCTAssertTrue(says("You have homework open", 4), "it can't look into the courses"); again(); errand("Get homework 11", 6); shot("brought"); note("brought: \(books.map(\.name))"); XCTAssertGreaterThan(books.count, 0, "it can't bring a homework"); undo(); shot("taken-back"); here("homework by asking")
    }

    // MARK: Documents that the AI types

    func testNewDocuments() {
        begin("sk-ant-demo", ["-AppleLocale", "en_US"]); make("Notebook", "Waves"); word(0.2, 0.3, 0.4); home(); errand("Write a summary", 14); shot("written"); note("files: \(file("Summary"))"); let open = app.buttons.matching(NSPredicate(format: "label == 'Open'")).allElementsBoundByIndex.last; XCTAssertNotNil(open, "nothing to open")
        open?.tap(); shot("title", wait: 3); func turn() { touch([[(0.8, 0.5), (0.2, 0.5)], [(0.8, 0.58), (0.2, 0.58)]], seconds: 0.2) }; turn(); shot("page", wait: 1.2); word(0.3, 0.6, 0.3); turn(); shot("page-2", wait: 1.2); here("a document of the AI"); again(); shot("home", wait: 1)
        again(["-look", "dark"]); errand("Write a summary", 14); shot("dark"); undo(); shot("undone"); again(); self.open("Waves"); ask("Type up Waves", 12); shot("typed-up"); home(); shot("home-typed", wait: 1); here("typed documents")
    }

    /// Away for a moment while the AI types, and the line breaks: it is asked once more by itself. And a long document in Hebrew with a table.
    func testNewBackAgain() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); word(0.2, 0.3, 0.4); home()
        any("talk").tap(); let line = any("talk-type"); XCTAssertTrue(line.waitForExistence(timeout: 5)); drive("do=cut"); line.tap(); line.typeText("Write a summary"); any("talk-send").tap(); Thread.sleep(forTimeInterval: 1); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 14); app.activate(); shot("back", wait: 1); for _ in 0..<40 where file("Summary").isEmpty { Thread.sleep(forTimeInterval: 1) }; shot("then", wait: 2); note("after coming back: \(file("Summary"))"); XCTAssertFalse(file("Summary").isEmpty, "what the AI was typing is lost after a look at another app"); here("away while it types")
        // Without having been away, a broken line is said.
        again(); drive("do=cut"); any("talk").tap(); line.tap(); line.typeText("Pin Waves"); any("talk-send").tap(); shot("broken", wait: 9); here("a broken line")
    }

    // MARK: How it looks at the top edge

    func testNewTopEdge() {
        for (name, more) in [("light", ["-look", "light"]), ("dark", ["-look", "dark"])] {
            begin("sk-ant-demo", more); make("Notebook", "White"); word(0.2, 0.3, 0.4); shot(name + "-white", wait: 1); home(); make("Notebook", "Second"); shot(name + "-tabs", wait: 1)
            for layout in ["floating", "one_bar"] { home(); appearance(); let card = any("layout-" + layout); for _ in 0..<6 where !(card.exists && card.isHittable) { app.swipeUp(velocity: .slow) }; if card.exists { card.tap(); Thread.sleep(forTimeInterval: 0.8) }; clear(); open("White"); shot("\(name)-\(layout)", wait: 1); pinch(0.5, 0.5, from: 0.05, to: 0.25); shot("\(name)-\(layout)-near", wait: 1) }
            home()
        }
        here("the top edge")
    }

    /// A page of the settings and back, with a keyboard: there Apple's own code closed the app. Which pages, how often, and
    /// whether something has to be typed before.
    func testBackWithAKeyboard() {
        executionTimeAllowance = 4200; var sums: [String] = [], all = 0
        func alive() -> Bool { Thread.sleep(forTimeInterval: 1.5); return (try? app.snapshot()) != nil }
        for (way, typed) in [("typed", true), ("nothing typed", false)] {
            begin("sk-ant-demo"); if typed { make("Notebook", "Two"); home() }
            for name in ["Your AI", "AI, ", "Handwriting", "Your notebooks", "Moodle", "Move from", "What's new"] {
                var closed = 0, tries = 0
                for _ in 0..<(typed ? 5 : 3) {
                    if typed { again(); make("Notebook", "N"); home() } else { again() }
                    settings(); guard let size = (try? app.snapshot())?.frame.size else { continue }
                    let row = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch; for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow) }; guard row.exists else { note("no \(name)"); break }
                    row.tap(); Thread.sleep(forTimeInterval: 1.2); let back = app.navigationBars.buttons.firstMatch; guard back.exists else { continue }; let to = (Double(back.frame.midX / size.width), Double(back.frame.midY / size.height))
                    tries += 1; at(to.0, to.1).tap(); if !alive() { closed += 1; continue }
                    // And the same once more.
                    if row.exists, row.isHittable { tries += 1; row.tap(); Thread.sleep(forTimeInterval: 1.2); at(to.0, to.1).tap(); if !alive() { closed += 1 } }
                }
                sums.append("\(way), \(name): closed \(closed) of \(tries)"); note(sums.last!); all += closed
            }
        }
        XCTAssertEqual(all, 0, sums.joined(separator: "; "))
    }
    /// Every field that lies in a form takes letters, by a tap and by the Tab key of a keyboard.
    func testFieldsInForms() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); word(0.3, 0.3); home()
        func has(_ name: String, _ text: String) { let one = any(name); let value = (one.value as? String) ?? ""; note("\(name): “\(value)”"); XCTAssertTrue(value.contains(text), "\(name) doesn't take letters: “\(value)”") }
        hold("Waves"); tap("Typed, in LaTeX"); shot("form", wait: 1.5)
        for (name, text) in [("wishes", "short"), ("title", "My title"), ("lines", "Dana"), ("file", "sheet")] {
            let one = any(name); for _ in 0..<5 where !(one.exists && one.isHittable) { app.swipeUp(velocity: .slow) }; guard one.exists else { XCTFail("no field \(name)"); continue }
            one.tap(); Thread.sleep(forTimeInterval: 0.6); app.typeText(text); has(name, text)
        }
        shot("filled", wait: 1); app.swipeDown(velocity: .slow); let title = any("title"); if title.exists, title.isHittable { title.tap(); app.typeKey(.tab, modifierFlags: []); Thread.sleep(forTimeInterval: 0.5); app.typeText("Z"); note("after Tab from the title: title “\(any("title").value ?? "")”, lines “\(any("lines").value ?? "")”") }; shot("tabbed"); tap("Cancel"); Thread.sleep(forTimeInterval: 1); here("fields in a form")
        // A list of its own, after something was typed: "Move to…", and away again.
        hold("Waves"); tap("Rename"); Thread.sleep(forTimeInterval: 1); app.typeText("2\n"); Thread.sleep(forTimeInterval: 1); let name = books.first?.name ?? ""; note("renamed: \(name)"); again(); make("Notebook", "N"); home()
        for _ in 0..<3 { hold("N"); tap("Move to…"); shot("move", wait: 1); tap("Cancel"); Thread.sleep(forTimeInterval: 1.5); XCTAssertNotNil(try? app.snapshot(), "the app closed after Move to…") }
    }
    /// With Full Keyboard Access: which rows of the settings the keys reach.
    func testFullKeyboardAccess() {
        let system = XCUIApplication(bundleIdentifier: "com.apple.Preferences"); system.launch(); Thread.sleep(forTimeInterval: 2)
        func go(_ name: String) -> Bool { let one = system.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch; for _ in 0..<8 where !(one.exists && one.isHittable) { system.swipeUp(velocity: .slow) }; guard one.exists else { note("the system has no “\(name)”"); return false }; one.tap(); Thread.sleep(forTimeInterval: 1.5); return true }
        var on = false; defer { system.activate(); if on { let knob = system.switches.firstMatch; if knob.exists, knob.value as? String == "1" { knob.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() } } }
        guard go("Accessibility"), go("Keyboards & Typing") || go("Keyboards"), go("Full Keyboard Access") else { shot("system"); return note("full keyboard access can't be switched on here") }
        let knob = system.switches.firstMatch; if knob.value as? String == "0" { knob.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }; Thread.sleep(forTimeInterval: 1); on = true; shot("switched-on"); note("full keyboard access: \(knob.value ?? "")")
        begin("sk-ant-demo"); settings(); shot("settings", wait: 1)
        for n in 1...4 { app.typeKey(.tab, modifierFlags: []); shot("tab-\(n)", wait: 0.5) }
        for n in 1...4 { app.typeKey(.downArrow, modifierFlags: []); shot("down-\(n)", wait: 0.5) }
        app.typeKey(" ", modifierFlags: []); shot("space", wait: 1.5); here("full keyboard access")
    }
    /// Only for the branch night-probe: ways around that fault, one after the other.
    func testProbeBack() { probe([0, 1, 2, 3, 4], 4) }
    func testProbeBackTwo() { probe([2], 14) }
    func testProbeBackThree() { probe([3, 0], 14) }
    func testProbeInTurn() { probe([0, 3, 0, 3], 6, 6) }
    private func probe(_ ways: [Int], _ starts: Int, _ without: Int = 4) {
        executionTimeAllowance = 2400
        func alive() -> Bool { Thread.sleep(forTimeInterval: 1.5); return (try? app.snapshot()) != nil }
        for way in ways {
            begin("sk-ant-demo", ["-around", "\(way)"]); var closed = 0, tries = 0
            for n in 0..<(way == 0 ? without : starts) {
                let name = ["Your AI", "Handwriting", "Your notebooks"][n % 3]
                again(["-around", "\(way)"]); make("Notebook", "N"); home(); settings(); guard let size = (try? app.snapshot())?.frame.size else { continue }
                for _ in 0..<3 {
                    let row = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch; guard row.waitForExistence(timeout: 3) else { note("way \(way): no row"); break }
                    row.tap(); Thread.sleep(forTimeInterval: 1.2); let back = app.navigationBars.buttons.firstMatch; guard back.exists else { continue }; let to = (Double(back.frame.midX / size.width), Double(back.frame.midY / size.height))
                    tries += 1; at(to.0, to.1).tap(); if !alive() { closed += 1; break }
                }
            }
            note("way \(way): closed \(closed) of \(tries)")
        }
    }
    /// The left menu by a slow finger that comes down on a notebook or a folder: the iPad could lift it for dragging instead.
    func testSlowPulls() {
        begin(); make("Folder", "Physics"); if any("home").exists { home() }; for n in 1...4 { make("Notebook", "Book \(n)"); home() }; again(); let size = app.windows.firstMatch.frame.size
        var not = 0, all = 0
        for speed in [300.0, 200] {
            for n in 0..<20 {
                let tiles = ["Book 1", "Book 2", "Book 3", "Physics"].map { button(from: $0).frame }.filter { $0.minY > 100 && $0.maxY < size.height - 90 }; guard let tile = tiles.randomElement() else { continue }
                let before = button(from: "Physics").frame.minX, open = app.buttons["Close the menu"].firstMatch.exists, far = Double(open ? -240 : 240) / size.width, x = Double(tile.midX / size.width), y = Double(tile.midY / size.height)
                touch([[(x, y), (min(max(x + far, 0.01), 0.99), y)]], seconds: 240 / speed); Thread.sleep(forTimeInterval: 1.2); let after = button(from: "Physics").frame.minX, went = abs(after - before) > 20; all += 1
                if !went { not += 1; note("\(Int(speed)) points a second, \(open ? "closing" : "opening") from \(Int(tile.midX)): didn't follow"); shot("not-\(not)") }; if !any("add").exists && !app.buttons["Add"].firstMatch.exists { again() }
            }
        }
        note("slow pulls: \(not) of \(all) not followed"); XCTAssertEqual(not, 0)
    }

    // MARK: The first days of 2027: comments, the window of a homework, slides, the AI on the page, heavy files

    private static let campus = ["-moodle", "00c0ffee00c0ffee00c0ffee00c0ffee"]
    /// What lies on the pages of a notebook, as it is saved.
    private func laid(_ name: String) -> [[String: Any]] {
        Thread.sleep(forTimeInterval: 1.6)
        guard let root = documents?.appending(path: "Notebooks") else { return [] }
        for folder in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            guard let data = try? Data(contentsOf: folder.appending(path: "notebook.json")), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], json["name"] as? String == name else { continue }
            return (json["things"] as? [String: [[String: Any]]] ?? [:]).values.flatMap { $0 }
        }
        return []
    }
    private func box(_ thing: [String: Any]) -> CGRect {
        let all = (thing["box"] as? [[Any]] ?? []).flatMap { $0 }.compactMap { ($0 as? NSNumber)?.doubleValue }
        return all.count == 4 ? CGRect(x: all[0], y: all[1], width: all[2], height: all[3]) : .zero
    }
    private var pins: [XCUIElement] { app.descendants(matching: .any).matching(identifier: "comment").allElementsBoundByIndex }
    private func pin(_ words: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'comment' AND label CONTAINS %@", words)).firstMatch }
    private func share(_ one: XCUIElement) -> (Double, Double) { let f = one.frame, all = app.windows.firstMatch.frame; return (Double((f.midX - all.minX) / all.width), Double((f.midY - all.minY) / all.height)) }

    func testNewComments() {
        begin("sk-ant-demo"); errand("Put the comment in the bar"); again(); make("Notebook", "Waves"); word(0.2, 0.3, 0.4); tap("Comment"); shot("tool")
        at(0.5, 0.5).tap(); shot("new", wait: 1); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4), "no keyboard for a new comment"); app.typeText("Check this sign"); shot("typed"); tap("Done"); Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(pins.count, 1, "the comment isn't there"); XCTAssertEqual(laid("Waves").count, 1); XCTAssertEqual(laid("Waves").first?["words"] as? String, "Check this sign"); shot("one")
        tap("Pen"); let first = pin("Check"); first.tap(); shot("open-with-the-pen", wait: 1); XCTAssertTrue(app.buttons["Delete"].firstMatch.waitForExistence(timeout: 3), "a tap with the pen doesn't open it"); tap("Close"); Thread.sleep(forTimeInterval: 0.8)
        first.tap(); Thread.sleep(forTimeInterval: 1); let line = app.textViews.matching(NSPredicate(format: "value CONTAINS 'Check'")).firstMatch, field = line.exists ? line : app.textFields.matching(NSPredicate(format: "value CONTAINS 'Check'")).firstMatch
        if field.exists { field.tap(); app.typeText(" again"); at(0.1, 0.6).tap(); Thread.sleep(forTimeInterval: 1); note("after more words: \(laid("Waves").map { $0["words"] ?? "" })"); XCTAssertTrue((laid("Waves").first?["words"] as? String ?? "").contains("again"), "more words, and a tap beside the card: they are gone"); shot("beside") } else { shot("no-field"); XCTFail("nothing to write in") }
        XCTAssertEqual(book("Waves")?.inks, 1); let bytes = book("Waves")?.bytes; tap("Comment"); let from = share(pin("Check")); line2(from, (from.0 - 0.2, from.1 + 0.15)); shot("carried"); let to = share(pin("Check")); note("carried from \(from) to \(to)"); XCTAssertLessThan(to.0, from.0 - 0.1, "it can't be carried"); tap("Undo"); Thread.sleep(forTimeInterval: 1); XCTAssertEqual(share(pin("Check")).0, from.0, accuracy: 0.02, "undo doesn't bring it back to its place")
        // Without words, and near the edges.
        at(0.3, 0.7).tap(); Thread.sleep(forTimeInterval: 1); tap("Done"); XCTAssertEqual(laid("Waves").count, 1, "a comment without words stays")
        for (n, at) in [(0.96, 0.16), (0.04, 0.9), (0.96, 0.93), (0.5, 0.94)].enumerated() { self.at(at.0, at.1).tap(); Thread.sleep(forTimeInterval: 1); guard app.keyboards.firstMatch.exists else { shot("no-card-\(n)"); note("no card at \(at)"); continue }; app.typeText("Edge \(n) " + String(repeating: "many words ", count: 12)); shot("edge-\(n)"); tap("Done"); Thread.sleep(forTimeInterval: 0.8) }
        shot("edges"); let count = laid("Waves").count; note("\(count) comments, \(pins.map(\.frame))")
        pin("Check").tap(); Thread.sleep(forTimeInterval: 0.8); tap("Delete"); Thread.sleep(forTimeInterval: 1); XCTAssertEqual(laid("Waves").count, count - 1, "it can't be taken away"); tap("Undo"); XCTAssertEqual(laid("Waves").count, count, "undo doesn't bring it back")
        // The app goes away while one is being written.
        at(0.35, 0.55).tap(); Thread.sleep(forTimeInterval: 1); app.typeText("In the middle"); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 2); app.terminate(); again(); XCTAssertEqual(laid("Waves").count, count + 1, "what was being written in a comment is lost when the app goes away"); XCTAssertEqual(book("Waves")?.bytes, bytes)
        open("Waves"); shot("again", wait: 1); XCUIDevice.shared.orientation = .landscapeLeft; shot("lying", wait: 1.5); if let one = pins.first(where: { $0.isHittable }) { one.tap() } else { note("no comment in sight on the turned iPad") }; shot("lying-open", wait: 1); at(0.5, 0.3).tap(); XCUIDevice.shared.orientation = .portrait; pinch(0.5, 0.5, from: 0.05, to: 0.25); shot("near", wait: 1); pinch(0.5, 0.5, from: 0.25, to: 0.03); shot("far", wait: 1)
        again(["-look", "dark", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]); button(from: "Waves").tap(); Thread.sleep(forTimeInterval: 1.5); if let one = pins.first { one.tap() }; shot("dark-hebrew", wait: 1); here("comments")
    }
    private func line2(_ a: (Double, Double), _ b: (Double, Double)) { at(a.0, a.1).press(forDuration: 0.1, thenDragTo: at(b.0, b.1), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 1) }

    private func leaf(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch }
    private func all() { let all = app.buttons["Show all"].firstMatch; if all.waitForExistence(timeout: 5) { all.tap(); Thread.sleep(forTimeInterval: 1) } }
    /// A homework, not the notebook of the same name among the last opened ones: before its name stands the date or the grade.
    private func row(_ name: String) -> XCUIElement { let one = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT label BEGINSWITH %@", name, name)).firstMatch; return one.waitForExistence(timeout: 8) ? one : leaf(name) }
    private func window(_ name: String) -> Bool { let one = row(name); guard one.waitForExistence(timeout: 2) else { shot("no-" + name.filter(\.isLetter)); XCTFail("no homework “\(name)”: \(buttons)"); return false }; for _ in 0..<5 where !one.isHittable { app.swipeUp(velocity: .slow) }; one.tap(); Thread.sleep(forTimeInterval: 1.2); return true }

    func testNewHomeworkWindow() {
        drive("do=campus&valid=1&down=0&many=0&slow=0&graded=0&slides=0"); begin("sk-ant-demo", Self.campus); XCTAssertTrue(says("Homework", 12)); Thread.sleep(forTimeInterval: 2)
        guard window("Homework 5") else { return }; shot("open"); XCTAssertTrue(app.buttons["Open as notebook"].firstMatch.exists, "no button in the window"); XCTAssertEqual(books.count, 0, "a tap alone brings something"); at(0.5, 0.95).tap(); Thread.sleep(forTimeInterval: 1); XCTAssertFalse(app.buttons["Open as notebook"].firstMatch.exists, "a tap beside it doesn't close it")
        // While it is on its way.
        drive("do=campus&slow=4"); _ = window("Homework 5"); tap("Open as notebook"); shot("on-its-way", wait: 0.5); at(0.5, 0.95).tap(); shot("closed-meanwhile", wait: 1); Thread.sleep(forTimeInterval: 12); shot("then"); note("closed while it came: \(books.map(\.name)), in a notebook \(any("home").exists)"); drive("do=campus&slow=0"); again()
        let opener = app.buttons.matching(NSPredicate(format: "label == 'Open as notebook' OR label == 'Open notebook'")).firstMatch   // the second once it has come
        // Held: carried away, or let go where it was.
        let two = ["Homework 5", "עבודת בית"].map { row($0) }; if two.allSatisfy({ $0.waitForExistence(timeout: 8) }) { let before = two.map(\.frame.midX); two[0].press(forDuration: 0.5, thenDragTo: two[1], withVelocity: .slow, thenHoldForDuration: 0.6); Thread.sleep(forTimeInterval: 1.2); note("dragged: \(before) then \(two.map(\.frame.midX))"); XCTAssertNotEqual(before, two.map(\.frame.midX), "half a second and away doesn't carry it"); shot("dragged"); XCTAssertFalse(opener.exists, "the window opens after dragging") }
        row("Homework 5").press(forDuration: 0.9); shot("held", wait: 1); if app.buttons["Hide"].firstMatch.exists { at(0.5, 0.95).tap(); Thread.sleep(forTimeInterval: 1) }
        // One short tap, three times, and "Hide" in it: the window closes and the homework is gone.
        for n in 0..<3 { _ = window("Homework 5"); XCTAssertTrue(opener.exists, "the window doesn't open at tap \(n)"); at(0.5, 0.95).tap(); Thread.sleep(forTimeInterval: 0.9); XCTAssertFalse(opener.exists, "the window stays open after tap \(n)") }
        if window("Homework 5"), app.buttons["Hide"].firstMatch.exists { tap("Hide"); let since = Date.now, one = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Homework 5' AND NOT label BEGINSWITH 'Homework 5'")).firstMatch; var closed = 0.0; while one.exists, -since.timeIntervalSinceNow < 8 { if closed == 0, !opener.exists { closed = -since.timeIntervalSinceNow }; Thread.sleep(forTimeInterval: 0.05) }; note("“Hide”: window gone after \(closed) s, homework after \(-since.timeIntervalSinceNow) s"); shot("hidden", wait: 0.5); XCTAssertFalse(opener.exists, "“Hide” leaves the window open"); XCTAssertFalse(one.exists, "“Hide” doesn't hide it"); settings("Moodle"); shot("moodle-settings", wait: 1); for _ in 0..<3 where !app.buttons["Show hidden homework"].firstMatch.exists { app.swipeUp(velocity: .slow) }; tap("Show hidden homework"); again(); XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Homework 5' AND NOT label BEGINSWITH 'Homework 5'")).firstMatch.waitForExistence(timeout: 8), "it doesn't come back") } else { XCTFail("no “Hide” in the window") }
        XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5); all(); for name in ["Jupyter", "תרגיל 3", "Without a date"] { if window(name) { shot("lying-" + name.filter(\.isLetter)); at(0.5, 0.97).tap(); Thread.sleep(forTimeInterval: 0.8) } }; XCUIDevice.shared.orientation = .portrait
        again(["-look", "dark", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]); let one = row("Homework 5"); if one.waitForExistence(timeout: 10) { one.tap(); shot("hebrew", wait: 1.2) } else { XCTFail("no homework in Hebrew") }; here("the window of a homework")
    }

    func testNewFeedback() {
        drive("do=campus&valid=1&down=0&many=0&slow=0&graded=1&slides=0&regrade=0"); begin("sk-ant-demo", Self.campus); XCTAssertTrue(says("Homework", 12)); Thread.sleep(forTimeInterval: 4); all(); shot("list", wait: 1); note("row: \(buttons)"); app.swipeUp(velocity: .slow); shot("list-below"); app.swipeDown(velocity: .slow)
        for (name, what) in [("Homework 2", "perfect"), ("Homework 3", "missed"), ("Essay", "words-only"), ("Homework 0", "old")] {
            guard window(name) else { continue }; shot(what, wait: 2); note("\(name): \(app.staticTexts.allElementsBoundByIndex.suffix(8).map(\.label)) | \(app.buttons.allElementsBoundByIndex.map(\.label).filter { $0.contains("notebook") || $0.contains("comment") || $0.contains("wrong") || $0.contains("Moodle") })"); if name == "Homework 2" { XCTAssertTrue(says("No comments", 4), "100 without a word doesn't say so") }; at(0.5, 0.97).tap(); Thread.sleep(forTimeInterval: 1)
        }
        guard window("Homework 1") else { return }; shot("graded", wait: 1.5); XCTAssertTrue(says("base case is missing", 3)); tap("See what went wrong"); Thread.sleep(forTimeInterval: 14); shot("comments", wait: 1); note("books: \(books.map { "\($0.name): \($0.pages.count) pages, \($0.things) things" }), \(pins.map(\.label))"); XCTAssertTrue(any("home").exists, "it didn't open"); XCTAssertGreaterThan(pins.count, 0, "no comments of the teacher on the page")
        if let one = pins.first { one.tap(); shot("teacher", wait: 1); XCTAssertFalse(app.buttons["Delete"].firstMatch.exists); tap("Close") }; if any("home").exists { home() }; Thread.sleep(forTimeInterval: 1); let count = books.count, things = books.map(\.things).reduce(0, +); again(); all(); if window("Homework 1") { shot("second-time", wait: 1); fromTheWindow(); Thread.sleep(forTimeInterval: 5); shot("second-open"); XCTAssertEqual(books.count, count, "a second notebook of the same homework"); XCTAssertEqual(books.map(\.things).reduce(0, +), things, "the comments are laid twice") }
        // Another grade is news, and the same homework without an AI.
        drive("do=campus&regrade=1"); again(); all(); if window("Homework 1") { shot("regraded", wait: 2); note("after another grade: \(says("91", 2))"); at(0.5, 0.97).tap() }
        begin(nil, Self.campus); XCTAssertTrue(says("Homework", 12)); Thread.sleep(forTimeInterval: 4); all(); if window("Homework 1") { tap("See what went wrong"); Thread.sleep(forTimeInterval: 8); shot("without-an-AI"); note("without an AI: \(pins.map(\.label))"); XCTAssertGreaterThan(pins.count, 0, "without an AI there is no comment") }; drive("do=campus&graded=0&regrade=0"); here("feedback")
    }

    /// The teacher says the same at two places, and the comments come while somebody types on that page.
    func testNewFeedbackTwice() {
        drive("do=campus&valid=1&down=0&many=0&slow=0&graded=1&slides=0&regrade=0&twice=1"); begin(nil, Self.campus); XCTAssertTrue(says("Homework", 12)); Thread.sleep(forTimeInterval: 4); all()
        guard window("Homework 1") else { return }; fromTheWindow(); Thread.sleep(forTimeInterval: 5); guard any("home").exists else { shot("closed"); return XCTFail("the notebook doesn't open") }
        word(0.2, 0.3, 0.3); home(); Thread.sleep(forTimeInterval: 1); tap("Main"); Thread.sleep(forTimeInterval: 1); let name = books.first?.name ?? ""; note("the notebook: \(name), \(books.count) books"); all(); guard window("Homework 1") else { return }; Thread.sleep(forTimeInterval: 2)
        drive("do=campus&slow=30"); tap("See what went wrong"); Thread.sleep(forTimeInterval: 0.5); at(0.5, 0.97).tap(); Thread.sleep(forTimeInterval: 0.8); button(from: name).tap(); Thread.sleep(forTimeInterval: 1)
        any("tool-text").tap(); at(0.5, 0.6).tap(); guard app.keyboards.firstMatch.waitForExistence(timeout: 4) else { shot("no-keyboard"); return XCTFail("no keyboard: \(buttons)") }
        app.typeText("Typed meanwhile"); shot("typed"); note("before: \(pins.count) comments"); for _ in 0..<40 where pins.isEmpty { Thread.sleep(forTimeInterval: 1) }; shot("they-came", wait: 1); at(0.5, 0.85).tap(); drive("do=campus&slow=0"); Thread.sleep(forTimeInterval: 1); shot("after")
        let words = laid(name).map { $0["words"] as? String ?? "" }; note("on the page: \(words)"); XCTAssertTrue(words.contains { $0.contains("Typed meanwhile") }, "what was typed is gone"); XCTAssertEqual(words.filter { $0.contains("needs a reason") }.count, 2, "one of two equal remarks is missing")
        XCTAssertEqual(book(name)?.inks, 1); drive("do=campus&graded=0&twice=0"); here("equal remarks")
    }

    /// Something is in the hand, or a line is still being written, and then something else happens: the pages have to turn afterwards, and the buttons have to be there.
    func testNewStuck() {
        executionTimeAllowance = 1500; begin("sk-ant-demo"); make("Notebook", "Stuck"); word(0.3, 0.3); for _ in 0..<2 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.2); word(0.3, 0.3) }
        func page() -> String { let one = any("count"); return one.exists ? "\(one.label) \(one.value ?? "")" : "no number" }
        func turn(_ back: Bool) { let y = 0.62; touch([[(back ? 0.2 : 0.8, y), (back ? 0.8 : 0.2, y)], [(back ? 0.2 : 0.8, y + 0.08), (back ? 0.8 : 0.2, y + 0.08)]], seconds: 0.2); Thread.sleep(forTimeInterval: 1) }
        func free(_ what: String) {
            Thread.sleep(forTimeInterval: 1); if any("overview-1").exists { shot(what + "-overview"); any("overview-1").tap(); Thread.sleep(forTimeInterval: 1) }; shot(what, wait: 0.2); if !any("tool-pen").exists || !any("home").exists { shot(what + "-no-buttons"); XCTFail("after “\(what)” the buttons are gone: \(buttons)") }
            // The first swipe may only put down what is in the hand.
            let at = page(); turn(true); var now = page(); if now == at { turn(true); now = page() }; if now == at { turn(false); now = page() }; if now == at { turn(false); now = page() }
            if now == at { shot(what + "-stuck"); XCTFail("after “\(what)” no page turns: \(at)") }; note("\(what): from \(at) to \(now)")
            any("tool-pen").tap(); let inks = book("Stuck")?.bytes ?? 0; word(0.3, 0.8, 0.2); Thread.sleep(forTimeInterval: 1.8); XCTAssertNotEqual(book("Stuck")?.bytes ?? 0, inks, "after “\(what)” nothing can be written")
        }
        let tools = ["tool-shape", "tool-note", "tool-text"].filter { any($0).exists }; note("tools: \(tools), \(buttons)"); guard let tool = tools.first else { return XCTFail("no tool that lays something down: \(buttons)") }
        func lay() { any(tool).tap(); line((0.3, 0.45), (0.55, 0.55), .slow); Thread.sleep(forTimeInterval: 0.6) }
        lay(); shot("in-the-hand"); tap("Page"); tap("Add after"); free("a page added"); lay(); any("count").tap(); Thread.sleep(forTimeInterval: 1); if any("overview-1").exists { any("overview-1").tap() } else { shot("no-overview") }; free("another page chosen")
        for other in ["tool-eraser", "tool-lasso", "tool-marker"] { lay(); any(other).tap(); free(other) }; lay(); tap("Undo"); free("undone"); lay(); tap("Page"); tap("Delete"); if app.alerts.buttons["Delete"].waitForExistence(timeout: 2) { app.alerts.buttons["Delete"].tap() }; free("the page removed")
        // While a finger still writes, another one taps a button.
        func spot(_ name: String) -> (Double, Double) { let one = any(name).exists ? any(name) : app.buttons[name].firstMatch; return share(one) }
        let wave: [(Double, Double)] = (0...12).map { (n: Int) -> (Double, Double) in (0.25 + Double(n) / 30, n % 2 == 0 ? 0.46 : 0.44) }
        func during(_ from: String, _ button: String) {
            any(from).tap(); Thread.sleep(forTimeInterval: 0.4); let b = spot(button); touch([wave, [b, b]], late: 0.5, each: [1.6, 0.08]); free("\(from), then \(button) meanwhile"); clear(); if any("type").exists, app.buttons["Close"].firstMatch.exists { tap("Close") }
        }
        for (from, button) in [("tool-pen", "tool-eraser"), ("tool-eraser", "tool-pen"), (tool, "tool-pen"), ("tool-lasso", "tool-pen"), ("tool-pen", "Undo"), ("tool-eraser", "Undo"), ("tool-pen", "count"), ("tool-lasso", "count")] { during(from, button) }
        any("tool-pen").tap(); let house = spot("home"); touch([wave, [house, house]], late: 0.5, each: [1.6, 0.08]); Thread.sleep(forTimeInterval: 1.5); shot("home-meanwhile"); if !any("home").exists { open("Stuck") }; free("home meanwhile")
        // The eraser for whole strokes, cut off by another tool, must not bring old ink back later.
        tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.2); any("tool-pen").tap(); word(0.3, 0.3, 0.3); any("tool-eraser").tap(); Thread.sleep(forTimeInterval: 0.3); any("tool-eraser").tap(); Thread.sleep(forTimeInterval: 0.8); let whole = app.buttons["Whole strokes"].firstMatch; note("whole strokes: \(whole.exists)"); if whole.exists { whole.tap() }; clear()
        let pen = spot("tool-pen"); touch([[(0.45, 0.2), (0.45, 0.4)], [pen, pen]], late: 0.6, each: [1.6, 0.08]); Thread.sleep(forTimeInterval: 1); shot("rubbed"); any("tool-pen").tap(); word(0.3, 0.5, 0.3); shot("new-line", wait: 1); any("tool-eraser").tap(); line((0.45, 0.7), (0.45, 0.8), .slow); shot("rubbed-elsewhere", wait: 1.5); here("stuck")
    }

    func testNewSlides() {
        drive("do=campus&valid=1&down=0&many=0&slow=0&graded=0&slides=1"); begin("sk-ant-demo", Self.campus); XCTAssertTrue(says("New slides", 15), "no new slides"); shot("slides", wait: 6); note("slides: \(buttons)"); XCTAssertFalse(leaf("Syllabus").exists, "the syllabus counts as slides"); XCTAssertFalse(leaf("Lecture 1,").exists)
        leaf("Joins").tap(); shot("joins", wait: 5); XCTAssertTrue(any("home").exists, "a tap doesn't open the slides"); word(0.3, 0.6, 0.3); home(); Thread.sleep(forTimeInterval: 1); tap("Main"); Thread.sleep(forTimeInterval: 1); shot("one-less"); XCTAssertEqual(books.count, 1); note("books: \(books.map(\.name))"); leaf("Indexes").tap(); shot("powerpoint", wait: 9); note("books: \(books.map { "\($0.name): \($0.pages.count)" })"); if any("home").exists { home() }; tap("Main"); Thread.sleep(forTimeInterval: 1)
        let gone = leaf("Lecture 9"); if gone.waitForExistence(timeout: 4) { gone.tap(); shot("gone", wait: 4); XCTAssertTrue(app.alerts.firstMatch.exists, "nobody says that the file can't be had"); if app.alerts.buttons["OK"].exists { app.alerts.buttons["OK"].tap() } }
        drive("do=campus&slides=2"); again(); Thread.sleep(forTimeInterval: 8); shot("more"); note("then: \(buttons)"); let some = leaf("Lecture 2"); if some.waitForExistence(timeout: 5) { some.press(forDuration: 0.9); shot("held", wait: 1); if app.buttons["Hide"].firstMatch.exists { tap("Hide") } else { XCTFail("no way to hide slides") } }; again(); shot("end", wait: 3); let quick = leaf("Lecture 2"); if quick.exists { quick.tap(); at(0.5, 0.5).tap(); app.terminate(); again(); shot("closed-while-opening", wait: 3) }; drive("do=campus&slides=0"); here("new slides")
    }

    /// Signing in to a Moodle that takes a name and a password.
    func testNewSignIn() {
        drive("do=campus&valid=1&down=0&many=0&slow=0&graded=0&slides=0"); begin("sk-ant-demo"); settings("Moodle"); shot("page", wait: 1)
        func enter(_ word: String) { let field = app.alerts.textFields.firstMatch; guard field.waitForExistence(timeout: 10) else { shot("no-question"); return XCTFail("nobody asks for the name: \(buttons)") }; if field.value as? String != "dana" { field.tap(); field.typeText("dana") }; let secret = app.alerts.secureTextFields.firstMatch; secret.tap(); secret.typeText(word); shot("name"); app.alerts.buttons["Sign in"].firstMatch.tap(); Thread.sleep(forTimeInterval: 3); let board = XCUIApplication(bundleIdentifier: "com.apple.springboard"); for place in [board, app] { let no = place.buttons["Not Now"].firstMatch; if no.exists { no.tap(); Thread.sleep(forTimeInterval: 1) } } }
        let school = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Ben-Gurion'")).firstMatch; guard school.waitForExistence(timeout: 5) else { return XCTFail("no university: \(buttons)") }; school.tap(); enter("wrong"); shot("wrong", wait: 1); XCTAssertTrue(says("Wrong username", 3), "nobody says that the password is wrong"); school.tap(); enter("right & good+1"); shot("signed-in", wait: 2); XCTAssertTrue(says("Dana Levi", 6), "not signed in"); again(); XCTAssertTrue(says("Homework", 12)); shot("home")
        settings("Moodle"); tap("Sign out"); Thread.sleep(forTimeInterval: 1); let words = app.textFields.matching(NSPredicate(format: "identifier != 'find'")).firstMatch; if words.waitForExistence(timeout: 4) { words.tap(); for text in ["berlin", "אוניברסיטת"] { words.typeText(text); shot("found-" + text.filter(\.isLetter), wait: 1); words.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: text.count)) }; words.typeText("not a place at all"); shot("nothing", wait: 1); words.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 18)); words.typeText("127.0.0.1:8787/campus/login/index.php"); shot("typed", wait: 1); let own = app.buttons.matching(NSPredicate(format: "label CONTAINS '127.0.0.1'")).firstMatch; if own.exists { own.tap(); enter("right & good+1"); shot("by-address", wait: 2); XCTAssertTrue(says("Dana Levi", 6)) } else { note("an address isn't offered: \(buttons)") } } else { XCTFail("nowhere to type a university") }; here("signing in")
    }

    func testNewAIOnThePage() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); word(0.2, 0.2, 0.4); Thread.sleep(forTimeInterval: 1)
        ask("Add a table", 7); shot("table"); let things = laid("Waves"); note("things: \(things.map { "\($0["kind"] ?? "") \(box($0))" })"); guard let table = things.first(where: { $0["table"] != nil }) else { return XCTFail("no table on the page") }
        if any("type").exists, app.buttons["Close"].firstMatch.exists { tap("Close") }; Thread.sleep(forTimeInterval: 1); shot("panel-closed")
        // The two comments say where on the screen the page is.
        let a = pin("Left sign"), b = pin("Right sign"); guard a.waitForExistence(timeout: 4), b.exists, let ta = things.first(where: { $0["words"] as? String == "Left sign" }), let tb = things.first(where: { $0["words"] as? String == "Right sign" }) else { return XCTFail("the comments aren't there: \(pins.count)") }
        func spot(_ p: CGPoint) -> (Double, Double) {
            let pa = CGPoint(x: box(ta).minX, y: box(ta).maxY), pb = CGPoint(x: box(tb).minX, y: box(tb).maxY), fa = a.frame, fb = b.frame, size = app.windows.firstMatch.frame.size
            let sx = (fb.minX - fa.minX) / (pb.x - pa.x), sy = (fb.maxY - fa.maxY) / (pb.y - pa.y)
            return (Double((fa.minX + (p.x - pa.x) * sx) / size.width), Double((fa.maxY + (p.y - pa.y) * sy) / size.height))
        }
        let t = box(table); func cell(_ x: Double, _ y: Double) -> (Double, Double) { spot(CGPoint(x: t.minX + t.width * x, y: t.minY + t.height * y)) }
        let middle = cell(0.5, 0.5); note("the table is at \(middle)"); any("tool-lasso").tap(); at(middle.0, middle.1).tap(); shot("in-the-hand", wait: 1); at(middle.0, middle.1).tap(); Thread.sleep(forTimeInterval: 1); shot("in-a-cell"); if app.keyboards.firstMatch.exists { app.typeText("f of 1"); shot("typed"); at(0.75, 0.6).tap(); Thread.sleep(forTimeInterval: 1) } else { XCTFail("a tap into a cell lets nobody write") }
        func cells() -> String { laid("Waves").first { $0["table"] != nil }.map { "\($0["table"] ?? "")" } ?? "none" }; note("cells: \(cells())"); XCTAssertTrue(cells().contains("f of 1"), "what was typed in a cell isn't kept"); shot("after-typing")
        at(middle.0, middle.1).tap(); Thread.sleep(forTimeInterval: 1); let high = laid("Waves").first { $0["table"] != nil }.map { box($0).height } ?? 0; at(middle.0, middle.1).tap(); Thread.sleep(forTimeInterval: 1); if app.keyboards.firstMatch.exists { app.typeText(" more") } else { XCTFail("a second tap doesn't lead into the cell") }
        // While somebody writes in it: what was typed stays, and nothing closes.
        tap("More"); shot("dots"); tap("Add a row"); Thread.sleep(forTimeInterval: 1); shot("a-row-more"); at(0.75, 0.62).tap(); Thread.sleep(forTimeInterval: 1.5); XCTAssertEqual(app.state, .runningForeground, "the app closed after another row was added"); XCTAssertTrue(cells().contains("more"), "what was typed before another row was added is lost")
        at(middle.0, middle.1).tap(); Thread.sleep(forTimeInterval: 1); let higher = laid("Waves").first { $0["table"] != nil }.map { box($0).height } ?? 0; note("height \(high) then \(higher)"); XCTAssertGreaterThan(higher, high, "no row was added")
        line2(middle, (middle.0, middle.1 + 0.15)); shot("carried"); let moved = laid("Waves").first { $0["table"] != nil }.map { box($0).minY } ?? 0; note("carried from \(t.minY) to \(moved)"); XCTAssertGreaterThan(moved, t.minY + 40, "the table can't be carried"); tap("Pen"); let bytes = book("Waves")?.bytes ?? 0; word(0.3, middle.1 + 0.15, 0.2); Thread.sleep(forTimeInterval: 1.5); shot("written-over"); XCTAssertGreaterThan(book("Waves")?.bytes ?? 0, bytes, "one can't write over a table"); again(); open("Waves"); shot("opened-again", wait: 1); XCTAssertTrue(cells().contains("f of 1")); home()
        here("a table of the AI")
    }
    /// A palm comes down beside a table while one finger carries it: it ends where the finger leaves it.
    func testNewTableAndAPalm() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); ask("Add a table", 7); if any("type").exists, app.buttons["Close"].firstMatch.exists { tap("Close") }; Thread.sleep(forTimeInterval: 1)
        func top() -> Double { laid("Waves").first { $0["table"] != nil }.map { Double(box($0).minY) } ?? -1 }
        let start = top(), x = 0.39; var y = 0.38; any("tool-lasso").tap(); at(x, y).tap(); shot("in-the-hand", wait: 1); guard size.exists else { return XCTFail("the table isn't in the hand") }
        touch([[(x, y), (x, y + 0.15)]], seconds: 1.6, rest: 0.3); Thread.sleep(forTimeInterval: 1.2); y += 0.15; let one = top() - start; shot("carried"); note("one finger carried it by \(one)"); XCTAssertGreaterThan(one, 40, "the table can't be carried")
        for (n, palm) in [(0.8, 0.8), (0.9, 0.3), (0.5, 0.9)].enumerated() {
            let before = top(), way = n % 2 == 0 ? 0.12 : -0.12; touch([[(x, y), (x, y + way)], [palm, palm]], seconds: 1.6, rest: 0.3, late: 0.5, each: [1.6, 0.8]); Thread.sleep(forTimeInterval: 1.2); y += way; shot("palm-\(n)")
            let went = top() - before; note("with a palm at \(palm) by \(went)"); XCTAssertEqual(went, one * way / 0.15, accuracy: 25, "a palm at \(palm) put the table down on the way")
        }
        let last = top(); again(); open("Waves"); shot("again", wait: 1); XCTAssertEqual(top(), last, accuracy: 1, "opened again it lies elsewhere"); here("a table and a palm")
    }
    func testNewAIChanges() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); word(0.2, 0.25, 0.4); Thread.sleep(forTimeInterval: 1.5); let bytes = book("Waves")?.bytes ?? 0
        ask("Everything on the page", 7); shot("everything"); let count = laid("Waves").count; note("\(count) things: \(laid("Waves").map { "\($0["kind"] ?? "") \(box($0))" })"); XCTAssertEqual(count, 6); undo(); XCTAssertEqual(laid("Waves").count, 0, "the one Undo below the answer doesn't take everything back"); shot("taken-back"); XCTAssertEqual(book("Waves")?.bytes, bytes)
        ask("Move it down", 6); shot("moved"); ask("Erase what I wrote", 6); shot("erased"); let after = book("Waves")?.bytes ?? 0; note("ink \(bytes), after erasing \(after)"); undo(); Thread.sleep(forTimeInterval: 1); note("after Undo \(book("Waves")?.bytes ?? 0)"); shot("back"); ask("Edit nonsense", 6); shot("nonsense"); here("a senseless edit")
        ask("A new page with a table", 7); shot("new-page"); let pages = book("Waves")?.pages.count ?? 0; note("\(pages) pages"); ask("Make a worksheet", 14); shot("worksheet", wait: 2); let more = book("Waves")?.pages.count ?? 0; note("\(more) pages"); XCTAssertGreaterThan(more, pages, "no worksheet in the notebook"); undo(); Thread.sleep(forTimeInterval: 1); note("after Undo \(book("Waves")?.pages.count ?? 0) pages"); XCTAssertEqual(book("Waves")?.pages.count, pages, "the worksheet can't be taken back"); ask("A table at the foot", 7); shot("foot"); here("the AI changes the page")
        // It answers while somebody writes, erases, turns the page or goes home.
        again(); open("Waves"); ask("Add a table slowly", 1); for n in 0..<8 { word(0.15, 0.3 + Double(n) * 0.03, 0.3) }; settle(); shot("while-writing", wait: 2); note("while writing: \(laid("Waves").count) things"); ask("Everything on the page slowly", 1); any("tool-eraser").tap(); for n in 0..<6 { word(0.15, 0.3 + Double(n) * 0.03, 0.3) }; settle(); shot("while-erasing", wait: 2); ask("Add a table slowly", 1); if app.buttons["Close"].firstMatch.exists { app.buttons["Close"].firstMatch.tap() }; home(); Thread.sleep(forTimeInterval: 8); shot("gone-home"); again(); open("Waves"); shot("in-the-end", wait: 1.5); note("in the end: \(book("Waves").debugDescription.prefix(300))"); here("an answer that comes late")
    }

    /// Pages that take long to draw: nothing may stand still, and no page may stay white.
    func testNewHeavy() {
        executionTimeAllowance = 1800; begin("sk-ant-demo", ["-import", "/tmp/night/files/Heavy.pdf"]); shot("coming", wait: 0.3); for _ in 0..<60 where books.isEmpty && !any("home").exists { Thread.sleep(forTimeInterval: 1); if app.buttons["New notebook"].firstMatch.exists { choose() } }; choose(); shot("here", wait: 3); note("heavy: \(books.map { "\($0.name): \($0.pages.count)" })"); if !any("home").exists { open("Heavy") }
        func answers(_ what: String) { let since = Date.now; _ = any("home").exists; let took = -since.timeIntervalSinceNow; note("\(what): answers after \(String(format: "%.1f", took)) s"); if took > 8 { shot("slow-" + what) } }
        func turn(_ back: Bool = false) { touch([[(back ? 0.2 : 0.8, 0.5), (back ? 0.8 : 0.2, 0.5)], [(back ? 0.2 : 0.8, 0.58), (back ? 0.8 : 0.2, 0.58)]], seconds: 0.12) }
        for n in 1...25 { turn(); if n % 5 == 0 { answers("turned \(n)"); shot("turned-\(n)", wait: 0) } }; shot("rest", wait: 5); for _ in 0..<10 { turn(true) }; answers("back"); shot("back", wait: 4); word(0.3, 0.3, 0.3); word(0.3, 0.4, 0.3); pinch(0.5, 0.5, from: 0.05, to: 0.3); shot("near", wait: 4); pinch(0.5, 0.5, from: 0.3, to: 0.04); answers("zoomed"); shot("far", wait: 3)
        any("count").tap(); shot("overview", wait: 3); answers("overview"); app.swipeUp(velocity: .fast); app.swipeUp(velocity: .fast); shot("overview-below", wait: 3); let some = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'overview-'")).allElementsBoundByIndex.last; some?.tap(); shot("from-the-overview", wait: 4)
        for n in 0..<8 { if any("home").exists { any("home").tap() }; Thread.sleep(forTimeInterval: 0.4); let one = button(from: "Heavy"); if one.waitForExistence(timeout: 6) { one.tap() }; if n % 3 == 0 { turn() } }; answers("opened many times"); shot("many-times", wait: 5); here("heavy pages"); again(); open("Heavy"); shot("in-the-end", wait: 4); XCTAssertGreaterThan(book("Heavy")?.bytes ?? 0, 100)
    }
    func testNewLarge() {
        executionTimeAllowance = 1500; begin("sk-ant-demo"); again(["-import", "/tmp/night/files/Large.pdf"]); for n in 0..<6 { shot("coming-\(n)", wait: 0.3) }; choose(); for _ in 0..<40 where books.isEmpty { Thread.sleep(forTimeInterval: 1) }; shot("large", wait: 4); note("large: \(books.map { "\($0.name): \($0.pages.count)" })"); XCTAssertEqual(books.count, 1)
        again(["-import", "/tmp/night/files/Large.pdf"]); choose(); Thread.sleep(forTimeInterval: 1); again(["-import", "/tmp/night/files/Homework 3.pdf"]); choose(); shot("two", wait: 5); note("then: \(books.map { "\($0.name): \($0.pages.count)" })"); for one in books where one.pages.isEmpty { XCTFail("\(one.name) has no pages") }
        again(); hold("Large"); shot("menu"); if app.buttons["Duplicate"].firstMatch.exists { tap("Duplicate"); shot("copied", wait: 4) } else { at(0.5, 0.97).tap() }; here("a large file")
    }

    /// What another app has copied: iPadOS asks whether the app may have it.
    func testNewPasting() {
        func photo(_ hue: Double, _ side: Double = 3000) -> UIImage { UIGraphicsImageRenderer(size: CGSize(width: side, height: side * 0.75), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { c in UIColor(hue: hue, saturation: 0.6, brightness: 0.9, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: side, height: side)); UIColor.white.setFill(); for n in 0..<40 { c.fill(CGRect(x: Double(n * 70), y: Double(n * 50), width: 60, height: 200)) } } }
        func pictures(_ name: String) -> Int { file(".").filter { ["png", "jpg", "jpeg", "heic"].contains(($0 as NSString).pathExtension.lowercased()) }.count }
        func insert() { tap("Insert"); tap("Paste") }
        begin("sk-ant-demo"); make("Notebook", "Waves"); word(0.2, 0.3, 0.4)
        // Left open for a while: the app goes on behind it.
        UIPasteboard.general.image = photo(0.1); insert(); let asks = board.alerts.firstMatch.waitForExistence(timeout: 5); note("iPadOS asks: \(asks) \(board.alerts.firstMatch.exists ? board.alerts.firstMatch.label : "")"); shot("asks"); Thread.sleep(forTimeInterval: 6)
        if asks { let no = board.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch; no.tap(); shot("refused", wait: 1.5); here("refused"); note("after a no: \(buttons.suffix(200)) alerts \(app.alerts.firstMatch.exists ? app.alerts.firstMatch.label : "none")"); clear() }
        insert(); if board.alerts.firstMatch.waitForExistence(timeout: 5) { board.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow'")).firstMatch.tap() }; shot("pasted", wait: 2); note("pictures: \(file(".").filter { $0.contains("jp") || $0.contains("png") || $0.contains("heic") })")
        func allowed(_ then: () -> Void) { then(); if board.alerts.firstMatch.waitForExistence(timeout: 4) { board.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow'")).firstMatch.tap() }; Thread.sleep(forTimeInterval: 0.5) }
        UIPasteboard.general.images = (0..<4).map { photo(Double($0) / 5) }; allowed { insert() }; line((0.8, 0.6), (0.2, 0.6), .fast); tap("Undo"); shot("several-and-away", wait: 3); tap("Redo"); shot("redone", wait: 2)
        for (what, fill) in [("text", { UIPasteboard.general.string = "Only words" }), ("empty", { UIPasteboard.general.items = [] }), ("pdf", { UIPasteboard.general.setData((try? Data(contentsOf: URL(filePath: "/tmp/night/files/Homework 3.pdf"))) ?? Data(), forPasteboardType: "com.adobe.pdf") }), ("liar", { UIPasteboard.general.setData(Data("no picture".utf8), forPasteboardType: "public.png") })] as [(String, () -> Void)] { fill(); let pages = book("Waves")?.pages.count ?? 0; allowed { insert() }; shot("paste-" + what, wait: 2.5); note("\(what): pages \(pages) then \(book("Waves")?.pages.count ?? 0), \(app.alerts.firstMatch.exists ? app.alerts.firstMatch.label : "no alert")"); clear(); here("pasting \(what)") }
        // A finger held on the page asks what is there to paste.
        UIPasteboard.general.image = photo(0.6, 800); tap("Pen"); at(0.5, 0.75).press(forDuration: 1); shot("held-full", wait: 1); at(0.9, 0.9).tap(); any("tool-lasso").tap(); at(0.4, 0.8).tap(); shot("lasso-tap", wait: 1.5); if app.menuItems["Paste"].firstMatch.exists { allowed { app.menuItems["Paste"].firstMatch.tap() }; shot("lasso-pasted", wait: 1.5) } else if app.buttons["Paste"].firstMatch.exists { note("Paste is a button here") }
        // Onto a whiteboard, thirty large ones.
        home(); make("Whiteboard", "Board"); UIPasteboard.general.images = (0..<10).map { photo(Double($0) / 11) }; for n in 0..<3 { allowed { insert() }; Thread.sleep(forTimeInterval: 4); shot("thirty-\(n)") }; pinch(0.5, 0.5, from: 0.3, to: 0.05); shot("thirty-far", wait: 3); home(); shot("home", wait: 3); again(); open("Board"); shot("board-again", wait: 4); here("thirty photos")
    }

    /// A photo from the library, while the page is turned, and what can be done with it.
    func testNewPhotos() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); word(0.2, 0.3, 0.4)
        func pick(_ n: Int) -> Bool { tap("Insert"); tap("Choose a photo"); let all = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")); guard all.firstMatch.waitForExistence(timeout: 20) else { shot("no-photos"); note("no photos to choose from: \(app.images.allElementsBoundByIndex.prefix(10).map(\.label))"); clear(); return false }; Thread.sleep(forTimeInterval: 1); let one = all.element(boundBy: n); one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); return true }
        guard pick(0) else { return XCTFail("no photo can be chosen") }; shot("coming", wait: 0.2); shot("there", wait: 2); let corner = size; if corner.exists { let from = share(corner); line2(from, (from.0 - 0.1, from.1 - 0.1)); shot("smaller") } else { note("no corner to pull") }; tap("Undo"); tap("Undo"); tap("Redo"); shot("redo", wait: 1)
        if pick(1) { line((0.8, 0.6), (0.2, 0.6), .fast); shot("turned-away", wait: 2) }; if pick(2) { home(); shot("went-home", wait: 2); open("Waves") }; shot("all", wait: 2); any("tool-marker").tap(); word(0.3, 0.5, 0.4); shot("marker-over", wait: 1.5); again(); open("Waves"); shot("again", wait: 2); note("files: \(file(".").filter { !$0.hasSuffix("json") }.prefix(20))"); here("photos")
    }

    /// Hundreds of notebooks in one folder.
    func testNewHundreds() throws {
        executionTimeAllowance = 1500; begin("sk-ant-demo"); make("Folder", "Many"); open("Many"); make("Notebook", "First"); word(0.2, 0.3, 0.4); Thread.sleep(forTimeInterval: 2); home(); app.terminate()
        let root = try XCTUnwrap(documents?.appending(path: "Notebooks")), one = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).first { $0.hasDirectoryPath }), text = try String(contentsOf: one.appending(path: "notebook.json"), encoding: .utf8)
        for n in 1...150 { let id = UUID().uuidString, to = root.appending(path: id); try FileManager.default.copyItem(at: one, to: to); try text.replacingOccurrences(of: one.lastPathComponent, with: id).replacingOccurrences(of: "\"First\"", with: "\"Book \(n)\"").write(to: to.appending(path: "notebook.json"), atomically: true, encoding: .utf8) }
        again(); shot("home", wait: 4); let since = Date.now; open("Many"); app.swipeUp(velocity: .fast); note("opened and scrolled after \(Int(-since.timeIntervalSinceNow)) s"); shot("scrolled", wait: 0.2); for _ in 0..<4 { app.swipeUp(velocity: .fast) }; shot("far-below", wait: 1.5); touch([[(0.35, 0.5), (0.9, 0.5)]], seconds: 0.25); shot("back", wait: 1.5); again(); open("Many"); touch([[(0.35, 0.5), (0.9, 0.5)]], seconds: 0.2); shot("back-at-once", wait: 1.5); here("hundreds")
        if !app.buttons["Many"].firstMatch.exists { again() }; open("Many"); note("notebooks: \(books.count), buttons: \(buttons.prefix(300))"); hold("Book 1"); if app.buttons["Select"].firstMatch.waitForExistence(timeout: 3) { tap("Select") } else if app.buttons["More"].firstMatch.exists { tap("More"); if app.buttons["Select"].firstMatch.exists { tap("Select") } }; if app.buttons["Select all"].firstMatch.waitForExistence(timeout: 3) { tap("Select all"); shot("all-selected", wait: 2); tap("Delete"); Thread.sleep(forTimeInterval: 1); shot("delete"); if app.alerts.buttons["Delete"].exists { app.alerts.buttons["Delete"].tap() }; Thread.sleep(forTimeInterval: 8); shot("deleted"); note("left: \(books.count), in the bin \(bins)"); if app.buttons["Undo"].firstMatch.exists { tap("Undo"); Thread.sleep(forTimeInterval: 8); note("after Undo: \(books.count)"); XCTAssertEqual(books.count, 151, "not all of them came back"); shot("all-back") } } else { shot("no-select"); note("nothing to select all with: \(buttons)") }
        again(["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]); open("Many"); app.swipeUp(velocity: .fast); shot("hebrew", wait: 1.5); here("hundreds in Hebrew")
    }

    /// A finger held on a printed word: let go at once, pulled on, beside the words, and the page turned meanwhile.
    func testNewHeldWord() {
        begin("sk-ant-demo", ["-pencil", "YES", "-import", "/tmp/night/files/Homework 3.pdf"]); Thread.sleep(forTimeInterval: 3); at(0.45, 0.145).press(forDuration: 0.35); shot("short", wait: 0.6); at(0.5, 0.85).tap(); Thread.sleep(forTimeInterval: 0.6)
        at(0.45, 0.145).press(forDuration: 1.2); shot("held", wait: 1); note("held: \(buttons.suffix(12)), \(app.menuItems.allElementsBoundByIndex.map(\.label))"); at(0.5, 0.85).tap(); Thread.sleep(forTimeInterval: 0.6)
        at(0.3, 0.145).press(forDuration: 0.8, thenDragTo: at(0.6, 0.145), withVelocity: .slow, thenHoldForDuration: 0.3); shot("pulled-on", wait: 1); at(0.5, 0.85).tap(); Thread.sleep(forTimeInterval: 0.6); at(0.5, 0.8).press(forDuration: 1); shot("beside-the-words", wait: 1); at(0.1, 0.9).tap(); Thread.sleep(forTimeInterval: 0.6)
        for n in 0..<6 { touch([[(0.45, 0.145), (0.45, 0.145)]], seconds: 0.45); touch([[(0.85, 0.5), (0.2, 0.5)]], seconds: 0.15); if n == 2 { shot("turned-at-once", wait: 0.3) } }; shot("after", wait: 1.5); touch([[(0.2, 0.5), (0.85, 0.5)]], seconds: 0.15); shot("turns-back", wait: 1); home(); XCTAssertEqual(book("Homework 3")?.inks ?? 0, 0, "a finger wrote while only the Pencil should"); here("a finger held on printed words")
    }

    /// The window for questions carried down, with long answers, and the keyboard comes: it goes up once and stays there.
    func testNewLowWindow() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5); ask("Explain it at length", 5); if app.buttons["Over the page"].firstMatch.exists { tap("Over the page"); Thread.sleep(forTimeInterval: 1) }; shot("window"); let close = app.buttons["Close"].firstMatch, field = any("type"); guard close.exists, field.exists else { XCUIDevice.shared.orientation = .portrait; return XCTFail("no window for questions: \(buttons)") }
        let size = app.windows.firstMatch.frame.size; func high() -> Int { Int(close.frame.midY) }; func down(_ y: Double) { let from = (Double(field.frame.midX / size.width), Double(close.frame.midY / size.height)); at(from.0, from.1).press(forDuration: 0.1, thenDragTo: at(from.0, y), withVelocity: .slow, thenHoldForDuration: 0.2); Thread.sleep(forTimeInterval: 1) }
        let first = high(); down(0.6); let low = high(); note("the window: \(first) then \(low)"); shot("low"); if field.isHittable { field.tap() }; var seen: [Int] = []; for _ in 0..<6 { Thread.sleep(forTimeInterval: 0.8); seen.append(high()) }; note("with the keyboard: \(seen)"); shot("keyboard")
        XCTAssertTrue(seen.allSatisfy { $0 > 0 }, "the window leaves the screen"); XCTAssertLessThan(abs((seen.last ?? 0) - (seen.first ?? 0)), 40, "the window goes on moving: \(seen)"); if app.keyboards.firstMatch.exists { XCTAssertLessThanOrEqual(field.frame.maxY, app.keyboards.firstMatch.frame.minY + 4, "the field is behind the keyboard"); app.typeText("And once more"); any("send").tap(); seen = []; for _ in 0..<6 { Thread.sleep(forTimeInterval: 0.8); seen.append(high()) }; note("after the second question: \(seen)"); shot("second"); XCTAssertTrue(seen.allSatisfy { $0 > 0 }) } else { note("no keyboard came") }
        XCUIDevice.shared.orientation = .portrait; shot("upright", wait: 1.5); tap("Close"); shot("closed", wait: 1); here("the window for questions, low")
    }

    /// Thousands of strokes on a page: rubbed out, undone, redone, circled and carried.
    func testNewManyStrokes() throws {
        executionTimeAllowance = 1200; begin("sk-ant-demo"); make("Notebook", "Full"); word(0.2, 0.3, 0.4); Thread.sleep(forTimeInterval: 2); home(); app.terminate()
        let root = try XCTUnwrap(documents?.appending(path: "Notebooks")), one = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).first { $0.hasDirectoryPath }), file = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: one, includingPropertiesForKeys: nil).first { $0.pathExtension == "ink" })
        var drawing = try PKDrawing(data: Data(contentsOf: file)); let stroke = try XCTUnwrap(drawing.strokes.first), box = stroke.renderBounds
        for n in 0..<4000 { var next = stroke; next.transform = CGAffineTransform(translationX: -box.minX + 10 + CGFloat(n % 50) * 11, y: -box.minY + 20 + CGFloat(n / 50) * 9).scaledBy(x: 1, y: 1); drawing.strokes.append(next) }; try drawing.dataRepresentation().write(to: file)
        again(); let since = Date.now; open("Full"); note("opened after \(Int(-since.timeIntervalSinceNow)) s"); shot("full", wait: 3); let bytes = book("Full")?.bytes ?? 0; any("tool-eraser").tap(); for y in [0.3, 0.45, 0.6] { touch([[(0.1, y), (0.9, y + 0.05)]], seconds: 0.8) }; let after = Date.now; _ = any("home").exists; note("rubbed out, answers after \(-after.timeIntervalSinceNow) s"); shot("rubbed-out", wait: 3); let less = book("Full")?.bytes ?? 0; note("bytes \(bytes) then \(less)")
        for _ in 0..<3 { tap("Undo") }; shot("undone", wait: 4); note("undone: \(book("Full")?.bytes ?? 0)"); tap("Redo"); shot("redone", wait: 2); any("tool-lasso").tap(); touch([[(0.1, 0.3), (0.9, 0.3), (0.9, 0.6), (0.1, 0.6), (0.1, 0.3)]], seconds: 1.5); shot("circled", wait: 2); line((0.5, 0.45), (0.6, 0.6), .slow); shot("carried", wait: 3); any("tool-pen").tap(); word(0.3, 0.8, 0.3); shot("written", wait: 2); again(); open("Full"); shot("opened-again", wait: 3); here("thousands of strokes")
    }

    /// PDFs in the library that are only read: scrolled, near and far, words, links, one of a hundred heavy pages, one with a password, a damaged one.
    func testNewReader() throws {
        executionTimeAllowance = 1500; begin("sk-ant-demo"); make("Folder", "Physics"); make("Notebook", "Beside"); home(); app.terminate(); Thread.sleep(forTimeInterval: 1); let root = try XCTUnwrap(documents), files = URL(filePath: "/tmp/night/files")
        let links = URL.temporaryDirectory.appending(path: "Links.pdf"), sheet = CGRect(x: 0, y: 0, width: 595, height: 842)
        try UIGraphicsPDFRenderer(bounds: sheet).writePDF(to: links) { context in
            for n in 1...12 { context.beginPage(); let font: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 30)]; ("Reading page \(n) today" as NSString).draw(at: CGPoint(x: 60, y: 90), withAttributes: font); context.cgContext.addDestination("p\(n)" as CFString, at: CGPoint(x: 60, y: 80))
                if n == 1 { ("To page nine" as NSString).draw(at: CGPoint(x: 60, y: 300), withAttributes: font); context.cgContext.setDestination("p9" as CFString, for: CGRect(x: 60, y: 842 - 340, width: 220, height: 40)); ("Out to the web" as NSString).draw(at: CGPoint(x: 60, y: 450), withAttributes: font); context.cgContext.setURL(URL(string: "http://127.0.0.1:8787/")! as CFURL, for: CGRect(x: 60, y: 842 - 490, width: 220, height: 40)) } }
        }
        var all: [[String: Any]] = []
        for (n, one) in [("Links.pdf", links), ("Heavy.pdf", files.appending(path: "Heavy.pdf")), ("Locked.pdf", files.appending(path: "Locked.pdf")), ("Broken.pdf", files.appending(path: "Broken.pdf"))].enumerated() {
            let id = "new-night-\(n)", to = root.appending(path: "Outbox/" + id); try FileManager.default.createDirectory(at: to, withIntermediateDirectories: true); try FileManager.default.copyItem(at: one.1, to: to.appending(path: one.0)); all.append(["id": id, "name": one.0, "type": "application/octet-stream", "version": "", "brief": false])
        }
        let place = root.appending(path: "library.json"); var library = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: place)) as? [String: Any]); library["documents"] = all; try JSONSerialization.data(withJSONObject: library).write(to: place); again(); shot("library", wait: 2)
        func read(_ name: String) -> Bool { let one = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch; guard one.waitForExistence(timeout: 6) else { shot("no-" + name); XCTFail("no file “\(name)”: \(buttons)"); return false }; one.tap(); Thread.sleep(forTimeInterval: 2.5); return true }
        func page(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch }
        func seen(_ text: String) -> Bool { let one = page(text), whole = app.windows.firstMatch.frame; return one.exists && one.frame.intersects(whole.insetBy(dx: 0, dy: 60)) }
        func on(_ one: XCUIElement, _ x: Double, _ y: Double) -> XCUICoordinate { one.coordinate(withNormalizedOffset: CGVector(dx: x / 595, dy: y / 842)) }
        if read("Links") {
            shot("links"); let first = page("Page 1 of 12"); guard first.exists else { return XCTFail("no pages in the viewer") }; on(first, 120, 320).tap(); Thread.sleep(forTimeInterval: 1.5); shot("page-nine"); XCTAssertTrue(seen("Page 9 of 12"), "the link doesn't lead to page 9"); XCTAssertFalse(first.exists && seen("Page 1 of 12"))
            for _ in 0..<20 where !first.exists || first.frame.minY < 40 { app.swipeDown(velocity: .fast); Thread.sleep(forTimeInterval: 0.5) }; Thread.sleep(forTimeInterval: 1.5); note("page 1 at \(first.frame)"); on(first, 100, 108).press(forDuration: 0.8); shot("held", wait: 1); let copy = app.menuItems["Copy"].firstMatch.exists ? app.menuItems["Copy"].firstMatch : app.buttons["Copy"].firstMatch; XCTAssertTrue(copy.exists, "no “Copy” for a held word"); if copy.exists { copy.tap() }; on(first, 90, 108).press(forDuration: 0.7, thenDragTo: on(first, 330, 108), withVelocity: .slow, thenHoldForDuration: 0.2); shot("pulled-on", wait: 1); on(first, 400, 700).tap()
            pinch(0.5, 0.4, from: 0.04, to: 0.3); shot("near-at-once", wait: 0); shot("near", wait: 1.5); pinch(0.5, 0.4, from: 0.04, to: 0.3); shot("nearer", wait: 2); at(0.5, 0.5).doubleTap(); shot("whole-again", wait: 1.5); pinch(0.5, 0.4, from: 0.3, to: 0.05); shot("far", wait: 1.5); XCUIDevice.shared.orientation = .landscapeLeft; shot("lying", wait: 2); XCUIDevice.shared.orientation = .portrait; shot("upright", wait: 2)
            at(0.5, 0.5).doubleTap(); Thread.sleep(forTimeInterval: 1); for _ in 0..<12 where !seen("Page 1 of 12") { app.swipeDown(velocity: .fast) }; Thread.sleep(forTimeInterval: 1); on(first, 120, 470).tap(); Thread.sleep(forTimeInterval: 2); note("after the web link the app is \(app.state.rawValue)"); shot("web"); app.activate(); Thread.sleep(forTimeInterval: 1); tap("Close")
        }
        if read("Heavy") { for n in 0..<12 { app.swipeUp(velocity: .fast); if n % 3 == 0 { let since = Date.now; _ = app.buttons["Close"].firstMatch.exists; note("heavy \(n): answers after \(String(format: "%.1f", -since.timeIntervalSinceNow)) s"); shot("heavy-\(n)", wait: 0) } }; shot("heavy-rest", wait: 4); pinch(0.5, 0.5, from: 0.05, to: 0.3); shot("heavy-near", wait: 4); tap("Close"); for _ in 0..<5 { _ = read("Heavy"); app.swipeUp(velocity: .fast); tap("Close"); Thread.sleep(forTimeInterval: 0.8) } }
        if read("Locked") { shot("locked"); let field = app.secureTextFields.firstMatch; if field.waitForExistence(timeout: 3) { field.tap(); field.typeText("secret\n"); shot("unlocked", wait: 2) } else { XCTFail("nobody asks for the password") }; tap("Close") }
        if read("Broken") { shot("broken"); XCTAssertTrue(says("can't be opened", 3), "a damaged file says nothing"); if app.buttons["Close"].firstMatch.exists { tap("Close") } else { clear() } }; here("the viewer for PDFs")
    }

    /// In a notebook from a PDF every page becomes sharp within a moment, however it was turned and zoomed.
    func testNewSharpPages() {
        executionTimeAllowance = 1200; begin("sk-ant-demo", ["-import", "/tmp/night/files/Homework 3.pdf"]); choose(); Thread.sleep(forTimeInterval: 2); if !any("home").exists { open("Homework 3") }; func turn(_ back: Bool = false) { touch([[(back ? 0.2 : 0.8, 0.5), (back ? 0.8 : 0.2, 0.5)], [(back ? 0.2 : 0.8, 0.58), (back ? 0.8 : 0.2, 0.58)]], seconds: 0.12) }
        shot("first"); turn(); shot("second-at-once", wait: 0); shot("second", wait: 1.2); turn(); shot("third", wait: 1.2); turn(true); turn(true); shot("back", wait: 1.2); pinch(0.4, 0.3, from: 0.04, to: 0.3); shot("near", wait: 1.5); pinch(0.4, 0.3, from: 0.04, to: 0.3); shot("nearest", wait: 1.5); for n in 0..<4 { touch([[(0.7, 0.6), (0.3, 0.4)], [(0.8, 0.6), (0.4, 0.4)]], seconds: 0.3); shot("moved-\(n)", wait: 1.2) }; word(0.3, 0.3, 0.3); shot("ink", wait: 1); pinch(0.5, 0.5, from: 0.35, to: 0.04); shot("far", wait: 1.5); pinch(0.5, 0.5, from: 0.3, to: 0.04); shot("farthest", wait: 1.5)
        XCUIDevice.shared.orientation = .landscapeLeft; shot("lying", wait: 2); XCUIDevice.shared.orientation = .portrait; shot("upright", wait: 2); any("count").tap(); shot("overview", wait: 2); if any("overview-3").exists { any("overview-3").tap() }; shot("chosen", wait: 1.5); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 3); app.activate(); shot("came-back", wait: 1.5); home(); open("Homework 3"); shot("opened-again", wait: 1.5); here("sharp pages")
    }

    /// A notebook that was closed gives its pages back after two seconds. Whoever comes back finds them, can write and take it back.
    func testNewThereAndBack() {
        executionTimeAllowance = 1500; begin("sk-ant-demo"); again(["-import", "/tmp/night/files/Homework 3.pdf"]); choose(); Thread.sleep(forTimeInterval: 2); if any("home").exists { home() }; make("Notebook", "One"); word(0.2, 0.3, 0.4); tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.2); word(0.2, 0.5, 0.4); home(); make("Notebook", "Two"); word(0.2, 0.4, 0.4); Thread.sleep(forTimeInterval: 1.5)
        func go(_ name: String) { let one = app.buttons.matching(NSPredicate(format: "identifier == 'tab' AND label == %@", name)).firstMatch; if one.exists { one.tap(); Thread.sleep(forTimeInterval: 1) } else { note("no tab “\(name)”"); home(); open(name) } }
        func writes(_ name: String, _ what: String) { let before = book(name)?.bytes ?? 0; word(0.3, 0.75, 0.2); Thread.sleep(forTimeInterval: 1.8); let then = book(name)?.bytes ?? 0; XCTAssertGreaterThan(then, before, "\(what): nothing can be written"); tap("Undo"); Thread.sleep(forTimeInterval: 1.8); XCTAssertEqual(book(name)?.bytes ?? 0, before, accuracy: 60, "\(what): undo doesn't take it back") }
        for (n, wait) in [0.3, 1.2, 1.9, 2.1, 4, 8].enumerated() { go("One"); Thread.sleep(forTimeInterval: wait); shot("one-\(n)", wait: 0.2); writes("One", "back in One after \(wait) s"); go("Two"); Thread.sleep(forTimeInterval: wait); shot("two-\(n)", wait: 0.2); writes("Two", "back in Two after \(wait) s") }
        go("One"); touch([[(0.3, 0.6), (0.8, 0.6)], [(0.3, 0.7), (0.8, 0.7)]], seconds: 0.25); shot("one-turned", wait: 1.2); go("Homework 3"); shot("printed", wait: 1.5); go("Two"); Thread.sleep(forTimeInterval: 4); go("Homework 3"); shot("printed-again", wait: 1.5); writes("Homework 3", "the printed one")
        // With something open in it, so that the system may keep it.
        for what in ["Page", "Share"] { tap(what); Thread.sleep(forTimeInterval: 0.6); at(0.5, 0.9).tap(); Thread.sleep(forTimeInterval: 0.6) }; any("tool-text").tap(); at(0.4, 0.5).tap(); Thread.sleep(forTimeInterval: 1); if app.keyboards.firstMatch.exists { app.typeText("Words") }; go("One"); Thread.sleep(forTimeInterval: 4); go("Homework 3"); shot("after-the-keyboard", wait: 1); any("tool-pen").tap(); writes("Homework 3", "after the keyboard")
        for _ in 0..<12 { home(); button(from: "One").tap(); Thread.sleep(forTimeInterval: Double.random(in: 0.2...2.4)) }; Thread.sleep(forTimeInterval: 3); shot("many-times"); writes("One", "after twelve times"); note("books: \(books.map { "\($0.name): \($0.pages.count) pages, \($0.bytes)" })"); again(); open("One"); shot("started-again", wait: 1.5); here("there and back")
    }

    /// A small window is open while the iPad is turned, the app is left or its window gets another size. Since iPadOS 18.1 that closes apps.
    func testNewOpenWindows() {
        executionTimeAllowance = 1500; drive("do=campus&valid=1&down=0&many=0&slow=0&graded=0&slides=0"); begin("sk-ant-demo", Self.campus); XCTAssertTrue(says("Homework", 12)); var closed: [String] = []
        func live(_ what: String, _ n: Int) {
            // On a busy Mac an app that comes back takes its time to be in front. Only one that isn't there any more has closed.
            Thread.sleep(forTimeInterval: 1); if app.wait(for: .runningForeground, timeout: 10) { return }
            let state = app.state; if state == .notRunning { closed.append("\(what), \(n)") } else { note("\(what), \(n): not in front after 11 s, but there (\(state.rawValue))") }
            again(); if what != "homework" { open("Small") }
        }
        func shake(_ what: String, _ opens: () -> Void) {
            for n in 0..<2 {
                opens(); if n == 0 { shot(what + "-open", wait: 0.6) }; XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5); if n == 0 { shot(what + "-lying", wait: 0.3) }; live(what, 1); XCUIDevice.shared.orientation = .portrait; live(what, 2); opens()
                XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 2); app.activate(); live(what, 3); if n == 0 { shot(what + "-came-back", wait: 0.3) }; opens(); XCUIDevice.shared.orientation = .landscapeRight; Thread.sleep(forTimeInterval: 0.3); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 1.5); XCUIDevice.shared.orientation = .portrait; app.activate(); live(what, 4)
                at(0.5, 0.93).tap(); Thread.sleep(forTimeInterval: 0.8)
            }
            note("\(what): closed so far \(closed)")
        }
        let work = row("Homework 5"); shake("homework") { if !app.buttons["Open as notebook"].firstMatch.exists, work.exists, work.isHittable { work.tap(); Thread.sleep(forTimeInterval: 1) } }
        make("Notebook", "Small"); ask("Put the tape, stickers, timer, speech to text, colours and widths in the bar"); home(); open("Small"); note("bar: \(buttons)")
        for name in ["Stickers", "Timer"] { let one = app.buttons[name].firstMatch; guard one.waitForExistence(timeout: 3) else { XCTFail("no “\(name)” in the bar"); continue }; shake(name.lowercased()) { if app.popovers.count == 0, one.exists, one.isHittable { one.tap(); Thread.sleep(forTimeInterval: 1) } } }
        shake("paper") { if app.popovers.count == 0, app.buttons["Page"].firstMatch.exists, app.buttons["Page"].firstMatch.isHittable { tap("Page"); let paper = app.buttons["Paper"].firstMatch; if paper.waitForExistence(timeout: 2) { paper.tap(); Thread.sleep(forTimeInterval: 1) } else { note("no “Paper”: \(buttons)"); at(0.5, 0.93).tap() } } }
        word(0.3, 0.7, 0.3); shot("end", wait: 1); XCTAssertEqual(closed, [], "the app closed"); here("small windows")
    }

    /// The instructions of a course take letters, also with the Tab key, and stay.
    func testNewSyllabus() {
        begin("sk-ant-demo"); make("Folder", "Physics"); open("Physics"); let one = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Instructions'")).firstMatch; guard one.waitForExistence(timeout: 4) else { shot("menu"); return XCTFail("no way to the instructions") }
        one.tap(); let field = any("instructions"); guard field.waitForExistence(timeout: 5) else { shot("no-field"); return XCTFail("no field for instructions") }; field.tap(); Thread.sleep(forTimeInterval: 0.6); app.typeText("Explain in English.\nUse only what we proved."); shot("typed"); XCTAssertTrue((field.value as? String ?? "").contains("we proved"), "the field doesn't take letters: \(field.value ?? "")"); if app.buttons["Done"].firstMatch.exists { tap("Done") } else { tap("Save") }; Thread.sleep(forTimeInterval: 1); XCTAssertNotNil(try? app.snapshot(), "the app closed"); again(); open("Physics"); one.tap(); XCTAssertTrue(field.waitForExistence(timeout: 5)); XCTAssertTrue((field.value as? String ?? "").contains("we proved"), "the instructions aren't kept"); shot("kept"); here("the instructions")
    }

    // MARK: On an iPhone

    /// While the keyboard is up a note gets another size, and the iPad is turned. The note keeps its size and its words, and the words stay in it.
    func testNewWhileWriting() {
        begin(); make("Notebook", "Notes"); let corner = size, field = app.textViews["words"].firstMatch
        func note() -> (box: CGRect, words: String) { laid("Notes").first { $0["kind"] as? String == "note" }.map { (box($0), $0["words"] as? String ?? "") } ?? (.zero, "") }
        func beside() { at(0.9, 0.16).tap(); Thread.sleep(forTimeInterval: 1.2) }
        func inside(_ what: String) { guard field.exists, corner.exists else { shot("lost-" + what.filter(\.isLetter)); return XCTFail("\(what): field \(field.exists), corner \(corner.exists)") }; let words = field.frame, end = corner.frame; self.note("\(what): words \(words), corner \(end)"); XCTAssertLessThan(words.maxX, end.maxX + 6, "\(what): the words stand beside the note"); XCTAssertGreaterThan(words.maxX, end.minX - 80, "\(what): the words keep their old width"); XCTAssertLessThan(words.minY, end.midY, "\(what): the words stand below the note") }
        any("tool-note").tap(); line((0.2, 0.25), (0.45, 0.35), .slow); guard app.keyboards.firstMatch.waitForExistence(timeout: 5) else { shot("no-keyboard"); return XCTFail("no keyboard for a new note") }
        app.typeText("Hello"); shot("typed"); beside(); let first = note(); self.note("first \(first)"); XCTAssertEqual(first.words, "Hello")
        at(0.32, 0.3).tap(); Thread.sleep(forTimeInterval: 1); if !app.keyboards.firstMatch.exists { at(0.32, 0.3).tap(); Thread.sleep(forTimeInterval: 1.2) }; guard app.keyboards.firstMatch.exists, corner.exists else { shot("not-in-it"); return XCTFail("a tap doesn't lead into the note, corner \(corner.exists)") }
        inside("before"); let from = share(corner); line2(from, (from.0 + 0.2, from.1 + 0.08)); shot("larger"); inside("larger"); if app.keyboards.firstMatch.exists { app.typeText(" again") }; shot("typed-again"); beside(); let second = note(); self.note("second \(second)"); shot("beside")
        XCTAssertGreaterThan(second.box.width, first.box.width + 60, "the note jumped back to its old size"); XCTAssertTrue(second.words.contains("again") && second.words.contains("Hello"), "words are lost: \(second.words)")
        at(0.32, 0.3).tap(); Thread.sleep(forTimeInterval: 1); if !app.keyboards.firstMatch.exists { at(0.32, 0.3).tap(); Thread.sleep(forTimeInterval: 1.2) }
        XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 2); shot("lying"); inside("lying"); if app.keyboards.firstMatch.exists { app.typeText(" turned") }; shot("lying-typed"); inside("lying, typed"); XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 2); shot("upright"); inside("upright"); beside(); let third = note(); self.note("third \(third)")
        XCTAssertTrue(third.words.contains("turned"), "what was typed on the turned iPad is lost: \(third.words)"); XCTAssertEqual(third.box.width, second.box.width, accuracy: 2); here("writing in a note")
    }

    /// A long line is typed and pulled at its edge while the keyboard is up. Its letters keep their size.
    func testNewTextWhileWriting() {
        begin(); make("Notebook", "Words"); any("tool-text").tap(); at(0.3, 0.3).tap(); guard app.keyboards.firstMatch.waitForExistence(timeout: 5) else { shot("no-keyboard"); return XCTFail("no keyboard for words") }
        func text() -> (box: CGRect, letters: Double, words: String) { laid("Words").first { $0["kind"] as? String == "text" }.map { (box($0), ($0["letters"] as? NSNumber)?.doubleValue ?? 0, $0["words"] as? String ?? "") } ?? (.zero, 0, "") }
        app.typeText("A"); at(0.9, 0.6).tap(); Thread.sleep(forTimeInterval: 1.2); let first = text(); note("first \(first)"); at(0.305, 0.305).tap(); Thread.sleep(forTimeInterval: 1); if !app.keyboards.firstMatch.exists { at(0.305, 0.305).tap(); Thread.sleep(forTimeInterval: 1.2) }
        guard app.keyboards.firstMatch.exists else { shot("not-in-it"); return XCTFail("a tap doesn't lead into the words") }; app.typeText(" long line of words to pull"); shot("typed"); let corner = size; guard corner.exists else { return XCTFail("nothing is in the hand") }
        let from = share(corner); line2(from, (from.0 + 0.1, from.1 + 0.08)); shot("pulled"); if app.keyboards.firstMatch.exists { app.typeText(" more") } else { note("the keyboard went away") }; shot("typed-again"); at(0.9, 0.6).tap(); Thread.sleep(forTimeInterval: 1.2); let last = text(); note("last \(last)"); shot("beside")
        XCTAssertGreaterThan(last.letters, first.letters * 1.1, "the words jumped back to their old size"); XCTAssertTrue(last.words.contains("A") && last.words.contains("pull"), "words are lost: \(last.words)"); here("words pulled while writing")
    }

    /// The corner of what is in the hand. Older builds call it after a picture.
    private var size: XCUIElement { any("holder.size").exists ? any("holder.size") : any("Size of the picture") }
    private func noted(_ name: String) -> String { laid(name).first { $0["kind"] as? String == "note" }?["words"] as? String ?? "none" }
    /// Taps until the keyboard is there: the first tap takes a note into the hand, the second leads into it.
    private func into(_ x: Double, _ y: Double) -> Bool { for _ in 0..<3 where !app.keyboards.firstMatch.exists { at(x, y).tap(); Thread.sleep(forTimeInterval: 1.2) }; return app.keyboards.firstMatch.exists }
    /// The app ends while the keyboard is still up. What was typed is kept.
    func testNewTypedAndGone() {
        begin(); make("Notebook", "Gone"); any("tool-note").tap(); line((0.2, 0.25), (0.5, 0.35), .slow); guard app.keyboards.firstMatch.waitForExistence(timeout: 5) else { shot("no-keyboard"); return XCTFail("no keyboard for a new note") }
        app.typeText("First words"); Thread.sleep(forTimeInterval: 2); app.terminate(); again(); XCTAssertEqual(noted("Gone"), "First words", "words typed two seconds before the end are lost"); open("Gone"); shot("first", wait: 1)
        any("tool-note").tap(); guard into(0.35, 0.3) else { shot("not-in-it"); return XCTFail("no way into the note") }; app.typeText(" second"); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 2); app.terminate(); again(); let now = noted("Gone"); note("after leaving: \(now)"); XCTAssertTrue(now.contains("second") && now.contains("First words"), "words typed right before leaving are lost: \(now)"); open("Gone"); shot("second", wait: 1)
        any("tool-note").tap(); guard into(0.35, 0.3) else { return XCTFail("no way into the note") }; app.typeText(" third"); tap("Home"); Thread.sleep(forTimeInterval: 2); XCTAssertTrue(noted("Gone").contains("third"), "words are lost on the way home: \(noted("Gone"))"); here("typed and gone")
    }
    // Apple's keyboard has buttons of the same names, and its first one brings a page of hints that covers everything.
    private func bar(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@ AND NOT (identifier BEGINSWITH 'assistant')", name)).firstMatch }
    private func ours(_ name: String) { if bar(name).waitForExistence(timeout: 5) { bar(name).tap() } else { shot("no-\(name)"); XCTFail("no button \(name) in the bar") } }
    /// Undo with the keyboard up takes back only what was typed, and redo brings it back.
    func testNewUndoWhileTyping() {
        begin(); make("Notebook", "Undo"); any("tool-note").tap(); line((0.2, 0.25), (0.5, 0.35), .slow); guard app.keyboards.firstMatch.waitForExistence(timeout: 5) else { shot("no-keyboard"); return XCTFail("no keyboard for a new note") }
        app.typeText("First"); at(0.9, 0.6).tap(); Thread.sleep(forTimeInterval: 1.5); XCTAssertEqual(noted("Undo"), "First"); guard into(0.35, 0.3) else { shot("not-in-it"); return XCTFail("no way into the note") }
        app.typeText(" more"); let typed = (app.textViews["words"].value as? String) ?? ""; note("typed: \(typed)"); for wait in [0.2, 2.5] { Thread.sleep(forTimeInterval: wait)
            ours("Undo"); shot("undone-\(wait)", wait: 1); XCTAssertEqual(noted("Undo"), "First", "undo took back something else, after \(wait) s"); ours("Redo"); shot("redone-\(wait)", wait: 1); let back = noted("Undo"); XCTAssertEqual(back, typed, "redo doesn't bring the words back, after \(wait) s")
            at(0.9, 0.6).tap(); Thread.sleep(forTimeInterval: 1); ours("Undo"); Thread.sleep(forTimeInterval: 1); guard noted("Undo") == "First", into(0.35, 0.3) else { note("not back at the beginning: \(noted("Undo"))"); break }; app.typeText(" more") }
        here("undo while typing")
    }

    /// The app stands still while a notebook slides in. Afterwards one tap has to lead out of it.
    /// What opens the pages of a notebook. A narrow iPhone has only the number of the page.
    private var overview: XCUIElement { let one = app.buttons["Pages"].firstMatch; return UIDevice.current.userInterfaceIdiom == .pad || one.exists || !any("count").exists ? one : any("count") }
    private func heldUp(_ rounds: Int) {
        executionTimeAllowance = 2400; begin("sk-ant-demo"); let phone = UIDevice.current.userInterfaceIdiom == .phone, file = ["-import", "/tmp/night/files/Homework 3.pdf"]
        again(file); choose(); Thread.sleep(forTimeInterval: 2); again()
        func way() -> XCUIElement { phone && !any("home").exists ? app.buttons["Back"].firstMatch : any("home") }
        func inside() -> Bool { overview.exists }
        var second: [String] = [], never: [String] = [], first = 0, lost = 0
        for round in 0..<rounds {
            let kind = round % 4 == 0 && phone ? 1 : round % 4, after = [0.3, 0.7, 1.0, 1.3, 1.7][round % 5], long = [3.0, 6.0][round / 5 % 2], busy = round / 4 % 2 == 1
            let what = "\(["made", "opened", "opened and left at once", "opened from the question"][kind]), \(busy ? "the Mac busy" : "still") for \(long) s after \(after) s"
            func hold() { if busy { drive("load=60&long=\(long + after)") } else { drive("stop=\(long)&after=\(after)") } }
            switch kind {
            case 0: tap("Add"); tap("Notebook"); let field = app.textFields["new-name"].firstMatch; if field.waitForExistence(timeout: 6) { field.tap(); field.typeText("Held \(round)") }; let go = app.buttons["Create"].firstMatch; _ = go.waitForExistence(timeout: 4); hold(); go.tap()
            case 3: again(file); let it = app.buttons["Open it"].firstMatch; guard it.waitForExistence(timeout: 10) else { shot("no-question-\(round)"); again(); continue }; hold(); it.tap()
            default: let one = button(from: "Homework 3"); guard one.waitForExistence(timeout: 8) else { shot("no-notebook-\(round)"); again(); continue }; hold(); one.tap()
            }
            Thread.sleep(forTimeInterval: after + long + (kind == 2 ? 0.2 : 2.5))
            guard overview.waitForExistence(timeout: 15) else { lost += 1; note("round \(round), \(what): no notebook came"); shot("none-\(round)"); again(); continue }
            if round < 4 { shot("in-\(round)", wait: 0) }; way().tap(); Thread.sleep(forTimeInterval: 3.5); if !inside() { first += 1; continue }
            shot("still-here-\(round)"); way().tap(); Thread.sleep(forTimeInterval: 3.5); if !inside() { second.append("\(round): \(what)"); continue }
            shot("never-\(round)"); never.append("\(round): \(what)"); at(0.5, 0.6).tap(); tap("Pages"); shot("never-\(round)-pages", wait: 1); again()
        }
        note("out at the first tap \(first) times, at the second \(second), never \(never), no notebook \(lost) times"); XCTAssertLessThan(lost, rounds / 3, "most notebooks didn't come, so this says nothing"); XCTAssertEqual(never, [], "no way out of a notebook any more"); XCTAssertEqual(second, [], "only the second tap led out"); here("a notebook that came while the app stood still")
    }
    func testNewHeldUp() { heldUp(24) }
    func testPhoneHeldUp() throws { try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "only on an iPhone"); heldUp(24) }

    /// The name of the notebook stands right beside the arrow back. Its menu is opened and closed again, and the notebook stays.
    func testPhoneName() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "only on an iPhone")
        begin(); again(["-import", "/tmp/night/files/Homework 3.pdf"]); choose(); let pages = overview; XCTAssertTrue(pages.waitForExistence(timeout: 8), "the notebook didn't open")
        for lying in [false, true] {
            XCUIDevice.shared.orientation = lying ? .landscapeLeft : .portrait; Thread.sleep(forTimeInterval: 1.5)
            for place in [0.5, 0.08, 0.3] {
                let name = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Homework 3'")).firstMatch; guard name.exists else { shot("no-name"); XCTFail("no name in the bar: \(buttons)"); break }
                note("\(lying ? "lying" : "upright"): the name is at \(name.frame)"); name.coordinate(withNormalizedOffset: CGVector(dx: place, dy: 0.5)).tap(); Thread.sleep(forTimeInterval: 3); shot("menu-\(lying ? "lying" : "upright")-\(place)")
                at(0.5, 0.9).tap(); Thread.sleep(forTimeInterval: 3); XCTAssertTrue(pages.exists, "the notebook was left by itself")
            }
        }
        XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 1); home(); XCTAssertFalse(pages.exists, "the arrow doesn't lead out"); here("the name of a notebook")
    }

    /// A window is thrown down, and while it still closes a finger swipes back from the edge. After that the app has to hear fingers as before.
    func testPhoneSwipesBack() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "only on an iPhone")
        begin(); again(["-import", "/tmp/night/files/Homework 3.pdf"]); choose(); let pages = overview; guard pages.waitForExistence(timeout: 6) else { return XCTFail("no overview on an iPhone: \(buttons)") }
        var left = 0, stayed = 0, shut = 0
        for round in 0..<40 {
            if !pages.exists { let one = button(from: "Homework 3"); guard one.waitForExistence(timeout: 6) else { shot("lost-\(round)"); return XCTFail("round \(round): neither in the notebook nor at home") }; one.tap(); guard pages.waitForExistence(timeout: 6) else { shot("deaf-\(round)"); return XCTFail("round \(round): a tap on the notebook does nothing any more") }; Thread.sleep(forTimeInterval: 0.8) }
            pages.tap(); Thread.sleep(forTimeInterval: 1.2); if pages.isHittable { shot("deaf-\(round)"); return XCTFail("round \(round): a tap on “Pages” does nothing any more") }; if round == 0 { shot("window") }
            let top = app.sheets.firstMatch.exists ? Double(app.sheets.firstMatch.frame.minY / app.windows.firstMatch.frame.height) + 0.015 : 0.53
            touch([[(0.5, top), (0.5, min(top + 0.7, 0.97))], [(0.004, 0.3), (0.85, 0.3)]], seconds: 0.18, late: 0.18 + [0.03, 0.08, 0.13, 0.2, 0.3][round % 5]); Thread.sleep(forTimeInterval: 1.3); if round < 5 { shot("after-\(round)") }
            if !pages.exists { left += 1 } else if pages.isHittable { stayed += 1 } else { shut += 1; shot("still-open-\(round)"); at(0.5, top).press(forDuration: 0.05, thenDragTo: at(0.5, 0.97)); Thread.sleep(forTimeInterval: 1.2) }
        }
        note("swiped back while a window closed: \(left) times at home, \(stayed) times in the notebook, \(shut) times the window was still open"); here("swiping back")
    }

    // MARK: Build 243

    /// One's own handwriting. Lines that are no letters make it ask once more, and it never hangs.
    func testNewWriteLikeMe() {
        executionTimeAllowance = 1800; begin("sk-ant-demo"); settings("Handwriting"); shot("handwriting", wait: 1); let way = any("own.hand"); for _ in 0..<5 where !way.exists { app.swipeUp(velocity: .slow) }; guard way.waitForExistence(timeout: 4) else { return XCTFail("no “Write like me”") }; way.tap(); shot("languages", wait: 1)
        let next = app.buttons.matching(identifier: "sample.next").firstMatch; func rows() -> [XCUIElement] { app.descendants(matching: .any).matching(identifier: "sample.row").allElementsBoundByIndex }
        func start(_ language: String) -> Bool { let one = any("sample." + language); for _ in 0..<3 where !one.isHittable { app.swipeUp(velocity: .slow) }; one.tap(); Thread.sleep(forTimeInterval: 1.2); return !rows().isEmpty }
        func stroke(_ row: XCUIElement, _ a: (Double, Double), _ b: (Double, Double)) { let f = row.frame, size = app.windows.firstMatch.frame.size; touch([[(Double((f.minX + f.width * a.0) / size.width), Double((f.minY + f.height * a.1) / size.height)), (Double((f.minX + f.width * b.0) / size.width), Double((f.minY + f.height * b.1) / size.height))]], seconds: 0.08) }
        func out() { for _ in 0..<4 where next.exists || app.buttons["Cancel"].firstMatch.exists { for name in ["Cancel", "Back"] where app.buttons[name].firstMatch.exists { let one = app.navigationBars.buttons[name].exists ? app.navigationBars.buttons[name].firstMatch : app.buttons[name].firstMatch; one.tap(); Thread.sleep(forTimeInterval: 0.8); break } } }
        func go(_ what: String) -> Bool { guard next.isEnabled else { shot("not-enabled-" + what); XCTFail("\(what): what was written doesn't count"); return false }; next.tap(); Thread.sleep(forTimeInterval: 0.8); return true }
        // Left at once, and with something in it.
        guard start("en") else { shot("no-rows"); return XCTFail("no rows to write in") }; shot("rows"); XCTAssertFalse(next.isEnabled, "one gets on without writing"); stroke(rows()[0], (0.1, 0.3), (0.3, 0.7)); shot("one-line"); out(); XCTAssertFalse(next.exists, "“Cancel” doesn't lead out"); _ = start("he"); shot("hebrew"); out()
        // Dashes and dots instead of letters; the iPad is turned in between.
        func fill(_ name: String, _ write: (XCUIElement, Int, Int) -> Void) -> Bool {
            for step in 0..<12 {
                let all = rows(); guard !all.isEmpty else { break }
                for n in all.indices { let row = rows()[n]; if !row.isHittable { app.swipeUp(velocity: .slow) }; write(row, n, step); Thread.sleep(forTimeInterval: 0.4)
                    // Every row with something in it has a cross.
                    let crosses = app.buttons.matching(NSPredicate(format: "label == 'Clear' OR (label == 'Undo' AND enabled == true)")).count; if crosses < n + 1 { note("\(name) \(step): row \(n) is empty after writing (\(crosses) crosses), its place \(row.frame), now \(rows()[n].frame)"); shot("empty-\(step)-\(n)"); write(rows()[n], n, step); Thread.sleep(forTimeInterval: 0.4); note("written once more: \(app.buttons.matching(NSPredicate(format: "label == 'Clear' OR (label == 'Undo' AND enabled == true)")).count) crosses") } }
                shot("\(name)-\(step)", wait: 0.4); if step == 1, name == "dashes" { XCUIDevice.shared.orientation = .landscapeLeft; shot("lying", wait: 1.5); XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 1.5) }
                let last = next.label == "Finish"; guard go("\(name) \(step)") else { return false }; if !last { continue }
                let since = Date.now; while !next.exists, !app.navigationBars.buttons["Done"].exists, -since.timeIntervalSinceNow < 240 { Thread.sleep(forTimeInterval: 0.5) }; note("\(name): \(String(format: "%.1f", -since.timeIntervalSinceNow)) s after “Finish”, asks again \(says("Once more", 1)), rows \(rows().count)"); shot("\(name)-learned"); here(name)
                XCTAssertTrue(next.exists || app.navigationBars.buttons["Done"].exists, "\(name): it is still learning after four minutes"); return app.navigationBars.buttons["Done"].exists
            }
            return false
        }
        _ = start("en"); _ = fill("dashes") { row, n, _ in if n % 2 == 0 { stroke(row, (0.1, 0.5), (0.8, 0.5)) } else { stroke(row, (0.5, 0.5), (0.505, 0.5)) } }; out(); XCTAssertFalse(next.exists, "no way out after learning"); if app.navigationBars.buttons["Done"].exists, rows().isEmpty { shot("where") }
        // A line for every letter, and one for every word: that can be told apart.
        _ = start("en")
        let good = fill("letters") { row, n, step in
            let singles = [[13, 13, 13, 13], [10, 15]]
            if step < 2, n < singles[step].count { let many = singles[step][n]; for k in 0..<many { let x = (Double(k) + 0.5) / Double(many); stroke(row, (x - 0.008, 0.25), (x + 0.008, 0.65)) } }
            else { for k in 0..<[9, 8, 8, 8][min(n, 3)] { let x = 0.04 + Double(k) * 0.1; stroke(row, (x, 0.4), (x + 0.05, 0.62)) } }
        }
        note("a hand came of it: \(good)"); if good { shot("hand"); app.navigationBars.buttons["Done"].tap(); Thread.sleep(forTimeInterval: 1); shot("kept") } else { out() }
        let finishes = app.switches.firstMatch; note("“Finish my lines” is there: \(finishes.exists)")
        if good, finishes.exists {
            finishes.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); shot("finishes", wait: 1); again(["-withkey", "sk-ant-wrong"]); make("Notebook", "Lines"); for n in 0..<4 { word(0.15, 0.25 + Double(n) * 0.06, 0.4); Thread.sleep(forTimeInterval: 2.5) }; shot("wrote-on", wait: 2); XCTAssertFalse(app.alerts.firstMatch.exists, "an alert while writing"); XCTAssertGreaterThan(book("Lines")?.bytes ?? 0, 0); home()
            settings("Handwriting"); for _ in 0..<5 where !way.exists { app.swipeUp(velocity: .slow) }; way.tap(); Thread.sleep(forTimeInterval: 1); any("sample.en").press(forDuration: 1.2); shot("menu"); if app.buttons["Delete"].firstMatch.exists { app.buttons["Delete"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1); let sure = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).allElementsBoundByIndex.last; sure?.tap(); shot("deleted", wait: 1); XCTAssertFalse(app.switches.firstMatch.exists, "the handwriting is still there") } else { XCTFail("it can't be deleted") }
        }
        here("one's own handwriting")
    }

    /// Drawn, and the app left in the same moment: the cover shows it.
    func testNewCoverAfterLeaving() {
        begin(); make("Notebook", "Blank"); home(); make("Notebook", "Cover"); Thread.sleep(forTimeInterval: 2); for n in 0..<8 { word(0.15, 0.2 + Double(n) * 0.08, 0.7) }; XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 5); app.activate(); Thread.sleep(forTimeInterval: 1.5); shot("back"); home(); shot("cover", wait: 1.5)
        func dark(_ one: XCUIElement) -> Int {
            guard let image = one.screenshot().image.cgImage, let data = image.dataProvider?.data as Data? else { return -1 }; let step = image.bitsPerPixel / 8; var n = 0
            for y in stride(from: image.height / 10, to: image.height * 6 / 10, by: 2) { for x in stride(from: image.width / 5, to: image.width * 4 / 5, by: 2) { let i = y * image.bytesPerRow + x * step; if i + 2 < data.count, data[i] < 190, data[i + 1] < 190, data[i + 2] < 190 { n += 1 } } }; return n
        }
        let none = dark(button(from: "Blank")), one = button(from: "Cover"), ink = dark(one); note("dark places on the cover: \(ink), on a blank one \(none)"); XCTAssertGreaterThan(ink, none + 30, "the cover has no ink")
        open("Cover"); for n in 0..<4 { word(0.2, 0.84 + Double(n) * 0.03, 0.5) }; XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 4); app.terminate(); again(); shot("ended", wait: 2); XCTAssertGreaterThan(dark(button(from: "Cover")), none + 30, "the cover lost its ink"); here("the cover")
    }

    /// Thrown away right after typing, another tool, a photo right after typing; and back with undo.
    func testNewRightAfterTyping() {
        begin(); make("Notebook", "Right"); any("tool-note").tap(); line((0.2, 0.25), (0.5, 0.35), .slow); guard app.keyboards.firstMatch.waitForExistence(timeout: 5) else { shot("no-keyboard"); return XCTFail("no keyboard for a new note") }
        app.typeText("Keep me"); let bin = app.buttons.matching(NSPredicate(format: "label == 'Delete' OR label BEGINSWITH 'Delete the'")).firstMatch; guard bin.exists else { shot("no-bin"); note("buttons: \(buttons)"); return XCTFail("no bin beside the note") }; bin.tap(); shot("thrown", wait: 1); XCTAssertEqual(noted("Right"), "none", "the note is still there"); ours("Undo"); shot("undone", wait: 1); XCTAssertEqual(noted("Right"), "Keep me", "undo doesn't bring the note back with its words"); ours("Redo"); Thread.sleep(forTimeInterval: 1); XCTAssertEqual(noted("Right"), "none"); ours("Undo"); Thread.sleep(forTimeInterval: 1)
        // Another tool puts it down, and the next line is ink and doesn't carry it.
        XCTAssertTrue(into(0.35, 0.3), "no way into the note"); app.typeText(" too"); any("tool-pen").tap(); Thread.sleep(forTimeInterval: 1); XCTAssertFalse(app.keyboards.firstMatch.exists, "the keyboard stays with the pen"); let bytes = book("Right")?.bytes ?? 0, before = laid("Right").first.map { box($0) } ?? .zero; word(0.25, 0.3, 0.2); shot("written-over", wait: 1.5); XCTAssertGreaterThan(book("Right")?.bytes ?? 0, bytes, "the pen doesn't write over the note"); XCTAssertEqual(laid("Right").first.map { box($0) } ?? .zero, before, "the pen carried the note"); XCTAssertTrue(noted("Right").contains("too"))
        // A photo in the same moment.
        any("tool-note").tap(); XCTAssertTrue(into(0.35, 0.3)); app.typeText(" photo"); tap("Insert"); tap("Choose a photo"); let all = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")); if all.firstMatch.waitForExistence(timeout: 20) { Thread.sleep(forTimeInterval: 1); all.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); shot("photo", wait: 3) } else { note("no photos here"); clear() }
        here("a photo right after typing"); XCTAssertTrue(noted("Right").contains("photo"), "the words are lost: \(noted("Right"))"); for _ in 0..<12 where bar("Undo").isEnabled { ours("Undo"); Thread.sleep(forTimeInterval: 0.3) }; shot("all-undone", wait: 1); for _ in 0..<12 where bar("Redo").isEnabled { ours("Redo"); Thread.sleep(forTimeInterval: 0.3) }; shot("all-redone", wait: 1); XCTAssertTrue(noted("Right").contains("photo"), "redo doesn't bring the words back: \(noted("Right"))"); here("undo and redo")
    }

    /// The last rows of the settings: nothing can be bought, the test page opens and closes, counting can be switched off.
    func testNewLastRows() {
        begin("sk-ant-demo"); settings(); for _ in 0..<7 { app.swipeUp(velocity: .fast) }; shot("end-of-the-settings", wait: 1); note("rows: \(buttons)")
        let bump = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Bump test'")).firstMatch; if bump.exists { for n in 0..<3 { bump.tap(); shot("bump-\(n)", wait: 1.5); _ = allow(true); if n == 1 { XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 1.5); app.activate(); _ = app.wait(for: .runningForeground, timeout: 20); Thread.sleep(forTimeInterval: 1) }; here("the test page"); app.navigationBars.buttons.firstMatch.tap(); Thread.sleep(forTimeInterval: 1) } } else { XCTFail("no “Bump test”") }
        let counts = app.switches.matching(NSPredicate(format: "label CONTAINS[c] 'count' OR label CONTAINS[c] 'feature' OR label CONTAINS[c] 'statistic'")).firstMatch; for _ in 0..<4 where !counts.exists { app.swipeDown(velocity: .slow) }; if counts.exists { let was = counts.value as? String; counts.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); Thread.sleep(forTimeInterval: 0.8); shot("counting"); XCTAssertNotEqual(counts.value as? String, was, "the switch for counting doesn't move") } else { shot("no-counting"); XCTFail("no switch for counting: \(app.switches.allElementsBoundByIndex.map(\.label))") }
        again(); settings(); for _ in 0..<7 { app.swipeUp(velocity: .fast) }; let offer = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Try the subscription'")).firstMatch; guard offer.exists else { return XCTFail("no row for trying the subscription") }; offer.tap(); shot("trying", wait: 4); note("after the row: \(buttons)"); let buy = any("subscription-buy"); if buy.exists { XCTAssertFalse(buy.isEnabled && app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'every year'")).firstMatch.exists && !says("no real money", 1), "something looks as if it could be bought"); shot("page"); if any("subscription-close").exists { any("subscription-close").tap() }; Thread.sleep(forTimeInterval: 1); shot("closed") }; clear(); here("the last rows")
    }

    /// The red button of a window, with a notebook open. Opened again, the library and the tabs are there.
    func testWindowClosedWithANotebook() {
        begin(); for name in ["One", "Two"] { make("Notebook", name); word(0.2, 0.4, 0.3); home() }; open("One"); home(); open("Two"); word(0.2, 0.6, 0.3); Thread.sleep(forTimeInterval: 1.5)
        let whole = app.windows.firstMatch.frame, all = board.coordinate(withNormalizedOffset: .zero); func finger(_ x: Double, _ y: Double) { all.withOffset(CGVector(dx: x, dy: y)).tap() }
        all.withOffset(CGVector(dx: whole.maxX - 5, dy: whole.maxY - 5)).press(forDuration: 0.4, thenDragTo: all.withOffset(CGVector(dx: whole.width * 0.75, dy: whole.height * 0.75)), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 1.5); let small = app.windows.firstMatch.frame; guard small.width < whole.width - 40 else { shot("not-small"); return XCTFail("the window can't be made smaller") }
        func gone() -> Bool { app.state != .runningForeground || !app.windows.firstMatch.exists }
        finger(small.minX + 41, small.minY + 33); shot("lights", wait: 0.8); note("lights: \(board.buttons.allElementsBoundByIndex.filter { $0.frame.minY < small.minY + 80 }.map { "\($0.label) \($0.identifier) \($0.frame)" }.prefix(12))"); let red = board.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'close'")).firstMatch; if red.exists { red.tap() } else { finger(small.minX + 27, small.minY + 33) }; shot("closed", wait: 2); note("after the red button the app is \(app.state.rawValue)"); if !gone() { XCTFail("the red button doesn't close the window"); return }
        let kept = books.map(\.name).sorted(); note("on the disk after the red button: \(kept)"); XCTAssertEqual(kept, ["One", "Two"], "notebooks are gone from the disk"); Thread.sleep(forTimeInterval: 1)
        // Not activate(): that starts it with its first arguments, which wipe everything.
        app.launchArguments = ["-welcomed", "YES"]; app.launch(); _ = app.wait(for: .runningForeground, timeout: 30); note("on the disk once it is open again: \(books.map(\.name).sorted())"); Thread.sleep(forTimeInterval: 2.5); shot("opened-again"); here("after the red button"); let tabs = app.buttons.matching(identifier: "tab").allElementsBoundByIndex.map(\.label); note("tabs then: \(tabs), home \(any("home").exists), \(buttons)"); if any("home").exists { home() }; XCTAssertTrue(button(from: "One").waitForExistence(timeout: 6) && button(from: "Two").exists, "the library isn't there"); open("Two"); shot("two", wait: 1); let bytes = book("Two")?.bytes ?? 0; word(0.2, 0.75, 0.3); Thread.sleep(forTimeInterval: 1.8); XCTAssertGreaterThan(book("Two")?.bytes ?? 0, bytes, "one can't write in it any more"); app.buttons["Undo"].firstMatch.tap()
        let steps = (try? String(contentsOfFile: "/tmp/night/out/steps.txt", encoding: .utf8)) ?? ""; note("the app's own steps: \(steps.split(separator: "\n").suffix(14).joined(separator: " | "))"); XCTAssertTrue(steps.contains("  closed"), "the notebook still counts as open"); here("a closed window")
    }

    /// The App Store edition (edition.txt beside the tests): without what it must not have.
    func testEditionForTheStore() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.folder.appending(path: "edition").path), "only with the App Store edition")
        begin("sk-ant-demo", Self.campus); Thread.sleep(forTimeInterval: 5); shot("home"); XCTAssertFalse(says("Homework", 3), "homework of a university in the App Store edition"); settings(); shot("settings"); var rows = buttons; for n in 0..<6 { app.swipeUp(velocity: .slow); rows += " | " + buttons; if n % 2 == 1 { shot("settings-\(n)") } }; note("settings: \(rows)"); for word in ["Moodle", "Bump", "Try the subscription"] { XCTAssertFalse(rows.contains(word), "“\(word)” in the App Store edition") }
        again(); settings("Your AI"); shot("your-ai", wait: 1); any("ai.notebook").tap(); shot("keys", wait: 1); var names = app.descendants(matching: .any).allElementsBoundByIndex.prefix(250).map(\.label).joined(separator: " | "); app.swipeUp(); names += app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | "); for word in ["ChatGPT", "OpenAI", "DeepSeek", "Kimi"] { XCTAssertFalse(names.contains(word), "“\(word)” in the App Store edition") }
        again(); settings("Handwriting"); shot("handwriting", wait: 1); XCTAssertFalse(any("own.hand").exists, "“Write like me” in the App Store edition"); again(); settings("What's new"); shot("whats-new", wait: 1); again(["-withkey", "sk-ant-demo", "-moodle", "00c0ffee00c0ffee00c0ffee00c0ffee"]); ask("Write hello in my own handwriting", 5); shot("asked", wait: 1); here("the App Store edition")
    }

    /// A sample of one's handwriting with something in every row, upright and turned, and in a low window, where the rows stand still.
    func testNewSampleTurned() {
        executionTimeAllowance = 900; begin("sk-ant-demo")
        func sample(_ language: String) -> Bool { settings("Handwriting"); let way = any("own.hand"); for _ in 0..<5 where !way.exists { app.swipeUp(velocity: .slow) }; way.tap(); Thread.sleep(forTimeInterval: 1); let one = any("sample." + language); for _ in 0..<4 where !one.isHittable { app.swipeUp(velocity: .slow) }; one.tap(); Thread.sleep(forTimeInterval: 1.5); return any("sample.row").exists }
        func rows() -> [XCUIElement] { app.descendants(matching: .any).matching(identifier: "sample.row").allElementsBoundByIndex }
        var undos: Int { app.buttons.matching(NSPredicate(format: "label == 'Undo' AND enabled == true")).count }
        // In points of the screen: a small window doesn't begin at its corner.
        let whole = app.windows.firstMatch.frame, all = board.coordinate(withNormalizedOffset: .zero)
        func stroke(_ f: CGRect, _ a: (Double, Double), _ b: (Double, Double)) { func spot(_ p: (Double, Double)) -> XCUICoordinate { all.withOffset(CGVector(dx: f.minX + f.width * p.0, dy: f.minY + f.height * p.1)) }; spot(a).press(forDuration: 0.05, thenDragTo: spot(b), withVelocity: .default, thenHoldForDuration: 0) }
        for language in ["en", "he"] {
            guard sample(language) else { shot("no-rows-" + language); XCTFail("no rows to write in"); continue }
            for row in rows() { let f = row.frame; for x in [0.04, 0.5, 0.96] { stroke(f, (x - 0.02, 0.25), (x + 0.02, 0.65)) } }
            shot("\(language)-upright"); let wide = rows().map(\.frame.width), many = undos; XCTAssertEqual(many, wide.count, "a row is empty after three lines"); XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 2); shot("\(language)-turned"); let now = rows().map(\.frame.width); note("\(language): rows \(wide) then \(now), with something in them \(many) then \(undos)")
            XCTAssertLessThan(abs((now.first ?? 0) - (wide.first ?? 0)), 3, "the rows are as wide as before no longer"); if let back = app.buttons.matching(NSPredicate(format: "label == 'Undo' AND enabled == true")).allElementsBoundByIndex.first { for _ in 0..<3 { back.tap() }; Thread.sleep(forTimeInterval: 0.5); shot("\(language)-taken-back"); XCTAssertEqual(undos, many - 1, "three taps don't take back three lines") }
            XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 1.5); shot("\(language)-upright-again"); again()
        }
        // A low window: the rows don't all fit, so they could move below the finger.
        all.withOffset(CGVector(dx: whole.maxX - 5, dy: whole.maxY - 5)).press(forDuration: 0.4, thenDragTo: all.withOffset(CGVector(dx: whole.width * 0.95, dy: whole.height * 0.42)), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 2); let small = app.windows.firstMatch.frame; note("low window \(small)"); guard small.height < whole.height - 100 else { shot("not-low"); return XCTFail("the window can't be made lower") }
        guard sample("en") else { shot("no-rows-low"); return XCTFail("no rows in a low window") }; shot("low"); let first = rows()[0].frame, had = undos
        for (a, b) in [((0.2, 0.9), (0.22, 0.1)), ((0.4, 0.1), (0.42, 0.9)), ((0.6, 0.9), (0.62, -0.6))] { stroke(first, a, b) }; Thread.sleep(forTimeInterval: 0.6); let then = rows()[0].frame; shot("low-written"); note("first row \(first) then \(then)"); XCTAssertLessThan(abs(first.minY - then.minY), 2, "the rows move while a finger writes"); XCTAssertGreaterThan(undos, had, "nothing was written in a low window")
        all.withOffset(CGVector(dx: first.midX, dy: first.minY - 12)).press(forDuration: 0.05, thenDragTo: all.withOffset(CGVector(dx: first.midX, dy: small.minY + 60)), withVelocity: .default, thenHoldForDuration: 0); Thread.sleep(forTimeInterval: 0.8); shot("low-scrolled"); note("beside the paper, the first row goes to \(rows().first?.frame ?? .zero)"); here("the sample in a low window")
    }

    /// The library and a notebook in a small window, to be looked at; and that the menu button can be tapped there.
    func testNewSmallWindows() {
        executionTimeAllowance = 900; begin("sk-ant-demo"); let long = "Linear algebra and its many applications"; make("Folder", long); for n in 1...6 { make("Notebook", "Number \(n)"); word(0.2, 0.4, 0.3); home() }
        let whole = app.windows.firstMatch.frame, all = board.coordinate(withNormalizedOffset: .zero)
        func shrink() { all.withOffset(CGVector(dx: whole.maxX - 5, dy: whole.maxY - 5)).press(forDuration: 0.4, thenDragTo: all.withOffset(CGVector(dx: whole.width * 0.6, dy: whole.height * 0.6)), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 2) }
        // The system sometimes opens it large again.
        func small(_ words: [String]) { again(words); if app.windows.firstMatch.frame.width > whole.width - 40 { note("the window was large again"); shrink() } }
        shrink(); let now = app.windows.firstMatch.frame; guard now.width < whole.width - 40 else { shot("not-small"); return XCTFail("the window can't be made smaller") }; note("window \(now)")
        func up() { all.withOffset(CGVector(dx: now.midX, dy: now.maxY - 90)).press(forDuration: 0.05, thenDragTo: all.withOffset(CGVector(dx: now.midX, dy: now.minY + 130)), withVelocity: .default, thenHoldForDuration: 0.1); Thread.sleep(forTimeInterval: 1) }
        func menu(_ what: String, _ name: String) { let one = app.buttons[name].firstMatch; note("\(what): menu button \(one.frame), can be tapped \(one.exists && one.isHittable)"); XCTAssertTrue(one.exists && one.isHittable, "\(what): the menu button lies under something") }
        for (name, words, lever) in [("english", [String](), "Open the menu"), ("hebrew", ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"], ""), ("dark", ["-look", "dark"], "Open the menu")] {
            small(words); Thread.sleep(forTimeInterval: 1); shot("\(name)-top"); if !lever.isEmpty { menu("\(name), at the top", lever) }; up(); shot("\(name)-scrolled"); if !lever.isEmpty { menu("\(name), scrolled", lever) }
            small(words); button(from: long).tap(); shot("\(name)-folder", wait: 1.5); up(); shot("\(name)-folder-scrolled")
        }
        small([]); open("Number 2"); shot("notebook", wait: 1); word(0.3, 0.6, 0.2); shot("notebook-written"); home(); shot("home-again", wait: 1); here("small windows")
    }

    /// The AI's window carried to the right edge, and to the lower one; then the iPad is turned.
    func testNewAIWindowTurned() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); ask("Explain it", 4); if app.buttons["Over the page"].firstMatch.exists { tap("Over the page"); Thread.sleep(forTimeInterval: 1) }; shot("window"); let close = app.buttons["Close"].firstMatch, field = any("type"); guard close.exists, field.exists else { return XCTFail("no window for questions: \(buttons)") }
        for (n, place) in [(0.85, 0.3), (0.9, 0.8), (0.1, 0.7)].enumerated() {
            let all = app.windows.firstMatch.frame; at(field.frame.midX / all.width, close.frame.midY / all.height).press(forDuration: 0.1, thenDragTo: at(place.0, place.1), withVelocity: .slow, thenHoldForDuration: 0.2); Thread.sleep(forTimeInterval: 1); shot("\(n)-carried"); let was = close.frame
            for (way, name) in [(UIDeviceOrientation.landscapeLeft, "turned"), (.portrait, "back")] { XCUIDevice.shared.orientation = way; Thread.sleep(forTimeInterval: 2); shot("\(n)-\(name)"); let now = app.windows.firstMatch.frame; note("\(n) \(name): close \(was) then \(close.frame) in \(now), line \(field.frame)"); let left = name == "back" && abs(close.frame.minX - was.minX) < 2 && abs(close.frame.minY - was.minY) < 2   // back where it was carried to, also half out of sight
                XCTAssertTrue(left || close.exists && now.contains(close.frame), "\(n), \(name): its “Close” is cut off"); if !left, field.exists { XCTAssertTrue(now.insetBy(dx: -2, dy: -2).contains(field.frame), "\(n), \(name): its line is cut off: \(field.frame)") } }
        }
        XCUIDevice.shared.orientation = .portrait; tap("Close"); here("the AI's window")
    }

    /// The corner of the window dragged slowly, in and out for some seconds: how long does the app stand still at most? It says so itself in steps.txt, from one second on.
    func testWindowCornerDragged() {
        executionTimeAllowance = 1500; begin("sk-ant-demo", ["-import", "/tmp/night/files/Heavy.pdf"]); for _ in 0..<60 where books.isEmpty && !any("home").exists { Thread.sleep(forTimeInterval: 1); if app.buttons["New notebook"].firstMatch.exists { choose() } }; choose(); Thread.sleep(forTimeInterval: 4); if !any("home").exists { open("Heavy") }; for n in 0..<14 { word(0.12, 0.2 + Double(n) * 0.05, 0.75) }; Thread.sleep(forTimeInterval: 2); shot("heavy")
        let whole = board.frame, all = board.coordinate(withNormalizedOffset: .zero)
        func steps() -> [Substring] { ((try? String(contentsOfFile: "/tmp/night/out/steps.txt", encoding: .utf8)) ?? "").split(separator: "\n") }
        func drag(_ what: String) {
            let before = steps().count; var far = [(0.7, 0.75), (0.95, 0.95), (0.55, 0.6), (0.9, 0.7), (0.45, 0.9), (0.97, 0.97)], slowest = 0.0
            far.append((0.6, 0.6)); far.append((0.98, 0.98))
            for (n, to) in far.enumerated() { let now = app.windows.firstMatch.frame; all.withOffset(CGVector(dx: now.maxX - 5, dy: now.maxY - 5)).press(forDuration: 0.3, thenDragTo: all.withOffset(CGVector(dx: whole.width * to.0, dy: whole.height * to.1)), withVelocity: XCUIGestureVelocity(90), thenHoldForDuration: 0.1); let since = Date.now; _ = app.windows.firstMatch.frame; slowest = max(slowest, -since.timeIntervalSinceNow); if n == 2 || n == 4 { shot("\(what)-\(n)", wait: 0) } }
            Thread.sleep(forTimeInterval: 2); let still = steps().dropFirst(before).filter { $0.contains("still") }; note("\(what): stood still \(still.count) times: \(still.map { String($0.drop { $0 != " " }).trimmingCharacters(in: .whitespaces) }), the slowest answer \(String(format: "%.1f", slowest)) s"); here(what); full()
        }
        drag("heavy-notebook"); ask("Explain it at length", 4); if app.buttons["Beside the page"].firstMatch.exists { tap("Beside the page"); Thread.sleep(forTimeInterval: 1) }; shot("with-the-AI"); drag("with-the-AI"); tap("Close"); home()
        again(); for n in 1...12 { make("Notebook", "Number \(n)"); word(0.2, 0.4, 0.5); home() }; again(); drag("library"); shot("library-after"); here("the corner dragged")
    }

    /// On an iPhone: the older app takes in two PDFs, and the newer one is put over it.
    func testPhoneMakeLibrary() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "only on an iPhone"); begin(); for file in ["Homework 3.pdf", "Notes.txt", "Locked.pdf"] { again(["-import", "/tmp/night/files/" + file]); choose(); shot("made-" + file.filter(\.isLetter), wait: 3) }; again(); shot("made", wait: 2); app.terminate(); Thread.sleep(forTimeInterval: 2)
        try? books.map { "\($0.name)|\($0.pages.count)|\($0.bytes)" }.sorted().joined(separator: "\n").write(to: Self.folder.appending(path: "library.txt"), atomically: true, encoding: .utf8); note("made: \(books)")
    }
    func testPhoneLibraryOfBefore() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.folder.appending(path: "over").path), "only when one app is put over another"); let made = try XCTUnwrap(try? String(contentsOf: Self.folder.appending(path: "library.txt"), encoding: .utf8), "the older app made nothing")
        // Exactly as it comes: without the word that the alert was seen.
        func start(_ more: [String] = []) { app.terminate(); app.launchArguments = more; app.launch(); Thread.sleep(forTimeInterval: 1) }
        func now() -> String { books.map { "\($0.name)|\($0.pages.count)|\($0.bytes)" }.sorted().joined(separator: "\n") }
        start(); var alerts = 0; for n in 0..<6 { shot("first-\(n)", wait: 1.5); let alert = app.alerts.firstMatch; if alert.exists { alerts += 1; note("alert: \(alert.label), \(alert.staticTexts.allElementsBoundByIndex.map(\.label)), \(alert.buttons.allElementsBoundByIndex.map(\.label))"); alert.buttons.allElementsBoundByIndex.last?.tap(); continue }; for name in ["Continue", "Start", "Done", "Close"] where app.buttons[name].firstMatch.exists && app.buttons[name].firstMatch.isHittable { note("over the library: \(name)"); app.buttons[name].firstMatch.tap(); break } }
        XCTAssertEqual(now(), made, "the library changed"); for n in 0..<2 { start(); Thread.sleep(forTimeInterval: 3.5); shot("start-\(n)"); if app.alerts.firstMatch.exists { alerts += 1; app.alerts.firstMatch.buttons.firstMatch.tap() }; XCTAssertEqual(now(), made, "the library changed at start \(n)") }; note("alerts about counting: \(alerts)"); XCTAssertEqual(alerts, 1, "the alert about counting comes \(alerts) times")
        let round = any("talk"); note("round button without an AI: \(round.exists)"); XCTAssertFalse(says("Homework due", 1)); button(from: "Homework 3").tap(); shot("open", wait: 2); for _ in 0..<3 { touch([[(0.85, 0.5), (0.15, 0.5)]], seconds: 0.15); Thread.sleep(forTimeInterval: 0.8) }; shot("turned"); note("pages: \(overview.label) \(overview.value ?? "")"); let back = app.buttons["Back"].firstMatch; if back.exists { back.tap() }; Thread.sleep(forTimeInterval: 1.2); shot("home"); here("the library of before")
        var rows = ""; tap("Settings"); for n in 0..<6 { rows += " | " + buttons; if n % 2 == 0 { shot("settings-\(n)") }; app.swipeUp(velocity: .slow) }; note("settings: \(rows)"); for word in ["Moodle", "Bump", "Try the subscription", "Write like me"] { XCTAssertFalse(rows.contains(word), "“\(word)” in the App Store edition") }; here("the settings")
        start(["-withkey", "sk-ant-demo"]); shot("with-an-AI", wait: 2); note("round button with an AI: \(any("talk").exists)"); here("with an AI")
    }

    func testPhoneNew() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "only on an iPhone")
        app.resetAuthorizationStatus(for: .microphone); begin("sk-ant-demo", ["-import", "/tmp/night/files/Homework 3.pdf"]); choose(); shot("home", wait: 2); note("phone: \(buttons)"); if app.buttons["Back"].firstMatch.exists { home() }
        let round = any("talk"); XCTAssertTrue(round.waitForExistence(timeout: 6), "no round button"); let f = round.frame, size = app.windows.firstMatch.frame.size, x = Double(f.midX / size.width), y = Double(f.midY / size.height)
        at(x, y).tap(); shot("tapped", wait: 1.5); XCTAssertTrue(any("talk-type").exists, "a tap on the round button does nothing"); XCTAssertTrue(app.keyboards.firstMatch.exists); at(0.5, 0.1).tap(); Thread.sleep(forTimeInterval: 1)
        during(1.6, "held"); at(x, y).press(forDuration: 2.2); _ = allow(true); shot("after-the-question", wait: 1); again(); during(1.6, "held-allowed"); at(x, y).press(forDuration: 2.2); shot("silence", wait: 2); again()
        errand("Rename Homework 3 to Sheet 3"); shot("renamed"); XCTAssertNotNil(book("Sheet 3")); undo(); XCTAssertNotNil(book("Homework 3")); again(); errand("Delete Homework 3"); shot("deleted"); undo(); XCTAssertNotNil(book("Homework 3")); again(); errand("Make it dark"); shot("dark", wait: 1); again(); errand("Open Homework 3"); shot("opened", wait: 1.5); again()
        XCUIDevice.shared.orientation = .landscapeLeft; shot("lying", wait: 1.5); any("talk").tap(); shot("lying-card", wait: 1.5); XCUIDevice.shared.orientation = .portrait; again()
        settings("Your AI"); shot("your-ai", wait: 1); any("ai.app").tap(); shot("claude-app", wait: 1); let on = app.switches.firstMatch; if on.waitForExistence(timeout: 4) { on.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); XCTAssertTrue(any("remote.code").waitForExistence(timeout: 6), "no code"); shot("claude-on", wait: 1); app.swipeUp(); shot("claude-on-below") } else { XCTFail("no switch for Claude on the iPhone") }; again()
        settings("Your AI"); any("ai.notebook").tap(); shot("keys", wait: 1); app.swipeUp(); shot("keys-below"); again(); settings("Your notebooks"); shot("keeping", wait: 1); here("the iPhone")
    }
    func testPhoneWelcomes() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "only on an iPhone")
        let start = app.descendants(matching: .any)["welcome-start"].firstMatch
        for (name, words) in [("english", ["(en)", "en_US"]), ("german", ["(de)", "de_DE"]), ("russian", ["(ru)", "ru_RU"]), ("arabic", ["(ar)", "ar_SA"]), ("hebrew", ["(he)", "he_IL"]), ("french", ["(fr)", "fr_FR"])] {
            app.terminate(); app.launchArguments = ["-wipe", "-AppleLanguages", words[0], "-AppleLocale", words[1]]; app.launch(); Thread.sleep(forTimeInterval: 2.5)
            shot(name + "-welcome"); guard start.waitForExistence(timeout: 6) else { XCTFail("no welcome, \(name)"); continue }; XCTAssertTrue(start.isHittable, "Start can't be reached, \(name)"); note("\(name): Start at \(start.frame) of \(app.windows.firstMatch.frame)"); start.tap(); shot(name + "-then", wait: 1.5); XCTAssertFalse(start.exists, "the welcome stays, \(name)"); here("the welcome, \(name)")
        }
    }
}
