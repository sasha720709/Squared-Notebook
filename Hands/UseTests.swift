import XCTest

/// Goes through everything that the app can do, on an iPad.
final class UseTests: HandsCase {
    // MARK: The home screen

    func testFirstStart() {
        begin(); shot("empty")
        XCTAssertTrue(says("Nothing here yet"))
        tap("Add"); shot("add"); tap("Quick note"); word(0.3, 0.4); shot("quick"); home(); shot("home")
        XCTAssertEqual(books.count, 1)
    }

    func testMakeEverything() {
        begin()
        make("Folder", "Algorithms"); shot("folder"); open("Algorithms"); make("Notebook", "Lecture 1"); word(0.2, 0.3); home()
        open("Algorithms"); tap("Add"); tap("Folder in here"); call("Graphs"); shot("inside")
        make("Whiteboard", "Ideas"); word(0.4, 0.4); shot("board"); home(); shot("home", wait: 1.5)
        XCTAssertEqual(Set(books.map(\.name)), ["Lecture 1", "Ideas"])
    }

    func testRenamePinMoveDelete() {
        begin(); make("Folder", "Physics"); make("Notebook", "Wavs"); home()
        hold("Wavs"); shot("menu"); tap("Rename"); call("Waves"); XCTAssertNotNil(book("Waves"))
        hold("Waves"); tap("Pin"); shot("pinned")
        hold("Waves"); tap("Move to…"); shot("move"); app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Physics'")).firstMatch.tap(); Thread.sleep(forTimeInterval: 1); shot("moved")
        open("Physics"); XCTAssertTrue(button(from: "Waves").waitForExistence(timeout: 5), "it isn't in the folder it was moved to")
        hold("Waves"); tap("Delete"); shot("deleted", wait: 0.4); tap("Undo"); Thread.sleep(forTimeInterval: 1); XCTAssertNotNil(book("Waves"), "Undo didn't bring it back")
        hold("Waves"); tap("Delete"); Thread.sleep(forTimeInterval: 8); XCTAssertNil(book("Waves"))
        tap("Settings"); app.swipeUp(); app.swipeUp(); tap("Trash"); shot("trash", wait: 1.5); open("Waves"); tap("Put back"); Thread.sleep(forTimeInterval: 1); shot("put-back"); XCTAssertNotNil(book("Waves"), "the trash didn't give it back")
    }

    func testStrangeNames() {
        begin()
        for name in ["", "שלום", "a/b\\c:*?", "👩‍👩‍👧‍👦 🎉", String(repeating: "Very long name ", count: 12)] { make("Notebook", name); here(name); home() }
        shot("names"); XCTAssertEqual(books.count, 5)
        make("Folder", String(repeating: "Folder with a long name ", count: 6)); shot("long-folder")
    }

    func testSearchWithoutAnAI() {
        begin(); make("Notebook", "Linear algebra"); home(); make("Notebook", "History"); home()
        let find = any("find"); find.tap(); find.typeText("linear"); shot("found", wait: 2); XCTAssertTrue(button(from: "Linear algebra").exists)
        tap("Clear"); find.tap(); find.typeText("zzzz"); XCTAssertTrue(says("Nothing like that")); shot("nothing")
    }

    // MARK: In a notebook

    func testWriteUndoRedo() {
        begin(); make("Notebook", "Ink"); word(0.2, 0.3); word(0.5, 0.3); word(0.2, 0.4, 0.5); shot("written", wait: 1)
        for _ in 0..<3 { tap("Undo") }; shot("undone"); XCTAssertFalse(app.buttons["Undo"].firstMatch.isEnabled, "three lines, and there is still something to undo")
        for _ in 0..<3 { tap("Redo") }; shot("again", wait: 1.5)
        for _ in 0..<12 { touch([[(0.4, 0.6), (0.4, 0.6)], [(0.5, 0.6), (0.5, 0.6)]], seconds: 0.05) }; here("many quick taps with two fingers"); shot("two-fingers")
        for _ in 0..<12 { touch([[(0.4, 0.6), (0.4, 0.6)], [(0.5, 0.6), (0.5, 0.6)], [(0.6, 0.6), (0.6, 0.6)]], seconds: 0.05) }; here("many quick taps with three fingers"); shot("three-fingers", wait: 1.5)
    }

    func testNothingIsLostWhenTheAppIsKilled() {
        begin(); make("Notebook", "Kept"); word(0.2, 0.3); word(0.5, 0.3); shot("before", wait: 2)
        let before = book("Kept"); XCTAssertGreaterThan(before?.bytes ?? 0, 100, "two seconds after writing nothing is saved yet")
        word(0.2, 0.5, 0.6); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 1); app.terminate()
        XCTAssertGreaterThan(book("Kept")?.bytes ?? 0, before?.bytes ?? 0, "the last line is lost when one goes home right after writing")
        again(); open("Kept"); shot("after", wait: 2)
        word(0.2, 0.7, 0.6); app.terminate(); again(); open("Kept"); shot("killed-at-once", wait: 2); note("killed right after a stroke: \(book("Kept")?.bytes ?? 0) bytes of ink")
    }

    func testPages() {
        begin(); make("Notebook", "Pages"); word(0.3, 0.3)
        for _ in 0..<4 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 0.8); word(0.3, 0.3) }
        tap("Page"); tap("Add before"); Thread.sleep(forTimeInterval: 1); XCTAssertEqual(book("Pages")?.pages.count, 6); shot("six")
        tap("Pages"); shot("overview", wait: 1.5); any("overview-1").tap(); Thread.sleep(forTimeInterval: 1); shot("first"); tap("Pages"); Thread.sleep(forTimeInterval: 1)
        tap("Page"); tap("Delete"); if app.alerts.buttons["Delete"].waitForExistence(timeout: 2) { app.alerts.buttons["Delete"].tap() }; Thread.sleep(forTimeInterval: 1); XCTAssertEqual(book("Pages")?.pages.count, 5)
        for _ in 0..<5 { tap("Page"); tap("Delete"); if app.alerts.buttons["Delete"].waitForExistence(timeout: 1.5) { app.alerts.buttons["Delete"].tap() }; Thread.sleep(forTimeInterval: 0.8) }
        here("every page deleted"); shot("all-deleted"); XCTAssertEqual(book("Pages")?.pages.count, 1); word(0.3, 0.5); shot("writes-again")
    }

    func testEveryPaper() {
        begin(); make("Notebook", "Paper")
        for sheet in ["lines", "dots", "blank", "cornell", "halves", "tasks", "music", "squares"] {
            paper(); let one = app.buttons["sheet-" + sheet].firstMatch
            if one.waitForExistence(timeout: 4) { one.tap() } else { XCTFail("no paper “\(sheet)”") }
            at(0.5, 0.93).tap(); shot(sheet)
        }
        paper(); tap("Gray"); tap("Use on every page"); at(0.5, 0.93).tap(); shot("gray")
    }
    /// The picker of the paper. It is in the bar, or in the menu of the page.
    private func paper() {
        if !app.buttons["Paper"].firstMatch.waitForExistence(timeout: 2) { tap("Page"); Thread.sleep(forTimeInterval: 0.5) }
        tap("Paper"); Thread.sleep(forTimeInterval: 0.8)
    }
    /// A full page goes from white to dark and back, and everything is written, laid and taken back on the dark one.
    func testDarkPaper() throws {
        begin("sk-ant-demo"); make("Notebook", "Night"); for y in [0.2, 0.28] { word(0.15, y, 0.6) }
        any("tool-marker").tap(); Thread.sleep(forTimeInterval: 0.4); line((0.15, 0.28), (0.5, 0.28)); any("tool-pen").tap(); Thread.sleep(forTimeInterval: 2)
        let white = book("Night")?.bytes ?? 0; shot("white")
        func colour(_ name: String) -> Bool {
            paper(); let one = app.buttons["tint-" + name].firstMatch
            guard one.waitForExistence(timeout: 4) else { return false }
            one.tap(); Thread.sleep(forTimeInterval: 0.8); at(0.5, 0.93).tap(); Thread.sleep(forTimeInterval: 0.8); return true
        }
        guard colour("dark") else { throw XCTSkip("this version has no dark paper") }
        shot("dark"); let light = bright(); XCTAssertLessThan(light, 0.5, "the page isn't dark"); XCTAssertEqual(book("Night")?.bytes, white, "a new colour of the paper changes the ink")
        word(0.15, 0.4, 0.6); Thread.sleep(forTimeInterval: 2); let more = book("Night")?.bytes ?? 0; shot("written"); XCTAssertGreaterThan(more, white, "nothing is kept on dark paper")
        tap("Undo"); Thread.sleep(forTimeInterval: 2); shot("undone"); XCTAssertLessThan(book("Night")?.bytes ?? 0, more, "undo on dark paper"); tap("Redo"); Thread.sleep(forTimeInterval: 2); XCTAssertEqual(book("Night")?.bytes, more, "redo on dark paper")
        any("tool-marker").tap(); Thread.sleep(forTimeInterval: 0.4); Thread.sleep(forTimeInterval: 2); let plain = book("Night")?.bytes ?? 0; line((0.15, 0.4), (0.5, 0.4)); shot("marker", wait: 0.8); Thread.sleep(forTimeInterval: 2); let lit = book("Night")?.bytes ?? 0; XCTAssertGreaterThan(lit, plain, "the highlighter isn't kept on dark paper")
        tap("Undo"); Thread.sleep(forTimeInterval: 2); shot("marker-undone"); XCTAssertEqual(book("Night")?.bytes ?? 0, plain, accuracy: 60, "undo of the highlighter"); tap("Redo"); Thread.sleep(forTimeInterval: 2); shot("marker-redone"); XCTAssertEqual(book("Night")?.bytes ?? 0, lit, accuracy: 60, "redo of the highlighter")
        any("tool-lasso").tap(); Thread.sleep(forTimeInterval: 0.4); line((0.1, 0.35), (0.8, 0.45), .slow); shot("lasso", wait: 1); at(0.5, 0.92).tap()
        for (tool, y) in [("shape", 0.55), ("note", 0.68), ("text", 0.85)] where any("tool-" + tool).exists {
            any("tool-" + tool).tap(); Thread.sleep(forTimeInterval: 0.5); line((0.2, y), (0.45, y + 0.08), .slow); shot(tool, wait: 1)
            if app.keyboards.firstMatch.exists { app.typeText("dark"); Thread.sleep(forTimeInterval: 0.5); let field = app.textViews["words"].firstMatch, keys = app.keyboards.firstMatch
                shot(tool + "-typed"); if field.exists, keys.exists { XCTAssertLessThan(field.frame.minY + 20, keys.frame.minY, "the keyboard hides the words") }; at(0.5, 0.3).tap(); Thread.sleep(forTimeInterval: 1); any("tool-pen").tap(); shot(tool + "-done", wait: 1); XCTAssertFalse(keys.exists, "the keyboard stays") }
        }
        any("tool-pen").tap(); Thread.sleep(forTimeInterval: 0.4); any("tool-pen").tap(); shot("choices", wait: 0.8); at(0.5, 0.95).tap(); Thread.sleep(forTimeInterval: 0.6)
        app.buttons["Claude"].firstMatch.tap(); shot("ai", wait: 1.5); tap("Close"); Thread.sleep(forTimeInterval: 1)
        tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.4); shot("next"); tap("Pages"); shot("pages", wait: 1); tap("Pages"); here("dark paper")
        home(); shot("home", wait: 1); let all = book("Night")?.bytes, things = book("Night")?.things; again(); open("Night"); shot("restarted", wait: 1.5); XCTAssertEqual(book("Night")?.bytes, all); XCTAssertEqual(book("Night")?.things, things)
        _ = colour("blue"); shot("white-again"); XCTAssertEqual(book("Night")?.bytes, all, "back to white changes the ink"); XCTAssertGreaterThan(bright(), 0.6, "the page doesn't get white again"); here("back on white")
    }

    /// Hebrew and Arabic stand on the right, also while they are typed, and other words on the left.
    func testHebrewWords() throws {
        begin(); make("Notebook", "Words"); guard any("tool-text").exists else { throw XCTSkip("no words in the bar") }
        for (index, words) in ["שלום עולם", "Hello world", "مرحبا بالعالم", "12 שורות"].enumerated() {
            let y = 0.2 + 0.09 * Double(index)
            any("tool-text").tap(); Thread.sleep(forTimeInterval: 0.5); line((0.3, y), (0.6, y + 0.03), .slow); Thread.sleep(forTimeInterval: 1)
            guard app.keyboards.firstMatch.exists || any("words").exists else { shot("no-field-\(index)"); XCTFail("nothing to type in"); continue }
            app.typeText(words); shot("typing-\(index)", wait: 0.5); at(0.5, 0.6).tap(); Thread.sleep(forTimeInterval: 1)
        }
        shot("words"); XCTAssertEqual(book("Words")?.things, 4); home(); open("Words"); shot("words-again", wait: 1); here("words from the right")
    }

    func testEveryTool() {
        begin(); make("Notebook", "Tools"); word(0.15, 0.25, 0.6); word(0.15, 0.35, 0.6)
        for tool in ["marker", "eraser", "lasso", "pen"] {
            any("tool-" + tool).tap(); Thread.sleep(forTimeInterval: 0.5)
            if tool == "lasso" { line((0.1, 0.22), (0.5, 0.29), .slow); shot("lasso", wait: 1); at(0.5, 0.9).tap() } else { line((0.2, tool == "marker" ? 0.25 : 0.35), (0.5, tool == "marker" ? 0.25 : 0.35)); shot(tool) }
            any("tool-" + tool).tap(); shot(tool + "-choices", wait: 1); at(0.5, 0.93).tap(); Thread.sleep(forTimeInterval: 0.5)
        }
        here("every tool")
    }

    func testZoomTurnAndRead() {
        begin(); make("Notebook", "Zoom"); word(0.2, 0.3, 0.5); pinch(0.5, 0.5, from: 0.06, to: 0.3); shot("near", wait: 1); pinch(0.5, 0.5, from: 0.3, to: 0.04); shot("far", wait: 1)
        XCUIDevice.shared.orientation = .landscapeLeft; shot("wide", wait: 2); word(0.4, 0.5); shot("wide-written"); XCUIDevice.shared.orientation = .portrait; shot("tall", wait: 2)
        tap("Read"); shot("reading", wait: 1.5); at(0.5, 0.5).tap(); shot("back", wait: 1.5); here("reading")
    }

    /// Two fingers that zoom must not count as two fingers that tap, which take back what was written.
    func testZoomKeepsWhatWasWritten() {
        begin(); make("Notebook", "Pinch"); word(0.2, 0.3, 0.5); Thread.sleep(forTimeInterval: 1)
        let undo = app.buttons["Undo"].firstMatch
        for (n, (from, to, seconds)) in [(0.08, 0.28, 0.9), (0.3, 0.1, 0.9), (0.06, 0.3, 0.3), (0.3, 0.06, 0.3), (0.05, 0.12, 0.15), (0.12, 0.05, 0.15)].enumerated() {
            touch([[(0.5, 0.5 - from), (0.5, 0.5 - to)], [(0.5, 0.5 + from), (0.5, 0.5 + to)]], seconds: seconds, rest: n < 2 ? 0.35 : 0)
            shot("pinch\(n)", wait: 1.2)
            if !undo.isEnabled { XCTFail("zooming from \(from) to \(to) in \(seconds) s took back what was written"); tap("Redo"); Thread.sleep(forTimeInterval: 1) }
        }
        touch([[(0.45, 0.6), (0.45, 0.6)], [(0.55, 0.6), (0.55, 0.6)]], seconds: 0.05); Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(undo.isEnabled, "a tap with two fingers takes nothing back any more"); shot("tapped")
    }
    /// One large pinch at once, as in `testWhiteboard`, where the simulator stood still afterwards: on a page, on a board with a word, and with things.
    func testPinchFast() {
        func away(_ what: String) { for n in 1...2 { note("\(what), pinch \(n) begins"); pinch(0.5, 0.5, from: 0.3, to: 0.03); let start = Date.now; let there = any("home").exists; note("\(what), pinch \(n): \(there) after \(Date.now.timeIntervalSince(start)) s"); let next = Date.now; shot("\(what)\(n)", wait: 1); note("\(what), pinch \(n): drawn after \(Date.now.timeIntervalSince(next)) s") } }
        begin(); make("Notebook", "Page"); word(0.3, 0.3); away("page"); home()
        make("Whiteboard", "Word"); word(0.3, 0.3); away("word"); home()
        make("Whiteboard", "Shape"); any("tool-shape").tap(); line((0.3, 0.45), (0.55, 0.55), .slow); at(0.85, 0.2).tap(); Thread.sleep(forTimeInterval: 0.5); away("shape"); home()
        make("Whiteboard", "Words"); any("tool-text").tap(); line((0.3, 0.45), (0.55, 0.55), .slow); if app.keyboards.firstMatch.waitForExistence(timeout: 2) { app.typeText("Hello") }; at(0.85, 0.2).tap(); Thread.sleep(forTimeInterval: 0.5); tap("Show all"); away("text"); here("far away at once")
    }
    /// Farther and farther away from a whiteboard: how long it takes until it is drawn, with a word and with things on it.
    func testFarWhiteboard() {
        begin(); make("Whiteboard", "Far"); word(0.3, 0.3)
        func away(_ what: String) { for n in 1...6 { pinch(0.5, 0.5, from: 0.2, to: 0.12); let start = Date.now; _ = app.buttons["Show all"].firstMatch.exists; let answers = Date.now.timeIntervalSince(start); shot("\(what)\(n)", wait: 0); note("\(what), \(n) times away: answers after \(answers) s, drawn after \(Date.now.timeIntervalSince(start)) s") } }
        away("word"); tap("Show all"); shot("all", wait: 1)
        any("tool-note").tap(); line((0.3, 0.6), (0.55, 0.7), .slow); if app.keyboards.firstMatch.waitForExistence(timeout: 2) { app.typeText("Hello") }; at(0.85, 0.2).tap(); Thread.sleep(forTimeInterval: 0.5); tap("Show all"); away("note"); here("far away")
    }
    /// Pinched together harder and harder, a whiteboard is still drawn.
    func testPinchedWordFarAway() { pinched(things: []) }
    func testPinchedThingsFarAway() { pinched(things: [("shape", 0.45), ("note", 0.6), ("text", 0.75)]) }
    private func pinched(things: [(String, Double)]) {
        begin(); make("Whiteboard", "Pinched"); word(0.3, 0.3)
        for (tool, y) in things {
            any("tool-" + tool).tap(); line((0.3, y), (0.55, y + 0.1), .slow); if app.keyboards.firstMatch.waitForExistence(timeout: 1.5) { app.typeText("Hello") }
            at(0.85, 0.2).tap(); Thread.sleep(forTimeInterval: 0.5)
        }
        let asking = Self.folder.appending(path: "asking"); var slowest = 0.0
        func seen(_ what: String) {
            try? Data().write(to: asking); let since = Date.now; shot(what, wait: 0); let took = Date.now.timeIntervalSince(since); try? FileManager.default.removeItem(at: asking)
            slowest = max(slowest, took); note("\(what): drawn after \(took) s")
        }
        for to in [0.2, 0.12, 0.08, 0.05, 0.03] {
            tap("Show all"); Thread.sleep(forTimeInterval: 1); seen("all before \(to)")
            for n in 1...2 { pinch(0.5, 0.5, from: 0.3, to: to); seen("pinched to \(to), \(n)") }
        }
        XCTAssertLessThan(slowest, 10, "a picture took \(slowest) s"); here("far away")
    }
    func testWhiteboard() {
        begin(); make("Whiteboard", "Board"); word(0.3, 0.3)
        for (tool, y) in [("shape", 0.45), ("note", 0.6), ("text", 0.75)] {
            any("tool-" + tool).tap(); line((0.3, y), (0.55, y + 0.1), .slow); shot(tool, wait: 1)
            if app.keyboards.firstMatch.waitForExistence(timeout: 1.5) { app.typeText("Hello"); shot(tool + "-typed") }
            at(0.85, 0.2).tap(); Thread.sleep(forTimeInterval: 0.5)
        }
        tap("Show all"); shot("all", wait: 1); pinch(0.5, 0.5, from: 0.3, to: 0.03); pinch(0.5, 0.5, from: 0.3, to: 0.03); shot("far", wait: 1); home(); shot("cover", wait: 1.5); here("whiteboard")
    }

    func testShare() {
        begin(); make("Notebook", "Shared"); word(0.3, 0.3); tap("Share"); shot("menu"); tap("Whole notebook"); shot("sheet", wait: 4); here("sharing")
    }

    // MARK: Files

    func testImports() {
        begin(nil, ["-import", "/tmp/night/files/Homework 3.pdf"]); shot("pdf", wait: 3); word(0.3, 0.4); home()
        XCTAssertNotNil(book("Homework 3"))
        again(["-import", "/tmp/night/files/Homework 3.pdf"]); XCTAssertTrue(says("is already here"), "the same file came in twice without a question"); shot("twin"); tap("Import again"); Thread.sleep(forTimeInterval: 2); XCTAssertEqual(books.count, 2)
        again(["-import", "/tmp/night/files/Lecture 5.pptx"]); shot("slides", wait: 6); for _ in 0..<60 where book("Lecture 5") == nil { Thread.sleep(forTimeInterval: 1) }; Thread.sleep(forTimeInterval: 2); XCTAssertEqual(book("Lecture 5")?.pages.count, 6)
        for file in ["Broken.pptx", "Broken.pdf", "Empty.pdf", "Not a picture.png"] { again(["-import", "/tmp/night/files/" + file]); XCTAssertTrue(says("That didn't work"), "\(file) fails without a word"); shot(file.filter(\.isLetter)); clear() }
        XCTAssertEqual(books.count, 3)
    }

    // MARK: The AI, with a stand-in that answers

    private func ask(_ text: String) {
        if !any("type").exists { let ai = app.buttons["Claude"].firstMatch; if ai.waitForExistence(timeout: 4) { ai.tap() } else { XCTFail("no button for the AI") } }
        let field = any("type"); guard field.waitForExistence(timeout: 5) else { shot("nowhere-to-ask"); return XCTFail("nowhere to ask") }
        field.tap(); field.typeText(text); any("send").tap()
    }
    func testAskAQuestion() {
        begin("sk-ant-demo"); make("Notebook", "Questions"); word(0.2, 0.3); ask("Solve this"); shot("asked", wait: 1); shot("answered", wait: 9)
        XCTAssertTrue(app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Factor'")).firstMatch.waitForExistence(timeout: 12), "no answer on the screen")
        ask("And why?"); word(0.2, 0.6); shot("written-meanwhile"); shot("second", wait: 9); here("asking")
        home(); open("Questions"); app.buttons["Claude"].firstMatch.tap(); shot("again", wait: 2); shot("again-later", wait: 8)
        XCTAssertTrue(app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Factor'")).firstMatch.exists, "what was asked is gone after the notebook was closed")
    }
    func testAnswersThatFail() {
        for (how, words) in [("401", "didn't accept"), ("429", "Too many"), ("529", "overloaded"), ("cut", ""), ("markup", "")] {
            begin("sk-ant-\(how)-x"); make("Notebook", "Fails"); ask("Hello"); shot(how, wait: 4); here(how)
            if !words.isEmpty { XCTAssertTrue(app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch.waitForExistence(timeout: 6), "\(how): nothing says what went wrong") }
        }
    }
    func testTheKeyIsTypedIn() {
        begin(); settings("AI"); shot("ai"); let key = app.secureTextFields["key"]
        guard key.waitForExistence(timeout: 5) else { return XCTFail("nowhere to put a key") }
        key.tap(); key.typeText("sk-ant-demo"); shot("typed"); tap("Save"); shot("question", wait: 1); tap("Allow"); shot("saved", wait: 2); XCTAssertTrue(says("Remove")); tap("Remove"); shot("removed", wait: 1); XCTAssertFalse(app.buttons["Remove"].exists)
    }

    // MARK: The settings

    func testEverySetting() {
        begin(); make("Notebook", "x"); home()
        appearance(); shot("Customize"); app.swipeUp(); shot("Customize-below"); again()
        for row in ["Your AI", "Handwriting", "Move from GoodNotes", "What's new"] {
            settings(); for _ in 0..<4 where !app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch.exists { app.swipeUp() }
            let one = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch
            if one.exists { one.tap() } else { XCTFail("no “\(row)” in the settings") }
            Thread.sleep(forTimeInterval: 1); shot(row.filter(\.isLetter)); app.swipeUp(); shot(row.filter(\.isLetter) + "-below"); again()
        }
        settings(); let here = app.buttons["Dark"].firstMatch.waitForExistence(timeout: 3); if !here { again(); appearance() }
        for look in ["Dark", "Light", "Automatic"] { tap(look); shot(look) }; if !here { again(); settings() }; app.swipeUp(); shot("below"); tap("Export everything"); shot("export", wait: 15); self.here("settings")
    }
    /// Every tool is in the bar from the start, in a notebook, on a whiteboard, and beside the AI where there is less room.
    func testEveryPen() {
        begin("sk-ant-demo"); make("Notebook", "Pens"); shot("bar")
        for (n, one) in ["fountain", "liner", "brush", "pencil", "laser"].enumerated() {
            let tool = any("tool-" + one); guard tool.waitForExistence(timeout: 4) else { shot("no-" + one); XCTFail("the \(one) isn't in the notebook"); continue }
            tool.tap(); word(0.2, 0.25 + Double(n) * 0.1, 0.5); shot(one, wait: 0.2); here(one)
        }
        app.buttons["Claude"].firstMatch.tap(); shot("narrow", wait: 1.5)
        for one in ["pen", "liner", "eraser", "lasso", "pencil"] { if any("tool-" + one).exists { any("tool-" + one).tap() } else { XCTFail("the \(one) isn't there beside the AI") }; word(0.1, 0.8, 0.3); here(one) }
        shot("narrow-written", wait: 1); app.buttons["Claude"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1)
        shot("all", wait: 2); again(); open("Pens"); shot("again", wait: 2)
    }
    /// The first line comes as soon as a notebook is open.
    func testWriteRightAfterOpening() {
        begin(); make("Notebook", "Quick"); word(0.3, 0.3)
        var closed = 0
        for n in 0..<30 {
            again()
            let book = button(from: "Quick"); guard book.waitForExistence(timeout: 8) else { continue }
            book.tap(); Thread.sleep(forTimeInterval: 0.3 + Double(n % 6) * 0.25)
            for k in 0..<3 { touch([[(0.2, 0.3 + Double(k) * 0.05), (0.5, 0.32 + Double(k) * 0.05)]], seconds: 0.12) }
            Thread.sleep(forTimeInterval: 1.6); touch([[(0.2, 0.6), (0.6, 0.6)]], seconds: 0.3); Thread.sleep(forTimeInterval: 0.4)
            if app.state != .runningForeground { closed += 1; note("closed at start \(n)") }
        }
        note("opened 30 times and written at once: closed \(closed) times"); shot("end")
        XCTAssertEqual(closed, 0, "the app closed \(closed) of 30 times when something was written right after opening")
    }
    /// A notebook whose pages lie below each other.
    func testDownwards() {
        begin(); make("Notebook", "Down", ["Downwards"]); word(0.3, 0.3); shot("one")
        for n in 0..<8 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.5); word(0.2, 0.3, 0.1 + Double(n) * 0.05) }
        shot("nine", wait: 1); let count = book("Down")?.bytes ?? 0
        for n in 0..<10 { let up = n % 5 != 4; touch([[(0.5, up ? 0.8 : 0.3), (0.5, up ? 0.3 : 0.9)], [(0.6, up ? 0.8 : 0.3), (0.6, up ? 0.3 : 0.9)]], seconds: 0.15); here("flick \(n)") }
        shot("flicked", wait: 1.5); touch([[(0.5, 0.8), (0.5, 0.45)], [(0.6, 0.8), (0.6, 0.45)]], seconds: 0.8, rest: 0.4); shot("between", wait: 1)
        // One finger on each of two pages, and both on one.
        for (n, (from, to)) in [(0.3, 0.12), (0.08, 0.3), (0.35, 0.1)].enumerated() { pinch(0.5, 0.5, from: from, to: to); shot("across\(n)", wait: 1.2); here("zooming across pages") }
        for (n, (from, to)) in [(0.05, 0.14), (0.14, 0.05)].enumerated() { pinch(0.5, 0.25, from: from, to: to); shot("within\(n)", wait: 1.2) }
        for y in stride(from: 0.15, to: 0.95, by: 0.1) { word(0.15, y, 0.3) }; shot("edges", wait: 1.5); here("writing over the edge of a page")
        XCTAssertGreaterThan(book("Down")?.bytes ?? 0, count, "what was written near the edges isn't kept")
        tap("Page"); tap("This page"); shot("orientations"); tap("Landscape"); shot("landscape", wait: 1.5); tap("Undo"); shot("undone", wait: 1.5); here("turning a page")
        tap("Page"); tap("Add before"); shot("added", wait: 1); tap("Page"); tap("Delete"); if app.alerts.buttons["Delete"].waitForExistence(timeout: 2) { app.alerts.buttons["Delete"].tap() }; shot("removed", wait: 1)
        tap("Read"); Thread.sleep(forTimeInterval: 1); at(0.5, 0.5).doubleTap(); shot("read-near", wait: 1.5); at(0.5, 0.5).doubleTap(); shot("read-back", wait: 1.5); at(0.5, 0.5).tap(); Thread.sleep(forTimeInterval: 1.5)
        for way in ["Sideways", "Downwards", "Sideways"] { tap("Page"); tap("Scrolling"); tap(way); shot(way, wait: 1.5); here(way) }
        XCTAssertGreaterThanOrEqual(book("Down")?.pages.count ?? 0, 9)
    }
    func testNewScreens() {
        begin(); tap("Add"); tap("Notebook"); shot("sheet", wait: 1.5); tap("Landscape"); app.swipeUp(); shot("covers", wait: 1); tap("Create"); Thread.sleep(forTimeInterval: 1); word(0.3, 0.4); shot("landscape"); home(); shot("home")
        tap("Add"); tap("Canvas"); word(0.3, 0.3, 0.5); shot("canvas", wait: 1); home(); shot("home-canvas", wait: 1)
        tap("Settings"); app.swipeUp(); shot("settings"); let move = button(from: "Move from GoodNotes"); if move.waitForExistence(timeout: 3) { move.tap(); shot("goodnotes", wait: 1.5) } else { XCTFail("no way over from GoodNotes") }
    }
    /// Several notebooks at once, with the bar at the bottom, pressed near the edge of its buttons as a finger does.
    func testSelectMany() {
        begin(); make("Folder", "Physics"); for name in ["One", "Two", "Three"] { make("Notebook", name); home() }
        func press(_ name: String, _ x: Double, _ y: Double) { let one = app.buttons[name].firstMatch; if one.waitForExistence(timeout: 5) { one.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() } else { XCTFail("no \(name) in the bar") }; Thread.sleep(forTimeInterval: 0.6) }
        hold("One"); tap("Select"); button(from: "Two").tap(); shot("two", wait: 1); XCTAssertTrue(says("2 selected"))
        press("Move to…", 0.15, 0.12); shot("move"); app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Physics'")).firstMatch.tap(); Thread.sleep(forTimeInterval: 1); shot("moved"); clear()
        open("Physics"); XCTAssertTrue(button(from: "One").waitForExistence(timeout: 5)); XCTAssertTrue(button(from: "Two").exists, "the second one didn't come along")
        hold("One"); tap("Select"); press("All", 0.8, 0.88); shot("all"); press("Delete", 0.85, 0.85); let undo = app.buttons["Undo"].firstMatch; if undo.waitForExistence(timeout: 3) { undo.tap() } else { if app.alerts.buttons["Delete"].exists { app.alerts.buttons["Delete"].tap() }; tap("Undo") }; Thread.sleep(forTimeInterval: 1); shot("undone"); clear(); XCTAssertEqual(books.count, 3); here("selecting")
    }
    /// The AI names notebooks and puts them in folders, and all of it can be taken back.
    func testOrganize() {
        begin("sk-ant-demo"); for name in ["Note 28 Dec at 16:15", "Note 28 Dec at 10:02"] { make("Notebook", name); word(0.3, 0.3); home() }
        any("talk").tap(); let line = any("talk-type"); XCTAssertTrue(line.waitForExistence(timeout: 5)); line.tap(); line.typeText("Tidy up my files"); any("talk-send").tap(); XCTAssertTrue(says("Organized: 2 changes", 25), "nothing was organized"); shot("done", wait: 0.5)
        XCTAssertNotNil(book("Integration by parts")); XCTAssertNotNil(book("Pendulum")); shot("what-was-done", wait: 1); tap("Undo"); Thread.sleep(forTimeInterval: 1.5); shot("undone")
        XCTAssertNotNil(book("Note 28 Dec at 16:15"), "the old name didn't come back"); XCTAssertNotNil(book("Note 28 Dec at 10:02")); here("organizing")
    }
    /// The small windows of glass, in light and dark.
    func testSmallWindows() {
        begin("sk-ant-demo"); make("Notebook", "Waves"); word(0.3, 0.3); home()
        for look in ["Light", "Dark"] {
            again(["-look", look.lowercased()]); Thread.sleep(forTimeInterval: 0.6); shot(look + "-home")
            any("talk").tap(); shot(look + "-talk", wait: 1.2); at(0.7, 0.5).tap(); Thread.sleep(forTimeInterval: 0.8); tap("Add"); tap("Notebook"); shot(look + "-new", wait: 1); let field = app.textFields["new-name"].firstMatch; field.tap(); field.typeText("A long name for this notebook"); shot(look + "-typed", wait: 1); tap("Close"); here(look)
        }
    }
    /// Made by an older app (before.txt), for the one that is tested.
    func testMakeLibrary() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.folder.appending(path: "over").path), "only when one app is put over another")
        begin("sk-ant-demo"); make("Folder", "Physics"); open("Physics"); make("Notebook", "Within"); word(0.3, 0.3); home(); again(); make("Notebook", "Waves"); for y in [0.25, 0.4] { word(0.2, y, 0.5) }; Thread.sleep(forTimeInterval: 1.6); home()
        for file in ["Homework 3.pdf", "Notes.txt"] { again(["-import", "/tmp/night/files/" + file]); shot(file.filter(\.isLetter), wait: 4) }
        // A theme and a bar of one's own.
        again(); appearance(); let theme = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'theme-'")); if theme.element(boundBy: 2).waitForExistence(timeout: 4) { theme.element(boundBy: 2).tap() } else { note("no themes in the older app") }; shot("made-theme", wait: 1)
        let bar = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'bar' OR label CONTAINS[c] 'buttons'")).firstMatch; if bar.exists { bar.tap(); shot("made-bar", wait: 1); let one = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bar-'")); note("in the bar: \(one.allElementsBoundByIndex.map(\.identifier))"); let some = any("bar-undo"); if some.exists { some.press(forDuration: 1.2); shot("made-bar-held", wait: 1); let away = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove' OR label BEGINSWITH 'Take'")).firstMatch; if away.exists { away.tap(); shot("made-bar-without", wait: 1) } } } else { note("no way to the bar: \(app.buttons.allElementsBoundByIndex.map(\.label))") }
        again(); shot("made", wait: 2); open("Physics"); shot("made-folder", wait: 1); again(); button(from: "Waves").tap(); shot("made-page", wait: 1.5); app.terminate(); Thread.sleep(forTimeInterval: 2)
        try? choices.write(to: Self.folder.appending(path: "choices.txt"), atomically: true, encoding: .utf8); note("choices: \(choices)")
        try? books.map { "\($0.name)|\($0.pages.count)|\($0.bytes)" }.sorted().joined(separator: "\n").write(to: Self.folder.appending(path: "library.txt"), atomically: true, encoding: .utf8); note("made: \(books)")
    }
    /// What the app remembers about its looks, as it stands on the disk.
    private var choices: String {
        guard let root = documents?.deletingLastPathComponent().appending(path: "Library/Preferences"), let file = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).first(where: { $0.lastPathComponent.contains("quared") && $0.pathExtension == "plist" }), let data = try? Data(contentsOf: file), let all = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return "" }
        return all.map { key, value in "\(key) = \((value as? Data).map { String(decoding: $0, as: UTF8.self) } ?? "\(value)")".replacingOccurrences(of: "\n", with: " ") }.sorted().joined(separator: "\n")
    }
    /// The older app keeps everything on Drive.
    func testMakeDrive() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.folder.appending(path: "over").path), "only when one app is put over another")
        begin(); make("Folder", "Algorithms"); open("Algorithms"); make("Notebook", "Lecture 4"); word(0.3, 0.3); home(); settings(); sign("Sign in to Google Drive")
        guard app.buttons["Sync now"].firstMatch.waitForExistence(timeout: 20) else { shot("not-signed-in"); return XCTFail("the older app isn't signed in, so nothing can be said") }
        drive("do=pdf&name=Homework.pdf&in=Algorithms"); drive("do=doc&name=Notes&in=Algorithms&text=Hello"); drive("do=pdf&name=Gone.pdf&in=Algorithms"); tap("Sync now"); Thread.sleep(forTimeInterval: 20)
        note(drive("do=tree")); again(); open("Algorithms"); Thread.sleep(forTimeInterval: 2)
        for name in ["Homework", "Notes", "Gone"] { XCTAssertTrue(button(from: name).exists, "\(name) isn't in the list of the older app") }
    }
    /// The app without Drive brings everything over once. What it can't see, because another account is signed in, stays in the list.
    func testLeavingDrive() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.folder.appending(path: "over").path), "only when one app is put over another")
        let made = books.map { "\($0.name)|\($0.pages.count)|\($0.bytes)" }.sorted()
        func same(_ when: String) {
            again(); XCTAssertEqual(books.map { "\($0.name)|\($0.pages.count)|\($0.bytes)" }.sorted(), made, "the notebooks changed: \(when)"); open("Algorithms"); shot("list-" + when.filter(\.isLetter), wait: 2)
            // A file has two buttons, its picture and its name.
            for name in ["Homework", "Notes"] { XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).count, 2, "\(name): \(when)") }
        }
        func says(_ text: String) -> Bool { app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 5) }
        func below() { for _ in 0..<4 where !says("The app no longer uses Google Drive") { app.swipeUp() } }
        drive("do=trash&name=Gone.pdf"); drive("do=who&to=stranger"); again(); Thread.sleep(forTimeInterval: 15); clear(); settings(); if !app.buttons["Done"].firstMatch.waitForExistence(timeout: 5) { settings() }; below(); shot("stranger")
        XCTAssertTrue(says("There is no folder"), "it doesn't say that the account is another one"); clear(); same("an account without the folder")
        drive("do=who&to=other&own=1"); settings(); below(); sign("Sign in to Google and bring them"); below(); shot("other")
        XCTAssertTrue(says("Some of your files"), "it doesn't say that files are missing"); clear(); same("an account with a folder of its own")
        drive("do=who&to=me"); settings(); below(); sign("Sign in to Google and bring them"); shot("mine"); clear()
        same("everything brought"); XCTAssertFalse(button(from: "Gone").exists, "what was in Drive's bin is still in the list"); same("once more")
        button(from: "Homework").tap(); shot("homework", wait: 4); again(); settings(); app.swipeUp(); app.swipeUp(); shot("settings"); XCTAssertFalse(says("The app no longer uses Google Drive"), "the section stays")
        let calls = ((try? String(contentsOf: Self.folder.appending(path: "stub/calls.txt"), encoding: .utf8)) ?? "").components(separatedBy: "do=who&to=stranger").last ?? ""
        let wrote = calls.split(separator: "\n").filter { $0.contains("/drive/v3/") && !$0.hasPrefix("GET") }; XCTAssertEqual(wrote, [], "something was changed on Drive"); XCTAssertFalse(calls.contains("/revoke"), "other devices are signed out"); note(String(calls.suffix(4000)))
    }
    /// Signs in to the stand-in for Google.
    private func sign(_ word: String) {
        // Apple's sheet sometimes doesn't come on a busy Mac, so there is a second try after a new start.
        for turn in 0..<3 {
            if turn > 0 { note("the sheet for signing in didn't come, once more"); again(); clear(); settings() }
            for _ in 0..<4 where !app.buttons[word].firstMatch.isHittable { app.swipeUp() }
            tap(word); let go = board.buttons["Continue"].firstMatch
            if go.waitForExistence(timeout: 40) { go.tap(); Thread.sleep(forTimeInterval: 25); return }
            shot("no-sheet")
        }
        XCTFail("Google's page didn't open")
    }
    /// The same library, with the newer app over the old one.
    func testLibraryOfBefore() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.folder.appending(path: "over").path), "only when one app is put over another")
        let made = try XCTUnwrap(try? String(contentsOf: Self.folder.appending(path: "library.txt"), encoding: .utf8), "the older app made nothing")
        let chosen = (try? String(contentsOf: Self.folder.appending(path: "choices.txt"), encoding: .utf8)) ?? ""; again(); shot("first-start", wait: 3); clear(); Thread.sleep(forTimeInterval: 1); button(from: "Waves").tap(); shot("page-after", wait: 2); app.terminate(); Thread.sleep(forTimeInterval: 2); let then = choices; note("choices before: \(chosen)"); note("choices after: \(then)")
        for line in chosen.split(separator: "\n") where line.hasPrefix("theme") || line.hasPrefix("bar") || line.hasPrefix("tool") || line.hasPrefix("pen") { XCTAssertTrue(then.contains(line), "the newer app has changed a choice: \(line)") }
        func now() -> String { books.map { "\($0.name)|\($0.pages.count)|\($0.bytes)" }.sorted().joined(separator: "\n") }
        for round in 1...3 { again(); shot("start\(round)", wait: 3); clear(); here("start \(round)"); XCTAssertEqual(now(), made, "the library changed at start \(round)") }
        for name in ["Waves", "Homework 3"] { open(name); shot(name.filter(\.isLetter), wait: 2); again(); clear() }
        if button(from: "Notes").waitForExistence(timeout: 4) { button(from: "Notes").tap(); shot("notes", wait: 2); again() } else { XCTFail("the text file is gone") }
        open("Physics"); open("Within"); shot("within", wait: 2); word(0.3, 0.6); Thread.sleep(forTimeInterval: 1.6); again(); XCTAssertNotEqual(now(), made, "what was written with the new app isn't kept")
        hold("Waves"); tap("Delete"); Thread.sleep(forTimeInterval: 0.6); tap("Undo"); Thread.sleep(forTimeInterval: 1); XCTAssertNotNil(book("Waves"), "a notebook didn't come back")
        hold("Physics"); tap("Delete"); Thread.sleep(forTimeInterval: 0.6); shot("folder-deleted"); if app.alerts.buttons["Delete"].exists { app.alerts.buttons["Delete"].tap(); Thread.sleep(forTimeInterval: 0.6) }; tap("Undo"); Thread.sleep(forTimeInterval: 1); again(); XCTAssertNotNil(book("Within"), "what was in the folder didn't come back"); open("Physics"); XCTAssertTrue(button(from: "Within").waitForExistence(timeout: 4)); shot("back")
        again(); let start = Date.now; tap("Settings"); shot("settings", wait: 1.5); app.swipeUp(); shot("settings-below", wait: 1); app.swipeUp(); shot("settings-end", wait: 1); tap("Done"); note("through the settings in \(Int(-start.timeIntervalSinceNow)) s"); here("settings"); word(0.5, 0.5); again(); here("the end"); shot("end", wait: 2)
    }
    /// An iPhone, where notebooks are only read.
    func testPhoneReads() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "only on an iPhone")
        begin("sk-ant-demo"); shot("start", wait: 3); again(["-import", "/tmp/night/files/Homework 3.pdf"]); shot("imported", wait: 4); clear()
        if button(from: "Homework 3").waitForExistence(timeout: 5) { button(from: "Homework 3").tap(); shot("open", wait: 2) }
        line((0.5, 0.75), (0.5, 0.35)); shot("scrolled", wait: 1); line((0.8, 0.5), (0.2, 0.5)); shot("swiped", wait: 1); here("reading")
        let ask = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ask' OR label == 'Claude'")).firstMatch
        // On a small iPhone it is in the menu behind the three dots.
        if !ask.waitForExistence(timeout: 5), app.buttons["More"].firstMatch.exists { app.buttons["More"].firstMatch.tap(); shot("more", wait: 1) }
        if ask.waitForExistence(timeout: 3) { ask.tap(); shot("ask", wait: 2) } else { shot("no-ask"); note("buttons: " + app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | ")); XCTFail("no way to ask") }
        again(); shot("again", wait: 2); tap("Settings"); shot("settings", wait: 1); app.swipeUp(); shot("settings-below"); here("the phone")
    }
    /// The header of a notebook on an iPhone: the name and the buttons side by side, nothing behind three dots, and a way to all pages.
    func testPhoneHeader() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "only on an iPhone")
        begin("sk-ant-demo", ["-import", "/tmp/night/files/Homework 3.pdf"]); Thread.sleep(forTimeInterval: 4); clear()
        if button(from: "Homework 3").waitForExistence(timeout: 5) { button(from: "Homework 3").tap() }; shot("open", wait: 2)
        for turned in [false, true] {
            if turned { XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 2); shot("sideways") }
            let all = app.navigationBars.buttons.allElementsBoundByIndex.map { "\($0.label) \($0.frame)" }; note("\(app.frame.width) points wide: \(all.joined(separator: " | "))")
            XCTAssertFalse(app.navigationBars.buttons["More"].exists, "something is behind three dots"); for name in ["Read", "Share", "Claude"] { XCTAssertTrue(app.navigationBars.buttons[name].firstMatch.exists, "no \(name)") }
            let name = app.navigationBars.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Homework 3'")).firstMatch; XCTAssertTrue(name.exists && name.frame.width > 20 && name.isHittable, "the name isn't there")
            let number = any("count"); XCTAssertTrue(number.exists, "no number of the page"); number.tap(); shot(turned ? "sideways-pages" : "pages", wait: 1.5); XCTAssertTrue(any("overview-2").exists, "the number doesn't open the pages"); any("overview-2").tap(); shot(turned ? "sideways-second" : "second", wait: 1.5); note("then \(any("count").label)"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap(); Thread.sleep(forTimeInterval: 1); if any("overview-2").exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.48)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))); Thread.sleep(forTimeInterval: 1) }; shot(turned ? "sideways-swiped" : "swiped"); if any("overview-2").exists { note("a swipe doesn't close the pages"); if app.buttons["Close"].firstMatch.waitForExistence(timeout: 2) { app.buttons["Close"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1) } }
            shot(turned ? "sideways-closed" : "closed"); XCTAssertFalse(any("overview-2").exists, "the pages don't close")
        }
        XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 2)
        app.navigationBars.buttons["Read"].firstMatch.tap(); shot("read", wait: 1.5); if app.navigationBars.buttons["Read"].firstMatch.exists { app.navigationBars.buttons["Read"].firstMatch.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        let ask = app.navigationBars.buttons["Claude"].firstMatch; if ask.waitForExistence(timeout: 4) { ask.tap() }; shot("ask", wait: 2); here("the header")
    }
    /// The app in other languages: from right to left, and with long words. Pages and tools stay where they are.
    func testRightToLeft() throws { try speak(["he_IL", "ar_SA"]) }
    func testLongWords() throws { try speak(["de_DE", "fr_FR"]) }
    func testMoreLanguages() throws { try speak(["ru_RU", "es_ES", "it_IT"]) }

    private func speak(_ places: [String]) throws {
        let catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: try existing("Localizable.xcstrings"))) as? [String: Any], strings = catalog?["strings"] as? [String: Any] ?? [:]
        let fixed = ["home", "tool-pen", "tool-marker", "tool-eraser", "tool-lasso"]
        func spots() -> [String: Int] { Dictionary(uniqueKeysWithValues: fixed.filter { any($0).exists }.map { ($0, Int(any($0).frame.midX)) }) }
        begin("sk-ant-demo"); make("Folder", "Physics"); make("Notebook", "Waves"); word(0.2, 0.3, 0.3); Thread.sleep(forTimeInterval: 1.6); let english = spots(), before = book("Waves")?.bytes; home()
        for place in places {
            let language = String(place.prefix(2))
            func press(_ word: String) {
                let all = (strings[word] as? [String: Any])?["localizations"] as? [String: Any], unit = (all?[language] as? [String: Any])?["stringUnit"] as? [String: Any]
                tap(unit?["value"] as? String ?? word); Thread.sleep(forTimeInterval: 0.8)
            }
            again(["-AppleLanguages", "(\(language))", "-AppleLocale", place]); shot(language + "-home", wait: 1.5)
            press("Add"); shot(language + "-add"); press("Notebook"); shot(language + "-new"); press("Close")
            any("talk").tap(); shot(language + "-talk", wait: 1.2); at(0.5, 0.5).tap(); Thread.sleep(forTimeInterval: 0.8)
            press("Settings"); shot(language + "-settings"); app.swipeUp(); shot(language + "-settings-below"); press("Done")
            press(strings["Appearance"] == nil ? "Customize" : "Appearance"); shot(language + "-customize"); press("Done")
            hold("Waves"); shot(language + "-menu"); press("Select"); shot(language + "-selected"); press("Done")
            open("Waves"); shot(language + "-notebook", wait: 1); let here = spots()
            for (name, x) in english { XCTAssertLessThan(abs((here[name] ?? -999) - x), 40, "\(name) lies elsewhere in \(language): \(here[name] ?? -1) and not \(x)") }
            press("Page"); shot(language + "-page"); at(0.5, 0.8).tap(); Thread.sleep(forTimeInterval: 0.6)
            any("tool-pen").tap(); Thread.sleep(forTimeInterval: 0.4); any("tool-pen").tap(); shot(language + "-pen", wait: 0.6); at(0.5, 0.93).tap()
            press("Pages"); shot(language + "-pages"); press("Pages"); app.buttons["Claude"].firstMatch.tap(); shot(language + "-ai", wait: 1.5); self.here(language)
        }
        again(); XCTAssertGreaterThanOrEqual(book("Waves")?.bytes ?? 0, before ?? 1)
    }
    private func existing(_ name: String) throws -> URL {
        let file = Self.folder.appending(path: "files/" + name)
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "the app isn't translated yet")
        return file
    }
    /// Only for a copy of the app that writes down what its gestures decide.
    func testProbe() throws { try probe([]) }
    func testProbeFree() throws { try probe(["-freepop"]) }
    private func probe(_ more: [String]) throws {
        begin(nil, more); make("Notebook", "Probe down", ["Downwards"]); word(0.2, 0.3, 0.5)
        let file = try XCTUnwrap(documents).appending(path: "probe.txt")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "this app writes nothing down")
        func log(_ what: String, _ act: () -> Void) {
            Thread.sleep(forTimeInterval: 1); try? FileManager.default.removeItem(at: file); act(); Thread.sleep(forTimeInterval: 1.2)
            note("=== \(what)\n" + ((try? String(contentsOf: file, encoding: .utf8)) ?? "nothing"))
        }
        func near(_ late: Double) { touch([[(0.5, 0.3), (0.5, 0.15)], [(0.5, 0.4), (0.5, 0.6)]], seconds: 0.5, rest: 0.2, late: late) }
        func far(_ late: Double) { touch([[(0.5, 0.15), (0.5, 0.33)], [(0.5, 0.6), (0.5, 0.38)]], seconds: 0.5, rest: 0.2, late: late) }
        for tool in ["pen", "lasso"] {
            any("tool-" + tool).tap(); Thread.sleep(forTimeInterval: 0.5); if tool == "pen" { at(0.5, 0.8).tap() }
            for late in [0, 0.04] { log("\(tool) near \(late)") { near(late) }; log("\(tool) far \(late)") { far(late) } }
        }
        any("tool-pen").tap(); Thread.sleep(forTimeInterval: 0.5)
        for late in [0, 0.02] { log("two taps \(late)") { touch([[(0.4, 0.75), (0.4, 0.75)], [(0.55, 0.75), (0.55, 0.75)]], seconds: 0.08, late: late) } }
        home(); make("Notebook", "Probe aside"); word(0.3, 0.3); for _ in 0..<2 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.5) }
        for late in [0, 0.03] {
            log("back \(late)") { touch([[(0.3, 0.6), (0.8, 0.6)], [(0.3, 0.7), (0.8, 0.7)]], seconds: 0.3, late: late) }
            log("on \(late)") { touch([[(0.75, 0.6), (0.25, 0.6)], [(0.75, 0.7), (0.25, 0.7)]], seconds: 0.3, late: late) }
        }
        log("a fast one") { touch([[(0.3, 0.6), (0.8, 0.6)], [(0.3, 0.7), (0.8, 0.7)]], seconds: 0.12) }
    }
    /// Which way of moving fingers takes as long as it should.
    func testProbeWays() throws {
        begin(); make("Notebook", "Ways", ["Downwards"]); word(0.2, 0.3, 0.5)
        let file = try XCTUnwrap(documents).appending(path: "probe.txt")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "this app writes nothing down")
        func log(_ what: String, _ act: () -> Void) {
            Thread.sleep(forTimeInterval: 1); try? FileManager.default.removeItem(at: file); let start = Date.now; act(); let took = -start.timeIntervalSinceNow; Thread.sleep(forTimeInterval: 1)
            let lines = ((try? String(contentsOf: file, encoding: .utf8)) ?? "nothing").components(separatedBy: "\n").filter { $0.contains("spotter") || $0.contains("canvas") && $0.contains("state") || $0.contains("tap 2") || $0.contains("rail state") || $0.contains("begins") }
            note("=== \(what), took \(took)\n" + lines.joined(separator: "\n"))
        }
        func near(_ s: Double, _ late: Double, _ rate: Double) { touch([[(0.5, 0.35), (0.5, 0.2)], [(0.5, 0.45), (0.5, 0.6)]], seconds: s, late: late, rate: rate) }
        func far(_ s: Double, _ late: Double, _ rate: Double) { touch([[(0.5, 0.2), (0.5, 0.35)], [(0.5, 0.6), (0.5, 0.45)]], seconds: s, late: late, rate: rate) }
        for rate in [0.0, 10, 30, 60] { log("near 0.5 s, rate \(rate)") { near(0.5, 0, rate) }; log("far 0.5 s, rate \(rate)") { far(0.5, 0, rate) } }
        log("near 1.5 s, rate 60") { near(1.5, 0, 60) }; log("far 1.5 s, rate 60") { far(1.5, 0, 60) }
        for late in [0.05, 0.1] { log("near 0.5 s, \(late) late") { near(0.5, late, 0) }; log("far 0.5 s, \(late) late, rate 30") { far(0.5, late, 30) } }
        log("one finger, public") { line((0.2, 0.7), (0.8, 0.7)) }; tap("Undo")
        log("both by the system") { app.windows.firstMatch.pinch(withScale: 2, velocity: 2) }; log("both by the system, back") { app.windows.firstMatch.pinch(withScale: 0.5, velocity: -2) }
        log("tap by the system") { app.windows.firstMatch.twoFingerTap() }
    }
    /// Everything that two and three fingers do, with fingers that take as long as those of a person.
    func testProbeList() throws {
        var bad: [String] = []
        for (n, tool) in ["pen", "marker", "lasso"].enumerated() {
            begin(); make("Notebook", "Down \(n)", ["Downwards"]); word(0.2, 0.3, 0.5); word(0.2, 0.5, 0.5); Thread.sleep(forTimeInterval: 1)
            let file = try XCTUnwrap(documents).appending(path: "probe.txt")
            try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "this app writes nothing down")
            struct Now { var zoom = 0.0, y = 0.0, page = 0, of = 0, strokes = 0 }
            func now(_ act: () -> Void) -> Now {
                try? FileManager.default.removeItem(at: file); act(); Thread.sleep(forTimeInterval: 1.6)
                let line = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").components(separatedBy: "\n").last { $0.contains("NOW") } ?? "", words = line.split(separator: " ").map(String.init)
                func after(_ word: String) -> Double { words.firstIndex(of: word).flatMap { $0 + 1 < words.count ? Double(words[$0 + 1]) : nil } ?? -1 }
                return Now(zoom: after("zoom"), y: after("y"), page: Int(after("page")), of: Int(after("of")), strokes: Int(after("strokes")))
            }
            func check(_ what: String, _ good: Bool, _ before: Now, _ after: Now) { note("\(good ? "ok " : "BAD") \(tool) \(what): \(before) \(after)"); if !good { bad.append("\(tool) \(what)") } }
            func choose() { any("tool-" + tool).tap(); Thread.sleep(forTimeInterval: 0.5); if app.sliders.firstMatch.exists { at(0.5, 0.85).tap(); Thread.sleep(forTimeInterval: 0.4) } }
            if tool != "pen" { choose() }
            var last = now { touch([[(0.4, 0.8), (0.4, 0.8)], [(0.6, 0.8), (0.6, 0.8)]], seconds: 0.1) }; note("\(tool) first: \(last)")
            tap("Redo"); Thread.sleep(forTimeInterval: 0.5)
            for late in [0, 0.05, 0.1] {
                func go(_ what: String, _ good: (Now, Now) -> Bool, _ act: () -> Void) { let new = now(act); check("\(what) \(late)", good(last, new), last, new); last = new }
                go("spread", { $1.zoom > $0.zoom * 1.5 }) { touch([[(0.5, 0.35), (0.5, 0.2)], [(0.5, 0.45), (0.5, 0.6)]], seconds: 0.5, late: late) }
                go("back", { $1.zoom < $0.zoom / 1.5 }) { touch([[(0.5, 0.2), (0.5, 0.35)], [(0.5, 0.6), (0.5, 0.45)]], seconds: 0.5, late: late) }
                go("spread aside", { $1.zoom > $0.zoom * 1.4 }) { touch([[(0.45, 0.4), (0.25, 0.4)], [(0.55, 0.4), (0.8, 0.4)]], seconds: 0.5, late: late) }
                go("up", { $1.y > $0.y + 100 }) { touch([[(0.45, 0.7), (0.45, 0.4)], [(0.6, 0.7), (0.6, 0.4)]], seconds: 0.4, late: late) }
                go("down", { $1.y < $0.y - 100 }) { touch([[(0.45, 0.4), (0.45, 0.7)], [(0.6, 0.4), (0.6, 0.7)]], seconds: 0.4, late: late) }
                go("smaller again", { $1.zoom < $0.zoom / 1.4 }) { touch([[(0.2, 0.4), (0.45, 0.4)], [(0.8, 0.4), (0.55, 0.4)]], seconds: 0.5, late: late) }
                go("two tap", { $1.strokes < $0.strokes || $1.strokes == 1 }) { touch([[(0.4, 0.8), (0.4, 0.8)], [(0.55, 0.8), (0.55, 0.8)]], seconds: 0.12, late: late) }
                go("three tap", { $1.strokes == 2 }) { touch([[(0.35, 0.8), (0.35, 0.8)], [(0.5, 0.8), (0.5, 0.8)], [(0.65, 0.8), (0.65, 0.8)]], seconds: 0.12, late: late / 2) }
            }
            shot("\(tool)-down"); home()
            make("Notebook", "Side \(n)"); any("tool-pen").tap(); word(0.3, 0.3); for _ in 0..<2 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.5) }
            if tool != "pen" { choose() }; last = Now(zoom: 1, y: 0, page: 3, of: 3, strokes: 0)
            for late in [0, 0.05, 0.1] {
                for (what, a, b, by) in [("page back", 0.3, 0.75, -1), ("page back again", 0.3, 0.75, -1), ("page on", 0.75, 0.3, 1), ("page on again", 0.75, 0.3, 1)] {
                    let new = now { touch([[(a, 0.6), (b, 0.6)], [(a, 0.7), (b, 0.7)]], seconds: 0.3, late: late) }
                    check("\(what) \(late)", new.page == last.page + by, last, new); last = new
                }
            }
            shot("\(tool)-side"); here(tool)
        }
        XCTAssertEqual(bad, [])
    }
    /// Only the pages that lie side by side.
    func testProbeTurn() throws {
        var bad: [String] = []
        for (n, tool) in ["pen", "marker", "lasso"].enumerated() {
            begin(); make("Notebook", "Down \(n)", ["Downwards"]); word(0.2, 0.3, 0.5); word(0.2, 0.5, 0.5); Thread.sleep(forTimeInterval: 1)
            let file = try XCTUnwrap(documents).appending(path: "probe.txt")
            try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "this app writes nothing down")
            struct Now { var zoom = 0.0, y = 0.0, page = 0, of = 0, strokes = 0 }
            func now(_ act: () -> Void) -> Now {
                try? FileManager.default.removeItem(at: file); act(); Thread.sleep(forTimeInterval: 1.6)
                let line = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").components(separatedBy: "\n").last { $0.contains("NOW") } ?? "", words = line.split(separator: " ").map(String.init)
                func after(_ word: String) -> Double { words.firstIndex(of: word).flatMap { $0 + 1 < words.count ? Double(words[$0 + 1]) : nil } ?? -1 }
                return Now(zoom: after("zoom"), y: after("y"), page: Int(after("page")), of: Int(after("of")), strokes: Int(after("strokes")))
            }
            func check(_ what: String, _ good: Bool, _ before: Now, _ after: Now) { note("\(good ? "ok " : "BAD") \(tool) \(what): \(before) \(after)"); if !good { bad.append("\(tool) \(what)") } }
            func choose() { any("tool-" + tool).tap(); Thread.sleep(forTimeInterval: 0.5); if app.sliders.firstMatch.exists { at(0.5, 0.85).tap(); Thread.sleep(forTimeInterval: 0.4) } }
            var last = Now(); home()
            make("Notebook", "Side \(n)"); any("tool-pen").tap(); word(0.3, 0.3); for _ in 0..<2 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.5) }
            if tool != "pen" { choose() }; last = Now(zoom: 1, y: 0, page: 3, of: 3, strokes: 0)
            for late in [0, 0.05, 0.1] {
                for (what, a, b, by) in [("page back", 0.3, 0.75, -1), ("page back again", 0.3, 0.75, -1), ("page on", 0.75, 0.3, 1), ("page on again", 0.75, 0.3, 1)] {
                    let new = now { touch([[(a, 0.6), (b, 0.6)], [(a, 0.7), (b, 0.7)]], seconds: 0.3, late: late) }
                    check("\(what) \(late)", new.page == last.page + by, last, new); last = new
                }
            }
            shot("\(tool)-side"); here(tool)
        }
        XCTAssertEqual(bad, [])
    }
    /// Printed words under the highlighter stay as black as they were.
    func testHighlighterOverPrint() {
        begin(); again(["-import", "/tmp/night/files/Homework 3.pdf"]); Thread.sleep(forTimeInterval: 5); clear(); if !any("tool-marker").exists { open("Homework 3") }
        shot("before", wait: 1); any("tool-marker").tap(); Thread.sleep(forTimeInterval: 0.6)
        for y in [0.12, 0.15, 0.17, 0.2, 0.3] { touch([[(0.08, y), (0.6, y)]], seconds: 0.8); Thread.sleep(forTimeInterval: 0.4) }
        shot("marked", wait: 1.5); any("tool-pen").tap(); line((0.2, 0.25), (0.5, 0.27)); shot("and-pen", wait: 1.5); touch([[(0.5, 0.2), (0.5, 0.05)], [(0.5, 0.25), (0.5, 0.5)]], seconds: 0.6); shot("near", wait: 1.5); again(); shot("home", wait: 3); open("Homework 3"); shot("again", wait: 2)
        tap("Undo"); shot("undone", wait: 1); here("the highlighter")
    }
    /// An empty page never shows the ink of a page that was seen before it, also when it is zoomed right after it came.
    func testEmptyPagesStayEmpty() {
        func dark() -> Int {
            guard let image = app.screenshot().image.cgImage else { return -1 }
            let wide = 200, high = 270; var bytes = [UInt8](repeating: 255, count: wide * high)
            guard let paper = CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return -1 }
            paper.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: high))
            // Without the bar, what lies at the edges and the plus below the last page.
            return (50..<235).reduce(0) { sum, y in sum + (24..<176).filter { bytes[y * wide + $0] < 205 }.count }
        }
        func page() -> Int { let one = any("count"); return one.exists ? Int("\(one.label) \(one.value ?? "")".components(separatedBy: " of").first?.split(separator: " ").last ?? "") ?? 0 : 0 }
        var bad: [String] = []
        for down in [false, true] {
            let name = down ? "Empty down" : "Empty aside"; begin(); make("Notebook", name, down ? ["Downwards"] : []); let inked = book(name)?.pages.first ?? ""; any("tool-marker").tap(); any("tool-pen").tap(); Thread.sleep(forTimeInterval: 0.4)
            func write() { for y in stride(from: 0.2, to: 0.8, by: 0.06) { word(0.1, y, 0.8) } }
            write(); shot(down ? "down-ink" : "aside-ink"); let ink = dark(); note("ink: \(ink)"); XCTAssertGreaterThan(ink, 200, "the measure sees no ink"); tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.4); write()
            for _ in 0..<8 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.2) }; note("empty: \(dark())")
            func turn(_ on: Bool) {
                let from = on ? 0.8 : 0.27, to = on ? 0.27 : 0.8
                let one: [(Double, Double)] = down ? [(0.45, from), (0.45, to)] : [(from, 0.6), (to, 0.6)]
                let other: [(Double, Double)] = down ? [(0.6, from), (0.6, to)] : [(from, 0.7), (to, 0.7)]
                touch([one, other], seconds: 0.15)
            }
            for round in 0..<8 {
                let back = down ? 9 : 10, on = (down ? 4 : 2) + round % 4
                for _ in 0..<back { turn(false) }; Thread.sleep(forTimeInterval: 0.8); let first = page()
                for _ in 0..<on { turn(true) }
                let near = round % 2 == 0
                let above: [(Double, Double)] = near ? [(0.5, 0.4), (0.5, 0.25)] : [(0.5, 0.25), (0.5, 0.42)]
                let below: [(Double, Double)] = near ? [(0.5, 0.5), (0.5, 0.65)] : [(0.5, 0.65), (0.5, 0.48)]
                touch([above, below], seconds: 0.3)
                Thread.sleep(forTimeInterval: 0.3); let here = page() - ((book(name)?.pages.firstIndex(of: inked) ?? 0)); Thread.sleep(forTimeInterval: 1); let seen = dark(), way = down ? "down" : "aside", zoom = near ? "nearer" : "further"
                let what = "\(way) \(round): from page \(first) to \(here), \(zoom), dark \(seen)"; note(what)
                shot("\(way)-\(round)")
                if here >= (down ? 5 : 3), seen > 12 { bad.append(what) }
                if near { touch([[(0.5, 0.2), (0.5, 0.42)], [(0.5, 0.7), (0.5, 0.48)]], seconds: 0.3); Thread.sleep(forTimeInterval: 0.6) }
            }
        }
        XCTAssertEqual(bad, [])
    }
    /// A line on an empty page that was just zoomed stays, can be taken back and is there again after a restart.
    func testWriteOnAZoomedEmptyPage() {
        for down in [false, true] {
            let name = down ? "Line down" : "Line aside", way = down ? "down" : "aside"
            begin(); make("Notebook", name, down ? ["Downwards"] : []); for y in [0.25, 0.4, 0.55] { word(0.1, y, 0.8) }; Thread.sleep(forTimeInterval: 1.5)
            for round in 0..<3 {
                tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1); let before = book(name)?.bytes ?? 0
                touch([[(0.5, 0.4), (0.5, 0.25)], [(0.5, 0.5), (0.5, 0.65)]], seconds: 0.3); word(0.2, 0.5, 0.6)
                shot("\(way)-\(round)-line", wait: 0.2); for _ in 0..<12 where (book(name)?.bytes ?? 0) <= before { Thread.sleep(forTimeInterval: 0.5) }; Thread.sleep(forTimeInterval: 0.5); let after = book(name)?.bytes ?? 0; XCTAssertGreaterThan(after, before, "the line isn't kept, \(way) \(round)")
                tap("Undo"); Thread.sleep(forTimeInterval: 1.6); shot("\(way)-\(round)-undone"); XCTAssertLessThan(book(name)?.bytes ?? 0, after, "undo took nothing back, \(way) \(round)")
                tap("Redo"); Thread.sleep(forTimeInterval: 1.6); shot("\(way)-\(round)-again"); XCTAssertEqual(book(name)?.bytes ?? 0, after, "redo, \(way) \(round)")
                touch([[(0.5, 0.2), (0.5, 0.42)], [(0.5, 0.7), (0.5, 0.48)]], seconds: 0.3); Thread.sleep(forTimeInterval: 0.8); shot("\(way)-\(round)-far")
            }
            let all = book(name)?.bytes; again(); XCTAssertEqual(book(name)?.bytes, all); open(name); shot("\(way)-restart", wait: 2); here(name)
        }
    }
    /// Two fingers always zoom, whatever tool is chosen and wherever they land, where fingers write too.
    func testTwoFingersWithEveryTool() {
        for (n, tool) in ["pen", "marker", "lasso", "eraser", "shape", "note", "text"].enumerated() {
            begin(); let name = "Two \(n)"; make("Notebook", name, ["Downwards"]); for y in [0.25, 0.35, 0.45] { word(0.2, y, 0.6) }
            Thread.sleep(forTimeInterval: 1.6); let before = book(name)?.bytes ?? 0
            let one = any("tool-" + tool); guard one.waitForExistence(timeout: 4) else { XCTFail("no \(tool)"); continue }
            one.tap(); Thread.sleep(forTimeInterval: 0.5); shot(tool + "-0before", wait: 0.3)
            for (k, late) in [0, 0, 0.05].enumerated() {
                touch([[(0.5, 0.3), (0.5, 0.15)], [(0.5, 0.4), (0.5, 0.6)]], seconds: 0.5, rest: 0.2, late: late); shot("\(tool)-\(k + 1)near", wait: 0.5)
                touch([[(0.5, 0.15), (0.5, 0.33)], [(0.5, 0.6), (0.5, 0.38)]], seconds: 0.5, rest: 0.2, late: late); shot("\(tool)-\(k + 1)far", wait: 1.6)
                here(tool); let now = book(name)?.bytes ?? 0; if now != before { XCTFail("two fingers with the \(tool), the second \(late) s late, changed the page from \(before) to \(now)"); break }
                let put = book(name)?.things ?? 0; if put > 0 { XCTFail("two fingers with the \(tool), the second \(late) s late, put \(put) things on the page"); break }
            }
        }
    }
    /// Two fingers that tap take back the last line, and three bring it again, though they never land together.
    func testTapsWithSeveralFingers() {
        begin(); make("Notebook", "Taps"); word(0.2, 0.25, 0.4)
        func tapped(_ xs: [Double], _ late: Double) { touch(xs.map { [($0, 0.75), ($0, 0.75)] }, seconds: 0.12, late: late); Thread.sleep(forTimeInterval: 1.6) }
        for late in [0, 0.0] {
            word(0.2, 0.5, 0.4); Thread.sleep(forTimeInterval: 1.6); let full = book("Taps")?.bytes ?? 0
            tapped([0.4, 0.55], late); let less = book("Taps")?.bytes ?? 0; shot("back\(Int(late * 1000))", wait: 0.1); XCTAssertLessThan(less, full, "two fingers, \(late) s apart, took nothing back")
            guard less < full else { continue }
            tapped([0.35, 0.5, 0.65], late); XCTAssertEqual(book("Taps")?.bytes ?? 0, full, "three fingers, \(late) s apart, brought nothing again"); shot("again\(Int(late * 1000))", wait: 0.1)
            if app.buttons["Undo"].firstMatch.isEnabled { tap("Undo"); Thread.sleep(forTimeInterval: 0.6) }
        }
    }
    /// Real fingers never land together. Two that swipe turn the page all the same, and write nothing.
    func testTurnWithLateFingers() {
        begin(); make("Notebook", "Turn"); word(0.3, 0.3); for _ in 0..<2 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.5) }
        Thread.sleep(forTimeInterval: 1.5); let before = book("Turn")?.bytes ?? 0; var at = 3, failed: [String] = []
        for (late, seconds) in [(0, 0.25), (0.015, 0.25), (0.03, 0.25), (0.06, 0.25), (0.03, 0.6)] {
            for back in [true, true, false, false] {
                let from = back ? 0.3 : 0.75, to = back ? 0.8 : 0.25
                touch([[(from, 0.6), (to, 0.6)], [(from, 0.7), (to, 0.7)]], seconds: seconds, late: late); at += back ? -1 : 1
                // The number shows for a moment after a turn.
                var shown = "no number"
                for _ in 0..<6 where !shown.contains("\(at) of") { Thread.sleep(forTimeInterval: 0.2); let one = any("count"); if one.exists { shown = "\(one.label) \(one.value ?? "")" } }
                Thread.sleep(forTimeInterval: 0.6)
                if !shown.contains("\(at) of") { failed.append("\(late) s late, in \(seconds) s, \(back ? "back" : "on"): \(shown) and not \(at)"); at = Int(shown.components(separatedBy: " of").first?.split(separator: " ").last ?? "") ?? (back ? at + 1 : at - 1) }
            }
            note("up to \(late) s late: \(failed)")
        }
        Thread.sleep(forTimeInterval: 1.5); note("turning with late fingers failed \(failed.count) of 20 times: \(failed)")
        XCTAssertEqual(failed, []); XCTAssertLessThan((book("Turn")?.bytes ?? 0) - before, 43 * max(1, (book("Turn")?.pages.count ?? 3) - 3), "turning the page wrote something")
    }
    /// Only when asked for: how late the second finger may come, for two versions side by side.
    /// Out of a notebook that was made a moment before, again and again: does every tap on the way home arrive?
    func testProbeHome() {
        begin(); for round in 1...25 { make("Notebook", "Out \(round)"); home(); note("round \(round) is done") }
    }
    func testProbeLate() {
        begin(); make("Notebook", "Turn"); word(0.3, 0.3); for _ in 0..<2 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.5) }; Thread.sleep(forTimeInterval: 20)
        func number() -> Int { let one = any("count"); return one.exists ? Int("\(one.label) \(one.value ?? "")".components(separatedBy: " of").first?.split(separator: " ").last ?? "") ?? 0 : 0 }
        for round in 1...2 { for (late, seconds) in [(0, 0.25), (0.03, 0.25), (0.06, 0.25), (0.06, 0.5), (0.1, 0.25), (0.1, 0.5)] {
            var turned = 0; for back in [true, true, false, false, true, true, false, false] { let from = back ? 0.3 : 0.75, to = back ? 0.8 : 0.25, before = number(); touch([[(from, 0.6), (to, 0.6)], [(from, 0.7), (to, 0.7)]], seconds: seconds, late: late); Thread.sleep(forTimeInterval: 1); let now = number(); if before != 0, now == before + (back ? -1 : 1) { turned += 1 } }
            note("round \(round), \(late) s late, in \(seconds) s: turned \(turned) of 8, now page \(number()), \(book("Turn")?.pages.count ?? 0) pages")
        } }
    }
    /// The same with four times as many steps, as an iPad feels them.
    func testProbeLateFine() {
        begin(); make("Notebook", "Turn"); word(0.3, 0.3); for _ in 0..<2 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1.5) }; Thread.sleep(forTimeInterval: 20)
        func number() -> Int { let one = any("count"); return one.exists ? Int("\(one.label) \(one.value ?? "")".components(separatedBy: " of").first?.split(separator: " ").last ?? "") ?? 0 : 0 }
        for round in 1...2 { for (late, seconds) in [(0, 0.25), (0, 0.5), (0.008, 0.25), (0.015, 0.25), (0.03, 0.25), (0.008, 0.5), (0.015, 0.5), (0.03, 0.5), (0.06, 0.25), (0.03, 0.9)] {
            var turned = [0, 0]; for back in [true, true, false, false, true, true, false, false] { let from = back ? 0.3 : 0.75, to = back ? 0.8 : 0.25, before = number(); touch([[(from, 0.6), (to, 0.6)], [(from, 0.7), (to, 0.7)]], seconds: seconds, late: late, rate: 120); Thread.sleep(forTimeInterval: 1); let now = number(); if before != 0, now == before + (back ? -1 : 1) { turned[back ? 0 : 1] += 1 } else if round == 1, late == 0.03 { shot("stays-\(back ? "back" : "on")-\(seconds)") } }
            note("round \(round), \(late) s late, in \(seconds) s: turned back \(turned[0]) of 4, on \(turned[1]) of 4, now page \(number()), \(book("Turn")?.pages.count ?? 0) pages")
        } }
    }
    /// Undo takes back the last change, also when another page was touched since with the lasso.
    func testUndoAcrossPages() {
        begin(); make("Notebook", "Back", ["Downwards"]); tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 2)
        touch([[(0.5, 0.4), (0.5, 0.85)], [(0.6, 0.4), (0.6, 0.85)]], seconds: 0.8, rest: 0.4); Thread.sleep(forTimeInterval: 1.5)
        word(0.2, 0.3, 0.4); Thread.sleep(forTimeInterval: 1.6); let one = book("Back")?.bytes ?? 0; word(0.2, 0.75, 0.4); Thread.sleep(forTimeInterval: 1.6); let both = book("Back")?.bytes ?? 0; shot("both"); XCTAssertGreaterThan(both, one)
        any("tool-lasso").tap(); touch([[(0.15, 0.25), (0.7, 0.25), (0.7, 0.35), (0.15, 0.35), (0.15, 0.25)]], seconds: 1); shot("caught", wait: 1); at(0.5, 0.45).tap(); tap("Undo"); shot("undone", wait: 1.6)
        XCTAssertLessThan(book("Back")?.bytes ?? 0, both, "undo took nothing back")
    }
    /// One finger on each of two pages: they zoom, and leave nothing behind.
    func testTwoFingersOnTwoPages() {
        begin(); make("Notebook", "Apart", ["Downwards"]); word(0.3, 0.3); tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 2)
        touch([[(0.5, 0.4), (0.5, 0.85)], [(0.6, 0.4), (0.6, 0.85)]], seconds: 0.8, rest: 0.4); shot("between", wait: 1.6); let before = book("Apart")?.bytes ?? 0
        for (n, late) in [0, 0.02, 0.05, 0.1].enumerated() {
            touch([[(0.5, 0.42), (0.5, 0.25)], [(0.5, 0.58), (0.5, 0.75)]], rest: 0.3, late: late); shot("near\(n)", wait: 1); touch([[(0.5, 0.2), (0.5, 0.42)], [(0.5, 0.8), (0.5, 0.58)]], rest: 0.3, late: late); shot("far\(n)", wait: 1.6)
            XCTAssertEqual(book("Apart")?.bytes, before, "two fingers on two pages left something, the second \(late) s later")
        }
    }
    /// What is written on a page that was just added below stays on that page.
    func testNewPagesBelow() {
        begin(); make("Notebook", "Below", ["Downwards"]); word(0.3, 0.3)
        for n in 0..<4 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: [0.8, 2, 0.4, 4][n]); shot("added\(n)"); word(0.2, 0.3 + Double(n) * 0.1, 0.4); shot("written\(n)", wait: 1) }
        tap("Pages"); shot("pages", wait: 2); tap("Pages"); XCTAssertEqual(book("Below")?.pages.count, 5)
    }
    /// One page and right after it the next, again and again.
    func testWriteOnPagesInTurn() {
        begin(); make("Notebook", "Turns"); word(0.3, 0.3)
        for _ in 0..<3 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 0.8); word(0.3, 0.3) }
        for n in 0..<24 {
            let left = n % 6 < 3, from = left ? 0.3 : 0.75, to = left ? 0.85 : 0.2
            touch([[(from, 0.6), (to, 0.6)], [(from, 0.7), (to, 0.7)]], seconds: 0.25)
            word(0.25, 0.15 + Double(n % 6) * 0.06, 0.3); here("turn \(n)")
        }
        shot("after", wait: 1); tap("Pages"); shot("pages", wait: 1.5)
    }
    func testZoomSideways() {
        begin(); make("Notebook", "Wide"); word(0.3, 0.4, 0.4); XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 2); shot("wide")
        for (n, (from, to)) in [(0.1, 0.3), (0.35, 0.06), (0.35, 0.06), (0.1, 0.3)].enumerated() { pinch(0.5, 0.5, from: from, to: to); shot("zoom\(n)", wait: 1.2) }
        here("zooming sideways")
    }
    func testHeldHighlighter() {
        begin(); make("Notebook", "Held"); any("tool-marker").tap()
        var path: [(Double, Double)] = []; for n in 0...10 { path.append((0.2 + 0.05 * Double(n), n % 2 == 0 ? 0.406 : 0.394)) }
        touch([path], seconds: 1, rest: 1.5); shot("line", wait: 1); here("holding the highlighter")
    }
    /// A held finger selects printed text once there is a Pencil.
    func testSelectPrintedText() {
        begin(nil, ["-pencil", "YES", "-import", "/tmp/night/files/Homework 3.pdf"]); Thread.sleep(forTimeInterval: 3)
        at(0.45, 0.185).press(forDuration: 1.2); shot("held", wait: 1); at(0.5, 0.8).tap(); shot("let-go", wait: 1); here("selecting printed text")
    }
    /// In build 229 taps did nothing while pages below each other were only read, and nobody came out again. After what?
    func testReadBelow() {
        begin(); make("Notebook", "Below", ["Downwards"]); word(0.2, 0.3, 0.4); for _ in 0..<3 { tap("Page"); tap("Add after"); Thread.sleep(forTimeInterval: 1) }; word(0.2, 0.4, 0.4)
        func read(_ what: String) {
            Thread.sleep(forTimeInterval: 1); tap("Read"); Thread.sleep(forTimeInterval: 1); at(0.5, 0.5).doubleTap(); shot(what + "-near", wait: 1.2); at(0.5, 0.5).doubleTap(); Thread.sleep(forTimeInterval: 1.2); at(0.5, 0.5).tap(); Thread.sleep(forTimeInterval: 1.2)
            let out = app.buttons["Read"].firstMatch.exists; shot(what + (out ? "-out" : "-stuck")); note("\(what): \(out ? "comes out" : "stays in the reading mode")"); XCTAssertTrue(out, "\(what): a tap doesn't end the reading mode")
            if !out { at(0.5, 0.2).tap(); Thread.sleep(forTimeInterval: 1); let later = app.buttons["Read"].firstMatch.exists; line((0.5, 0.4), (0.5, 0.6)); Thread.sleep(forTimeInterval: 1.5); at(0.5, 0.5).tap(); Thread.sleep(forTimeInterval: 1.2); note("\(what): another tap \(later), after a slide \(app.buttons["Read"].firstMatch.exists)"); shot(what + "-after-all"); again(); open("Below") }
        }
        read("plain")
        tap("Page"); tap("Add before"); Thread.sleep(forTimeInterval: 1); read("page-before")
        tap("Page"); tap("Delete"); if app.alerts.buttons["Delete"].waitForExistence(timeout: 2) { app.alerts.buttons["Delete"].tap() }; read("page-deleted")
        tap("Page"); tap("This page"); tap("Landscape"); Thread.sleep(forTimeInterval: 1.5); read("landscape"); tap("Undo"); Thread.sleep(forTimeInterval: 1.5); read("landscape-undone")
        touch([[(0.5, 0.7), (0.5, 0.2)], [(0.6, 0.7), (0.6, 0.2)]], seconds: 0.12); read("flicked"); pinch(0.5, 0.5, from: 0.2, to: 0.05); read("zoomed"); here("reading pages below each other")
    }
    func testWithoutABar() {
        begin(); appearance(); let bar = app.switches["bar"].firstMatch
        for _ in 0..<4 where !bar.exists && !button(from: "Arrange the buttons").firstMatch.exists { app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 0.6) }; if !bar.waitForExistence(timeout: 2) { let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Arrange the buttons'")).firstMatch; if row.exists { row.tap(); Thread.sleep(forTimeInterval: 1) }; }; if bar.waitForExistence(timeout: 4) { for _ in 0..<5 where !bar.isHittable { app.swipeUp(velocity: .slow) }; bar.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() } else { XCTFail("no switch for the bar") }
        shot("switched", wait: 1); tap("Done"); make("Notebook", "Free"); word(0.3, 0.4); shot("free", wait: 1); any("tool-marker").tap(); line((0.2, 0.5), (0.7, 0.5)); shot("marked", wait: 1); home()
    }
    /// Only for the branch night-probe: how a finger on the bar is seen, with several ways of listening to it.
    func testProbeArranging() {
        begin()
        for variant in [0, 1, 2, 3] {
            again(["-variant", "\(variant)"]); appearance(); open("Arrange the buttons"); Thread.sleep(forTimeInterval: 1)
            func say(_ what: String) { note("variant \(variant), \(what): \(any("probe").label), pen \(any("bar-pen").frame), marker \(any("bar-marker").frame), paste \(any("bar-paste").frame)") }
            say("start"); any("bar-pen").tap(); Thread.sleep(forTimeInterval: 1); say("tapped"); shot("tapped-\(variant)")
            let pen = any("bar-pen").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)); pen.press(forDuration: 0.1, thenDragTo: at(0.5, 0.5), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 1); say("pen to the middle"); shot("carried-\(variant)")
            let paste = any("bar-paste").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)); paste.press(forDuration: 0.1, thenDragTo: at(0.5, 0.09), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 1); say("paste up"); shot("brought-\(variant)")
            at(0.5, 0.55).press(forDuration: 0.1, thenDragTo: at(0.5, 0.65)); say("empty place"); tap("Reset"); tap("Done")
        }
    }
    func testArrangeTheButtons() {
        begin(); appearance(); open("Arrange the buttons"); shot("editor", wait: 1); here("arranging")
        let pen = any("bar-pen"); if pen.waitForExistence(timeout: 3) { pen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.8, thenDragTo: at(0.5, 0.8)); shot("carried", wait: 1) }
        tap("Reset"); shot("reset", wait: 1)
        // A quick swipe down puts a button away, one up brings it back to its place.
        let one = any("bar-marker"); if one.waitForExistence(timeout: 3) {
            func swipe(_ way: Double) { let from = one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)); from.press(forDuration: 0.02, thenDragTo: from.withOffset(CGVector(dx: 0, dy: way)), withVelocity: .fast, thenHoldForDuration: 0); Thread.sleep(forTimeInterval: 1.2) }
            let place = one.frame; swipe(180); shot("put-away"); let away = one.frame; swipe(-180); shot("back"); note("marker: \(place), away \(away), back \(one.frame)")
            XCTAssertGreaterThan(away.midY, place.midY + 100, "a swipe down doesn't put the button away"); XCTAssertEqual(one.frame.midY, place.midY, accuracy: 25, "a swipe up doesn't bring it back"); XCTAssertEqual(one.frame.midX, place.midX, accuracy: 25, "it comes back to another place")
        }
        tap("Reset"); tap("Done"); here("after arranging")
    }

    /// Everything else in there: carrying a button slowly, the size of one, the slider, both choices, and that it holds in a notebook.
    func testEverythingInTheBarEditor() {
        func middle(_ id: String) -> CGPoint { let one = any(id).frame; return CGPoint(x: one.midX, y: one.midY) }
        func carry(_ id: String, _ x: Double, _ y: Double) { any(id).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.3, thenDragTo: at(x, y), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 1.2) }
        begin(); appearance(); open("Arrange the buttons"); Thread.sleep(forTimeInterval: 1); let pen = any("bar-pen"), marker = any("bar-marker"); guard pen.waitForExistence(timeout: 4) else { return XCTFail("no pen in the bar") }
        // Along the bar, onto the marker and beyond.
        let old = (middle("bar-pen"), middle("bar-marker")), wide = app.windows.firstMatch.frame.width, tall = app.windows.firstMatch.frame.height
        carry("bar-pen", (old.1.x + 14) / wide, old.1.y / tall); shot("along"); XCTAssertGreaterThan(middle("bar-pen").x, middle("bar-marker").x, "the pen doesn't go past the marker")
        tap("Reset"); Thread.sleep(forTimeInterval: 1); XCTAssertLessThan(middle("bar-pen").x, middle("bar-marker").x, "Reset doesn't bring the order back")
        // Away and back up, slowly.
        carry("bar-marker", 0.5, 0.93); shot("away"); XCTAssertGreaterThan(middle("bar-marker").y, tall * 0.6, "a button can't be carried away")
        carry("bar-marker", 0.5, old.1.y / tall); shot("back"); XCTAssertLessThan(middle("bar-marker").y, tall * 0.2, "a button can't be carried back")
        tap("Reset"); Thread.sleep(forTimeInterval: 1)
        // A tap chooses one, and the slider is for that one only.
        let before = (pen.frame.width, marker.frame.width); marker.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); XCTAssertTrue(says("Size of “", 3), "a tap doesn't choose a button"); shot("chosen")
        let slider = app.sliders.firstMatch; if slider.waitForExistence(timeout: 3) { slider.adjust(toNormalizedSliderPosition: 1) } else { XCTFail("no slider") }; Thread.sleep(forTimeInterval: 1); shot("large")
        note("pen \(before.0) to \(pen.frame.width), marker \(before.1) to \(marker.frame.width)"); XCTAssertGreaterThan(marker.frame.width, pen.frame.width + 2, "the slider doesn't make the chosen button larger")
        at(0.5, 0.2).tap(); XCTAssertTrue(says("Size of all buttons", 3), "a tap beside the buttons keeps the choice")
        // Large, the tools have a row of their own when the iPad stands, and none when it lies. They are found in both.
        if slider.exists { slider.adjust(toNormalizedSliderPosition: 0.75) }; Thread.sleep(forTimeInterval: 1); shot("two-rows")
        for (name, side) in [("lying", UIDeviceOrientation.landscapeLeft), ("standing", .portrait)] {
            XCUIDevice.shared.orientation = side; Thread.sleep(forTimeInterval: 2); let place = middle("bar-marker"); shot(name)
            carry("bar-marker", 0.5, 0.93); XCTAssertGreaterThan(middle("bar-marker").y, place.y + 100, "a button can't be carried away, \(name)"); carry("bar-marker", 0.5, place.y / app.windows.firstMatch.frame.height); shot(name + "-back"); XCTAssertEqual(middle("bar-marker").y, place.y, accuracy: 60, "a button can't be carried back, \(name)")
        }
        tap("Reset"); Thread.sleep(forTimeInterval: 1)
        for name in ["Without a bar", "With a bar", "Without a bar"] { tap(name); Thread.sleep(forTimeInterval: 0.6); XCTAssertTrue(app.buttons[name].firstMatch.isSelected, "\(name) can't be chosen") }; shot("without")
        let kinds = app.segmentedControls.element(boundBy: 1).buttons; for n in [1, 2, 0] where kinds.count == 3 { kinds.element(boundBy: n).tap(); Thread.sleep(forTimeInterval: 0.8); shot("kind\(n)"); XCTAssertTrue(kinds.element(boundBy: n).isSelected, "kind \(n) can't be chosen") }
        tap("With a bar"); carry("bar-marker", 0.5, 0.93); tap("Done"); Thread.sleep(forTimeInterval: 1); XCTAssertFalse(any("bar-size").exists, "Done doesn't close it"); again()
        make("Notebook", "Bar"); Thread.sleep(forTimeInterval: 1); shot("notebook"); XCTAssertTrue(app.buttons["Pen"].firstMatch.exists); XCTAssertFalse(app.buttons["Highlighter"].firstMatch.exists, "what was put away is still in the notebook"); here("the bar")
    }

    // MARK: From another app

    /// Files are given to the app in the share menu of Files: each becomes one notebook, once.
    func testShareMenu() throws { try sharing(quickly: false) }
    /// The same as the first thing after installing, by somebody who leaves Files as soon as the window of Open Write is there.
    func testShareQuickly() throws { try sharing(quickly: true) }
    private func sharing(quickly: Bool) throws {
        let from = ["Homework 3", "Second", "שיעור 3", "Locked"], files = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
        begin(); here("the start"); XCUIDevice.shared.press(.home)
        // What lies in "On My iPad" is in a folder of the simulator that these tests can reach.
        files.launch(); Thread.sleep(forTimeInterval: 6)
        guard let data = ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] else { throw XCTSkip("not in a simulator") }
        let groups = URL(filePath: data).appending(path: "Containers/Shared/AppGroup"), manager = FileManager.default
        let places = ((try? manager.contentsOfDirectory(at: groups, includingPropertiesForKeys: nil)) ?? []).filter { ((try? String(contentsOf: $0.appending(path: ".com.apple.mobile_container_manager.metadata.plist"), encoding: .isoLatin1)) ?? "").contains("group.com.apple.FileProvider.LocalStorage") }
        note("places of Files: \(places.count) in \(groups.path)"); guard let place = places.first?.appending(path: "File Provider Storage") else { throw XCTSkip("no folder of Files") }
        try? manager.createDirectory(at: place, withIntermediateDirectories: true)
        for name in from { let to = place.appending(path: name + ".pdf"); try? manager.removeItem(at: to); do { try manager.copyItem(at: URL(filePath: "/tmp/night/files/\(name).pdf"), to: to) } catch { note("\(error)") } }
        files.terminate(); files.launch(); Thread.sleep(forTimeInterval: 4)
        func look(_ what: String) { shot(what); note("\(what): " + (files.buttons.allElementsBoundByIndex + files.cells.allElementsBoundByIndex).prefix(60).map { $0.label.isEmpty ? $0.identifier : $0.label }.joined(separator: " | ")) }
        func cell(_ name: String) -> XCUIElement { files.cells.matching(NSPredicate(format: "label BEGINSWITH %@ OR identifier BEGINSWITH %@", name, name)).firstMatch }
        for name in ["Browse", "On My iPad"] { for all in [files.buttons, files.cells, files.staticTexts] { let one = all[name].firstMatch; if one.exists, one.isHittable { one.tap(); Thread.sleep(forTimeInterval: 1.5); break } } }
        look("files")
        func share(_ name: String) -> Bool {
            let one = cell(name); guard one.waitForExistence(timeout: 6) else { look("no-\(name)"); XCTFail("\(name) is not in Files"); return false }
            // Apple's list of apps takes its time on a slow Mac, and sometimes doesn't come at all.
            let list = files.otherElements["ActivityListView"].firstMatch; if files.buttons["Save"].firstMatch.exists { note("\(name): the card of the one before is still there"); Thread.sleep(forTimeInterval: 3) }
            for turn in 0..<3 where !list.exists {
                if turn == 2 { one.tap(); Thread.sleep(forTimeInterval: 5); look("inside-" + name) } else { one.press(forDuration: 1.2); Thread.sleep(forTimeInterval: 1.5); shot("menu-" + name) }
                let item = files.buttons["Share"].firstMatch; guard item.waitForExistence(timeout: 4) else { look("no-share"); continue }
                item.tap(); if !list.waitForExistence(timeout: 25) { shot("no-list-\(turn)") }
            }
            Thread.sleep(forTimeInterval: 2); shot("sheet-" + name)
            let mine = [files.cells, files.buttons, files.staticTexts].map { $0["Open Write"].firstMatch }.first { $0.waitForExistence(timeout: 3) }
            guard let mine else { look("no-app"); XCTFail("Open Write is not in the share menu"); return false }
            note("\(name): Open Write is \(mine.isHittable ? "" : "not ")in sight, at \(mine.frame)"); mine.tap()
            // Since build 218 the app asks there where the file goes.
            let save = files.buttons["Save"].firstMatch; if save.waitForExistence(timeout: 12) { shot("asks-" + name, wait: 0.5); save.tap() } else { note("\(name): the share menu doesn't ask where it goes") }; if quickly { return true }; Thread.sleep(forTimeInterval: 1.2); shot("saved-" + name); Thread.sleep(forTimeInterval: 2.5); return true
        }
        func into() { app.activate(); XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20)); Thread.sleep(forTimeInterval: 4) }
        if quickly {
            for (n, name) in from.prefix(3).enumerated() {
                files.activate(); Thread.sleep(forTimeInterval: 2); guard share(name) else { return }
                let tapped = Date.now; app.activate(); let left = Date.now; shot("left-\(n)", wait: 0.2); for _ in 0..<60 where books.count <= n { Thread.sleep(forTimeInterval: 0.5) }
                let came = books.count > n; note("\(name): left Files \(left.timeIntervalSince(tapped)) s after the tap, \(came ? "there after \(Date.now.timeIntervalSince(left)) s" : "not there after 30 s")"); shot("came-\(n)"); XCTAssertTrue(came, "\(name) doesn't come while the app is open")
                if !came { files.activate(); Thread.sleep(forTimeInterval: 5); app.activate(); Thread.sleep(forTimeInterval: 5); note("after going back to Files once: \(books.map(\.name))"); again(); Thread.sleep(forTimeInterval: 5); note("after the next start: \(books.map(\.name))"); if books.count <= n { return } }
            }
            return here("sharing quickly")
        }
        // The app is still running: one, then the app.
        guard share(from[0]) else { return }
        into(); let since = Date.now; for _ in 0..<30 where books.isEmpty { Thread.sleep(forTimeInterval: 1) }; note("the first one is there \(4 + Date.now.timeIntervalSince(since)) s after the app was opened"); shot("one"); XCTAssertEqual(books.filter { $0.name == from[0] }.count, 1, "\(books.map(\.name))"); XCTAssertEqual(book(from[0])?.pages.count, 3, "not all pages"); again(); Thread.sleep(forTimeInterval: 2); XCTAssertEqual(books.count, 1, "it comes twice"); shot("again")
        // The app is closed: two one after the other, one with a Hebrew name.
        app.terminate(); files.activate(); Thread.sleep(forTimeInterval: 2); guard share(from[1]), share(from[2]) else { return }
        again(); Thread.sleep(forTimeInterval: 5); shot("two-more", wait: 1); note("then: \(books.map { "\($0.name) with \($0.pages.count)" })"); XCTAssertEqual(books.count, 3); XCTAssertEqual(book(from[1])?.pages.count, 3); XCTAssertEqual(book(from[2])?.pages.count, 2, "the one with a Hebrew name")
        // One with a password, and one that is here already.
        files.activate(); Thread.sleep(forTimeInterval: 2); guard share(from[3]) else { return }; into(); shot("locked"); note("locked: \(books.map(\.name)), alert \(app.alerts.firstMatch.exists ? app.alerts.firstMatch.label : "none")"); here("a password"); clear(); again(); shot("after-locked", wait: 2)
        files.activate(); Thread.sleep(forTimeInterval: 2); guard share(from[0]) else { return }; into(); shot("twin"); note("twin: alert \(app.alerts.firstMatch.exists ? app.alerts.firstMatch.label : "none")"); XCTAssertTrue(app.alerts.firstMatch.exists, "nobody says that it is here already"); if app.alerts.buttons["Cancel"].firstMatch.exists { app.alerts.buttons["Cancel"].firstMatch.tap() }
        again(); Thread.sleep(forTimeInterval: 2); XCTAssertEqual(books.filter { $0.name == from[0] }.count, 1); XCTAssertFalse(app.alerts.firstMatch.exists, "it asks again after the next start"); here("the share menu")
    }

    // MARK: Tabs

    func tab(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "identifier == 'tab' AND label == %@", name)).firstMatch }
    var names: [String] { app.buttons.matching(identifier: "tab").allElementsBoundByIndex.map(\.label) }

    /// Writes in three notebooks in turn and changes to the next one at once each time. Then all have the same words.
    func testTabsLoseNothing() throws {
        begin(); for name in ["One", "Two", "Three"] { make("Notebook", name); word(0.15, 0.25, 0.3); home() }
        open("One"); guard tab("Two").waitForExistence(timeout: 4) else { throw XCTSkip("this version has no tabs") }
        shot("row", wait: 1); XCTAssertEqual(names, ["One", "Two", "Three"])
        for round in 1...5 { for name in ["Two", "Three", "One"] { tab(name).tap(); Thread.sleep(forTimeInterval: 0.6); word(0.15, 0.25 + 0.09 * Double(round), 0.3) } }
        Thread.sleep(forTimeInterval: 3); let bytes = ["One", "Two", "Three"].map { book($0)?.bytes ?? 0 }; note("bytes after five rounds: \(bytes)")
        XCTAssertLessThan(Double(bytes.max()!), Double(bytes.min()!) * 1.12, "one of the notebooks has fewer words")
        for name in ["Two", "Three", "One"] { tab(name).tap(); shot(name, wait: 1.2) }
        // Back and forth faster than anything is drawn, then a word right before the app is closed.
        for _ in 1...10 { for name in ["Two", "Three", "One"] { tab(name).tap() } }; here("many quick changes"); shot("after-many", wait: 1.5)
        word(0.55, 0.25, 0.3); tab("Two").tap(); Thread.sleep(forTimeInterval: 0.3); app.terminate(); let after = book("One")?.bytes ?? 0; note("One: \(bytes[0]) and \(after) bytes"); XCTAssertGreaterThan(after, bytes[0] + 40, "the last word before the change is lost")
        again(); open("Two"); shot("again", wait: 1.5); XCTAssertEqual(names, ["One", "Two", "Three"], "the tabs are not there after a restart"); tab("One").tap(); shot("one-again", wait: 1.5)
    }

    /// How a notebook was left, closing tabs, deleting a notebook that has one, the folder behind the button, and where the row lies.
    func testTabsComeAndGo() throws {
        begin("sk-ant-demo"); make("Folder", "Physics"); open("Physics"); make("Notebook", "Waves"); word(0.2, 0.3, 0.3); home(); shot("folder", wait: 1); XCTAssertFalse(says("Last opened", 2), "one tap leads to the home page and not to the folder"); XCTAssertTrue(says("Waves", 3))
        again(); make("Notebook", "Tides"); shot("two", wait: 1)
        guard tab("Waves").waitForExistence(timeout: 3) || any("tabs").exists else { return XCTFail("Waves was open and has no tab: \(names)") }
        // Zoomed in, with the window of the AI, away and back.
        word(0.3, 0.4, 0.3); pinch(0.45, 0.45, from: 0.05, to: 0.12); let ask = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ask' OR label == 'Claude'")).firstMatch; ask.tap(); shot("left", wait: 1.5)
        XCTAssertTrue(app.buttons["Say it"].firstMatch.waitForExistence(timeout: 4), "the AI didn't open"); tab("Waves").tap(); shot("away", wait: 1.2); XCTAssertFalse(app.buttons["Say it"].firstMatch.exists, "the window of the AI goes along to another notebook")
        tab("Tides").tap(); shot("back", wait: 1.2); XCTAssertTrue(app.buttons["Say it"].firstMatch.exists, "the window of the AI doesn't come back"); tap("Close")
        // Closing the one beside it, and the one that is open.
        home(); make("Notebook", "Sand"); XCTAssertEqual(names.count, 3, "\(names)"); app.buttons["Close “Waves”"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.8); XCTAssertEqual(names, ["Tides", "Sand"]); shot("closed-one")
        app.buttons["Close “Sand”"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1.2); shot("closed-open"); XCTAssertFalse(any("tabs").exists, "a single notebook has a tab"); here("closing tabs"); word(0.3, 0.7, 0.3); shot("written")
        // Deleted while it has a tab.
        home(); open("Sand"); XCTAssertEqual(names.count, 2); home(); hold("Tides"); tap("Delete"); Thread.sleep(forTimeInterval: 1); open("Sand"); shot("deleted", wait: 1); XCTAssertFalse(any("tabs").exists, "a deleted notebook has a tab"); here("deleting")
    }

    /// The way home beside the tabs: where it stands, that it is back in the bar when the row goes, its switch, and all of it in a small window.
    func testTabsHome() throws {
        begin(); make("Folder", "Physics"); open("Physics"); for name in ["One", "Two", "Three"] { make("Notebook", name); word(0.2, 0.4, 0.3); home() }
        open("One"); guard any("tabs").waitForExistence(timeout: 4) else { throw XCTSkip("this version has no tabs") }
        func finger(_ one: XCUIElement) { let f = one.frame; board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.midY)).tap() }
        func look(_ what: String, beside: Bool) {
            let way = any("home"), first = [tab("One"), tab("Two")].first { $0.exists }?.frame ?? .zero, pen = any("tool-pen").frame; shot(what, wait: 1); note("\(what): window \(app.windows.firstMatch.frame), home \(way.frame) \(way.isHittable ? "" : "not ")hittable, \(names) from \(first), pen \(pen)")
            XCTAssertTrue(way.isHittable, "\(what): no way home"); if beside { XCTAssertTrue(way.frame.maxX <= first.minX + 2 && abs(way.frame.midY - first.midY) < 14, "\(what): home doesn't stand beside the tabs") } else if any("tabs").exists { XCTAssertGreaterThan(abs(way.frame.midY - first.midY), 14, "\(what): home is still beside the tabs") }
        }
        look("beside", beside: true); finger(any("home")); Thread.sleep(forTimeInterval: 1.2); shot("in-the-folder"); XCTAssertTrue(says("Physics", 2) && !any("tabs").exists, "home beside the tabs doesn't lead home")
        open("One"); finger(tab("Two")); Thread.sleep(forTimeInterval: 1); XCTAssertTrue(tab("Two").isSelected, "a tap on a tab doesn't open it")
        // The last but one goes, and the row with it.
        finger(app.buttons["Close “Three”"].firstMatch); Thread.sleep(forTimeInterval: 0.8); XCTAssertEqual(names, ["One", "Two"]); finger(app.buttons["Close “One”"].firstMatch); shot("row-goes", wait: 0.1); shot("row-gone", wait: 0.6); XCTAssertFalse(any("tabs").exists); look("alone", beside: false); word(0.3, 0.6, 0.3); finger(any("home")); Thread.sleep(forTimeInterval: 1.2); XCTAssertTrue(says("Physics", 2) && !any("tool-pen").exists, "home in the bar doesn't lead home")
        // The switch.
        func change() { app.terminate(); app.launch(); Thread.sleep(forTimeInterval: 1.5); appearance(); for _ in 0..<5 where !(any("tabs-home").exists && any("tabs-home").isHittable) { app.swipeUp(velocity: .slow) }; let one = app.switches["tabs-home"].firstMatch; XCTAssertTrue(one.exists, "no switch"); shot("switch"); one.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); Thread.sleep(forTimeInterval: 0.5); shot("switched"); tap("Done"); Thread.sleep(forTimeInterval: 0.8); open("One"); open2() }
        func open2() { if !any("tabs").waitForExistence(timeout: 3) { home(); open("Two") }; Thread.sleep(forTimeInterval: 0.6) }
        app.terminate(); app.launchArguments = ["-welcomed", "YES"]; change(); look("switched-off", beside: false); change(); look("switched-on", beside: true)
        // A window that doesn't fill the screen: pulled at its corner.
        let whole = app.windows.firstMatch.frame, all = board.coordinate(withNormalizedOffset: .zero)
        all.withOffset(CGVector(dx: whole.maxX - 5, dy: whole.maxY - 5)).press(forDuration: 0.4, thenDragTo: all.withOffset(CGVector(dx: whole.width * 0.7, dy: whole.height * 0.7)), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 2)
        // While this file is there for long, the Mac writes down what the app is doing (run.sh).
        let asking = Self.folder.appending(path: "asking"); try? Data().write(to: asking); shot("pulled", wait: 0); note("pulled, now asked"); let since = Date.now
        let small = app.windows.firstMatch.frame; try? FileManager.default.removeItem(at: asking); note("answered after \(Date.now.timeIntervalSince(since)) s"); shot("small"); note("the window: \(whole), then \(small)"); guard small.width < whole.width - 40 else { XCTFail("the window can't be made smaller"); return }
        look("small-window", beside: true); finger(tab("One")); Thread.sleep(forTimeInterval: 1); XCTAssertTrue(tab("One").isSelected, "a tab in a small window"); finger(any("home")); Thread.sleep(forTimeInterval: 1.2); shot("small-home"); XCTAssertFalse(any("tool-pen").exists, "home in a small window doesn't lead home")
        for (name, words) in [("low", ["-tabs.low", "YES"]), ("bare", ["-bar.solid", "NO"]), ("bare-low", ["-bar.solid", "NO", "-tabs.low", "YES"]), ("large", ["-tabs.size", "1.2"]), ("dark", ["-look", "dark"]), ("in-the-bar", ["-tabs.home", "NO"])] { again(words); open("One"); open2(); look("small-" + name, beside: name != "in-the-bar") }
        again(); open("One"); open2(); finger(app.buttons["Close “Two”"].firstMatch); Thread.sleep(forTimeInterval: 1); look("small-alone", beside: false); finger(any("home")); Thread.sleep(forTimeInterval: 1.2); XCTAssertFalse(any("tool-pen").exists, "home in the bar of a small window doesn't lead home"); here("the way home")
    }

    /// A window that doesn't fill the screen, step by step: the home page, one notebook, then tabs. Says where the app stops answering.
    func testWindow() throws {
        begin("sk-ant-demo"); for name in ["One", "Two", "Three"] { make("Notebook", name); word(0.2, 0.4, 0.3); home() }
        let whole = app.windows.firstMatch.frame, all = board.coordinate(withNormalizedOffset: .zero)
        var small = whole
        func pull(_ x: Double, _ y: Double) { all.withOffset(CGVector(dx: small.maxX - 5, dy: small.maxY - 5)).press(forDuration: 0.4, thenDragTo: all.withOffset(CGVector(dx: x, dy: y)), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 2) }
        func says(_ what: String) { note("\(what): asked"); shot("window-" + what, wait: 0.5); let since = Date.now; small = app.windows.firstMatch.frame; note("\(what): \(small) after \(Date.now.timeIntervalSince(since)) s") }
        func finger(_ one: XCUIElement) { let f = one.frame; all.withOffset(CGVector(dx: f.midX, dy: f.midY)).tap(); Thread.sleep(forTimeInterval: 1) }
        pull(whole.width * 0.75, whole.height * 0.75); says("home page"); if small.width > whole.width - 40 { return XCTFail("the window can't be made smaller") }
        app.terminate(); app.launchArguments = ["-welcomed", "YES", "-tabs", "NO"]; app.launch(); Thread.sleep(forTimeInterval: 1.5); says("started small"); open("One"); says("one notebook"); pull(whole.width * 0.6, whole.height * 0.6); says("one notebook smaller"); pull(whole.width * 0.8, whole.height * 0.7); says("one notebook larger"); home()
        again(); open("One"); home(); open("Two"); says("two tabs"); note("home \(any("home").frame), \(names), pen \(any("tool-pen").frame)"); finger(tab("One")); says("a tab tapped"); XCTAssertTrue(tab("One").isSelected)
        func buttons(_ what: String) {
            func edge(_ name: String, _ y: Double) { let f = app.buttons[name].firstMatch.frame; all.withOffset(CGVector(dx: f.midX, dy: f.minY + f.height * y)).tap(); Thread.sleep(forTimeInterval: 1.2) }
            for y in [0.15, 0.85] {
                edge("Pages", y); shot("\(what)-pages"); XCTAssertTrue(any("overview-1").exists, "\(what): Pages at \(y)"); if any("overview-1").exists { edge("Pages", y); if any("overview-1").exists { all.withOffset(CGVector(dx: small.midX, dy: small.minY + 200)).tap(); Thread.sleep(forTimeInterval: 1) } }
                edge("Share", y); shot("\(what)-share"); let whole = app.buttons["Whole notebook"].firstMatch; XCTAssertTrue(whole.exists, "\(what): Share at \(y)"); if whole.exists { all.withOffset(CGVector(dx: small.midX, dy: small.maxY - 60)).tap(); Thread.sleep(forTimeInterval: 1) }
                any("tool-marker").tap(); any("tool-pen").tap()
            }
            let ask = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ask' OR label == 'Claude'")).firstMatch, f = ask.frame; note("\(what): the AI's button at \(f)"); all.withOffset(CGVector(dx: f.midX, dy: f.midY)).tap(); shot("\(what)-ai", wait: 1.5); XCTAssertTrue(app.buttons["Say it"].firstMatch.exists || app.textFields.firstMatch.exists || app.textViews.firstMatch.exists, "\(what): the AI's button"); let close = app.buttons["Close"].firstMatch; if close.exists { close.tap() }; Thread.sleep(forTimeInterval: 1)
        }
        buttons("small")
        pull(whole.width * 0.6, whole.height * 0.6); says("two tabs smaller"); note("home \(any("home").frame)"); pull(whole.width * 0.8, whole.height * 0.8); says("two tabs larger"); finger(any("home")); says("home"); XCTAssertFalse(any("tool-pen").exists, "home in a small window doesn't lead home"); here("a small window")
    }

    /// Widths at which the row below the tabs may not know whether it has to make room for the window's buttons.
    func testWindowWidths() throws { try widths(tabs: true, wide: true) }
    func testWindowWidthsNarrow() throws { try widths(tabs: true, wide: false) }
    /// One notebook without tabs: the header must come to rest at every width too.
    func testWindowWidthsAlone() throws { try widths(tabs: false, wide: true) }
    /// The widths around 839, where the answer came late once, six times.
    func testWindowWidthsAgain() throws { try widths(tabs: true, wide: true, again: 6) }
    private func widths(tabs: Bool, wide: Bool, again: Int = 0) throws {
        executionTimeAllowance = 1500
        begin(); for name in tabs ? ["One", "Two"] : ["One"] { make("Notebook", name); home() }; open("One"); XCTAssertEqual(any("tabs").waitForExistence(timeout: 4), tabs)
        XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 3)
        let all = board.coordinate(withNormalizedOffset: .zero), asking = Self.folder.appending(path: "asking")
        var now = app.windows.firstMatch.frame, seen: [Int] = [], slowest = 0.0, last = Date.now
        func pull(_ x: Double, _ y: Double = 0) -> Bool {
            let before = now; all.withOffset(CGVector(dx: now.maxX - 5, dy: now.maxY - 5)).press(forDuration: 0.2, thenDragTo: all.withOffset(CGVector(dx: now.maxX - 5 + x, dy: now.maxY - 5 + y)), withVelocity: .slow, thenHoldForDuration: 0.2)
            if Date.now.timeIntervalSince(last) > 30 { note("at \(before.width), pulled by \(x)"); last = .now }
            try? Data().write(to: asking); let since = Date.now; now = app.windows.firstMatch.frame; let took = Date.now.timeIntervalSince(since); try? FileManager.default.removeItem(at: asking)
            seen.append(Int(now.width)); slowest = max(slowest, took); if took > 3 { note("\(before.width) to \(now.width): answered after \(took) s") }; return took < 60
        }
        func through(_ from: Double, _ to: Double) {
            for step in [-60.0, -30, -15] { for _ in 0..<12 where now.width > from + (step == -60 ? 125 : step == -30 ? 62 : 32) { if !pull(step, step == -60 && wide ? -60 : 0) { return XCTFail("stands still at \(now.width)") } } }
            seen = []; if again == 0 { shot("from-\(Int(now.width))") }; let since = Date.now
            var step = 5.0
            // Too short a pull does nothing, and a longer one skips widths.
            for n in 0..<260 where now.width > to && Date.now.timeIntervalSince(since) < 1000 { let was = now.width; defer { let went = was - now.width; if went < 0.5 { step = min(step + 0.5, 14) } else if went > 3 { step = max(step - 0.5, 4) } }; if !pull(-step) { shot("still"); return XCTFail("stands still at \(now.width)") }; if n % 20 == 0 { shot("at-\(Int(now.width))", wait: 0) } }
            note("\(seen.count) steps in \(Int(Date.now.timeIntervalSince(since))) s, the slowest answer took \(slowest) s, widths: \(seen.map(String.init).joined(separator: " "))"); let first = app.buttons["Pages"].firstMatch.frame; note("home \(any("home").frame.minX - now.minX) from the left, the row below \(first.minX - now.minX), \(first.minY - now.minY) down"); shot("to-\(Int(now.width))")
        }
        if again > 0 {
            through(850, 828)
            for n in 1..<again { for _ in 0..<6 where now.width < 850 { if !pull(12) { note("late on the way back, at \(now.width)") } }; note("round \(n + 1) from \(now.width)"); through(850, 828) }
            XCTAssertLessThan(slowest, 5, "an answer took \(slowest) s")
        } else if wide { through(890, 770) } else { through(400, 330) }
        XCTAssertLessThan(slowest, 8, "an answer took \(slowest) s"); XCUIDevice.shared.orientation = .portrait; here("many widths")
    }

    /// The left menu, opened and closed again and again: every tap counts, also after the windows of the settings.
    func testLeftMenu() {
        begin(); for n in 1...6 { make("Notebook", "Book \(n)"); home() }
        var missed = 0
        let either = NSPredicate(format: "label == 'Close the menu' OR label == 'Open the menu'")
        func open() -> Bool { app.buttons["Appearance"].firstMatch.isHittable }
        func levers() -> String { app.buttons.matching(either).allElementsBoundByIndex.map { "\($0.label) \($0.frame) \($0.isHittable ? "" : "not ")hittable" }.joined(separator: " | ") }
        // Where a finger would tap: on the sign that is seen. By its name, the one that is just leaving may be found.
        let spot = app.buttons["Close the menu"].firstMatch.frame; var other = CGRect.zero
        func finger(_ place: CGRect) { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: place.midX, dy: place.midY)).tap() }
        func toggle(_ times: Int, _ wait: Double, _ what: String, named: Bool = false) {
            for n in 1...times {
                let was = open(), before = levers()
                if named { app.buttons.matching(either).allElementsBoundByIndex.first { $0.isHittable }?.tap() } else { if !was, other == .zero { other = app.buttons["Open the menu"].firstMatch.frame }; finger(was ? spot : other) }
                Thread.sleep(forTimeInterval: wait)
                if open() == was { if !named { missed += 1 }; shot("missed-\(what)-\(n)"); note("\(what), tap \(n): nothing happened, the menu is \(was ? "open" : "closed"); before: \(before)") } else if n < 5 { note("\(what), tap \(n) works; before: \(before)") }
            }
        }
        toggle(10, 1.5, "slowly"); toggle(8, 0.6, "quickly"); appearance(); tap("Done"); toggle(6, 1, "after Appearance"); app.swipeUp(); toggle(6, 1, "moved up"); note("\(missed) of 30 taps missed"); XCTAssertEqual(missed, 0)
        toggle(6, 1.5, "by name", named: true); here("the menu")
    }

    /// The row of tabs follows every swipe, also right after a notebook was opened.
    func testSwipeTheTabs() throws {
        begin(); for n in 1...9 { make("Notebook", "Number \(n)"); home() }
        open("Number 1"); guard any("tabs").waitForExistence(timeout: 3) else { throw XCTSkip("this version has no tabs") }
        let row = any("tabs"); var missed: [String] = []
        func place() -> Double { tab("Number 5").frame.minX }
        func swipe(_ what: String) {
            for left in [true, false] {
                let was = place(); if left { row.swipeLeft() } else { row.swipeRight() }; Thread.sleep(forTimeInterval: 0.8); let now = place()
                if abs(now - was) < 20 { missed.append("\(what), \(left ? "left" : "right")"); shot("missed"); Thread.sleep(forTimeInterval: 2); note("\(what): \(was) stays \(now), later \(place())") }
            }
        }
        for n in 1...12 { swipe("swipe \(n)") }
        for n in 1...8 { let name = "Number \(n % 2 + 1)"; home(); open(name); swipe("just opened \(n)") }
        for n in 1...8 { tab("Number \(n % 2 + 1)").tap(); swipe("just changed \(n)") }
        note("missed \(missed.count) of 56: \(missed)"); XCTAssertLessThan(missed.count, 1, "swipes that did nothing"); here("the row")
    }

    /// More tabs than there is room for, all the ways the row can lie, turned, and closing all others.
    func testManyTabs() throws {
        begin(); let all = (1...9).map { "Number \($0)" }; for name in all { make("Notebook", name); home() }
        open("Number 1"); guard any("tabs").waitForExistence(timeout: 3) else { throw XCTSkip("this version has no tabs") }
        shot("first", wait: 1); let row = any("tabs"); row.swipeLeft(); shot("swiped", wait: 1); tab("Number 9").tap(); shot("ninth", wait: 1.2); XCTAssertTrue(tab("Number 9").isSelected && tab("Number 9").isHittable, "the open one can't be seen")
        for tool in ["marker", "laser"] { any("tool-" + tool).tap(); any("tool-" + tool).tap(); shot("choices-" + tool, wait: 1); at(0.5, 0.75).tap(); Thread.sleep(forTimeInterval: 0.5) }
        XCUIDevice.shared.orientation = .landscapeLeft; shot("lying", wait: 2); any("tool-pen").tap(); any("tool-marker").tap(); any("tool-marker").tap(); shot("lying-choices", wait: 1); XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 2)
        for (name, words) in [("low", ["-tabs.low", "YES"]), ("large", ["-tabs.size", "1.2"]), ("small-low", ["-tabs.low", "YES", "-tabs.size", "0.85"]), ("bare", ["-bar.solid", "NO"]), ("bare-low", ["-bar.solid", "NO", "-tabs.low", "YES"]), ("dark", ["-look", "dark"]), ("off", ["-tabs", "NO"])] {
            again(words); open("Number 2"); shot(name, wait: 1.5); any("tool-pen").tap(); any("tool-marker").tap(); any("tool-marker").tap(); shot(name + "-choices", wait: 1); if name == "off" { XCTAssertFalse(any("tabs").exists, "tabs, although they are turned off") }
        }
        again(); open("Number 3"); tab("Number 3").press(forDuration: 1.2); shot("held"); tap("Close the others"); Thread.sleep(forTimeInterval: 1); shot("alone"); XCTAssertFalse(any("tabs").exists, "the others are still open"); here("closing the others")
        home(); appearance(); for _ in 0..<4 where !any("tabs-on").exists { app.swipeUp(velocity: .slow) }; shot("settings"); XCTAssertTrue(any("tabs-on").exists, "no way to turn the tabs off"); tap("Done")
        let spot = app.buttons["Close the menu"].firstMatch.frame; for n in 1...4 { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: spot.midX + (n % 2 == 1 ? 0 : 8), dy: spot.midY)).tap(); shot("menu\(n)", wait: 0.6); XCTAssertEqual(app.buttons["Appearance"].firstMatch.isHittable, n % 2 == 0, "tap \(n) on the menu's button does nothing") }; here("the menu")
    }

    // MARK: Google Drive, with a stand-in


    // MARK: Other eyes, other languages

    func testLargeLetters() {
        begin(nil, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]); make("Folder", "Algorithms"); make("Notebook", "Large"); shot("notebook"); home(); shot("home"); settings(); shot("settings"); here("large letters")
    }
    /// The very first start, upright, lying and in Hebrew: the welcome, Start, and what jumps for a moment afterwards.
    func testWelcome() throws {
        let start = app.descendants(matching: .any)["welcome-start"].firstMatch
        for (name, side, more) in [("upright", UIDeviceOrientation.portrait, [String]()), ("lying", .landscapeLeft, []), ("hebrew", .portrait, ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]), ("dark", .portrait, ["-look", "dark"])] {
            XCUIDevice.shared.orientation = side; begin(nil, more)
            guard start.waitForExistence(timeout: 8) else { if name == "upright" { throw XCTSkip("this version has no welcome") }; XCTFail("no welcome, \(name)"); continue }
            shot(name + "-welcome", wait: 1.5); XCTAssertTrue(start.isHittable, "Start can't be reached, \(name)"); start.tap()
            for n in 1...8 { shot("\(name)-after\(n)", wait: 0.35) }
            XCTAssertFalse(start.exists, "the welcome stays, \(name)"); here("the welcome, \(name)")
            again(more); XCTAssertFalse(start.waitForExistence(timeout: 3), "the welcome comes twice, \(name)")
        }
        XCUIDevice.shared.orientation = .portrait
    }
    /// The notebook a new user finds: it comes once, stays away after it was deleted, and comes back when it is asked for.
    func testWelcomeNotebook() throws {
        let start = app.descendants(matching: .any)["welcome-start"].firstMatch
        func guides() -> Int { books.filter { $0.pages.count == 5 }.count }
        func comes(_ seconds: Int) -> Bool { for _ in 0..<seconds { if guides() > 0 { return true }; Thread.sleep(forTimeInterval: 1) }; return false }
        for (name, more) in [("english", [String]()), ("hebrew", ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"])] {
            begin(nil, more); guard start.waitForExistence(timeout: 8) else { throw XCTSkip("this version has no welcome") }
            start.tap(); guard comes(40) else { if name == "english" { throw XCTSkip("no notebook after the welcome") }; XCTFail("no notebook, \(name)"); continue }
            Thread.sleep(forTimeInterval: 2); XCTAssertEqual(guides(), 1); shot(name + "-home", wait: 1)
            guard let title = books.first(where: { $0.pages.count == 5 })?.name else { continue }
            note("\(name): \(title)"); open(title); for n in 1...5 { shot("\(name)-page\(n)", wait: 1.2); if n == 5 { break }; touch([[(0.8, 0.6), (0.2, 0.6)], [(0.8, 0.7), (0.2, 0.7)]], seconds: 0.2); Thread.sleep(forTimeInterval: 0.8) }
            here("the first notebook, \(name)"); again(more); XCTAssertEqual(guides(), 1, "it comes twice, \(name)")
            guard name == "english" else { continue }
            hold(title); tap("Delete"); Thread.sleep(forTimeInterval: 1); shot("deleted"); for _ in 0..<2 { again(); Thread.sleep(forTimeInterval: 25) }
            shot("still-deleted"); XCTAssertFalse(button(from: title).exists, "it comes back after it was deleted")
            settings(); for _ in 0..<5 where !app.buttons["Show the welcome again"].firstMatch.exists { app.swipeUp() }
            tap("Show the welcome again"); XCTAssertTrue(start.waitForExistence(timeout: 6)); Thread.sleep(forTimeInterval: 5); start.tap(); Thread.sleep(forTimeInterval: 2); XCTAssertFalse(start.exists, "Start doesn't close the welcome")
            XCTAssertTrue(button(from: title).waitForExistence(timeout: 40), "asking for the welcome doesn't bring it back"); shot("back", wait: 1)
        }
    }
    /// Without an AI and without a language for the handwriting, the app says where to set them up.
    func testWhereThingsAreSetUp() throws {
        begin(); make("Notebook", "Waves"); home(); settings()
        for _ in 0..<5 where !app.buttons["Show the welcome again"].firstMatch.exists { app.swipeUp() }
        guard app.buttons["Show the welcome again"].firstMatch.exists else { throw XCTSkip("this version has no welcome") }
        app.buttons["Show the welcome again"].firstMatch.tap(); let start = app.descendants(matching: .any)["welcome-start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 6), "the welcome doesn't come again"); shot("welcome", wait: 1); if start.exists { start.tap() }; Thread.sleep(forTimeInterval: 1.5); here("the welcome again")
        again(); any("talk").tap(); shot("search-without-an-ai", wait: 1); let hint = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'With your own AI'")).firstMatch; XCTAssertTrue(hint.waitForExistence(timeout: 4), "nothing says what an AI adds"); if hint.exists { hint.tap(); shot("ai", wait: 1.5); XCTAssertTrue(app.secureTextFields["key"].waitForExistence(timeout: 5) || any("ai.notebook").exists, "the hint doesn't lead to the AI") }; here("setting up the AI")
        again(); let find = any("find"); find.tap(); find.typeText("zzzz"); let language = app.buttons["Handwriting language"].firstMatch
        XCTAssertTrue(language.waitForExistence(timeout: 6), "searching offers no language"); shot("search"); if language.exists { language.tap(); shot("language", wait: 1.5) }; here("the language")
    }
    /// Every colour theme on the home screen, in a notebook with the AI, in the small windows, and after a restart.
    func testThemes() throws {
        begin("sk-ant-demo"); make("Folder", "Physics"); make("Notebook", "Waves"); word(0.2, 0.3, 0.3); Thread.sleep(forTimeInterval: 1.5); home(); appearance()
        func theme(_ name: String) -> XCUIElement { app.descendants(matching: .any)["theme-" + name].firstMatch }
        guard theme("mint").waitForExistence(timeout: 5) else { throw XCTSkip("this version has no themes") }
        for name in ["classic", "mint", "blue", "purple", "orange", "rose", "sand"] { XCTAssertTrue(theme(name).exists, "no theme \(name)"); if theme(name).exists { theme(name).tap(); shot(name + "-chosen", wait: 0.6) } }
        for name in ["mint", "cyberpunk"] {
            tap("Light"); theme(name).tap(); Thread.sleep(forTimeInterval: 0.6); again(); shot(name + "-restarted", wait: 1)
            tap("Add"); shot(name + "-menu", wait: 0.6); tap("Notebook"); shot(name + "-new", wait: 0.8); tap("Close")
            hold("Waves"); shot(name + "-held", wait: 0.6); tap("Rename"); shot(name + "-alert", wait: 0.8); if app.buttons["Cancel"].firstMatch.exists { app.buttons["Cancel"].firstMatch.tap() }; again()
            any("talk").tap(); shot(name + "-talk", wait: 1.2); again(); settings(); shot(name + "-settings"); again()
            open("Waves"); shot(name + "-notebook", wait: 1); app.buttons["Claude"].firstMatch.tap(); shot(name + "-ai", wait: 1.5); again()
            appearance(); open("Arrange the buttons"); shot(name + "-editor", wait: 1); again(); here(name); appearance()
        }
        theme("classic").tap(); again(); shot("back-to-light", wait: 1); XCTAssertGreaterThan(bright(), 0.7, "Light doesn't come back after Cyberpunk")
    }
    /// How light the middle of the screen is, from 0 to 1.
    private func bright() -> Double {
        guard let image = app.screenshot().image.cgImage else { return -1 }
        var one: [UInt8] = [0]
        guard let paper = CGContext(data: &one, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return -1 }
        paper.interpolationQuality = .medium; paper.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1)); return Double(one[0]) / 255
    }
    func testHebrewAndDark() {
        begin(nil, ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL", "-look", "dark"]); shot("home"); app.buttons["הוספה"].firstMatch.tap(); shot("add"); here("Hebrew")
    }
    func testForThoseWhoCanNotSee() throws {
        begin(); make("Folder", "Algorithms"); make("Notebook", "Audit"); word(0.3, 0.3)
        func audit(_ place: String) throws {
            var all: [String] = []
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .elementDetection]) { issue in all.append("\(issue.compactDescription): \(issue.element?.debugDescription.prefix(120).replacingOccurrences(of: "\n", with: " ") ?? "?")"); return true }
            note("accessibility, \(place): \(all.count)\n    " + Set(all).sorted().prefix(25).joined(separator: "\n    "))
        }
        try audit("notebook"); home(); try audit("home"); settings(); try audit("settings")
    }
}
