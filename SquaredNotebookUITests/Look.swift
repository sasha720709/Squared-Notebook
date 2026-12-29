import PencilKit
import XCTest

final class Look: XCTestCase {
    let app = XCUIApplication()
    var n = 0
    func shot(_ name: String, wait: Double = 0.7) {
        Thread.sleep(forTimeInterval: wait)
        n += 1
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: String(format: "/tmp/shots/%@%02d-%@.png", ProcessInfo.processInfo.environment["TAG"] ?? "", n, name)))
    }
    func at(_ x: Double, _ y: Double) -> XCUICoordinate { app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    func line(_ a: (Double, Double), _ b: (Double, Double)) { at(a.0, a.1).press(forDuration: 0.05, thenDragTo: at(b.0, b.1)) }
    func tap(_ name: String) { let b = app.buttons[name].firstMatch; if b.waitForExistence(timeout: 4) { b.tap() } else { print("LOOK missing \(name)") } }
    /// An item of the edit menu, whatever kind of element it is.
    func item(_ name: String) {
        for all in [app.menuItems, app.buttons, app.staticTexts, app.otherElements] {
            let e = all[name].firstMatch
            if e.waitForExistence(timeout: 1.5) { e.tap(); return }
        }
        print("LOOK no item \(name)")
    }
    func make(_ title: String) {
        app.launch(); sleep(2); tap("Add"); item("New notebook")
        let name = app.alerts.textFields.firstMatch
        _ = name.waitForExistence(timeout: 5); name.typeText(title); app.alerts.buttons["OK"].tap()
    }
    /// One finger along a path, which the public calls can't do.
    func draw(_ points: [(Double, Double)], seconds: Double = 0.8) { touch([points], seconds: seconds) }
    /// Two fingers that meet or part around a point, and rest before they lift.
    func pinch(_ x: Double, _ y: Double, from a: Double, to b: Double, seconds: Double = 0.9) {
        touch([[(x, y - a), (x, y - b)], [(x, y + a), (x, y + b)]], seconds: seconds, rest: 0.35)
    }
    /// Holds first, so that things lift, then drags slowly.
    func drag(_ a: XCUIElement, onto b: XCUIElement) {
        let size = app.windows.firstMatch.frame.size
        func middle(_ e: XCUIElement) -> (Double, Double) { (e.frame.midX / size.width, e.frame.midY / size.height) }
        let p = middle(a), q = middle(b)
        touch([[p, (p.0 + 0.02, p.1 + 0.02), (q.0 + 0.05, q.1 + 0.02), q]], seconds: 1.6, rest: 0.8, hold: 0.9)
    }
    func touch(_ fingers: [[(Double, Double)]], seconds: Double, rest: Double = 0, hold: Double = 0) {
        typealias Start = @convention(c) (AnyObject, Selector, CGPoint, Double) -> AnyObject
        typealias Move = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Void
        typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
        typealias Named = @convention(c) (AnyObject, Selector, NSString, Int) -> AnyObject
        typealias Add = @convention(c) (AnyObject, Selector, AnyObject) -> Void
        typealias Go = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> Bool
        func call<T>(_ object: AnyObject, _ name: String, _ type: T.Type) -> (T, Selector) {
            let selector = NSSelectorFromString(name)
            return (unsafeBitCast(class_getMethodImplementation(object_getClass(object), selector)!, to: type), selector)
        }
        func alloc(_ name: String) -> AnyObject { (NSClassFromString(name)! as AnyObject).perform(NSSelectorFromString("alloc")).takeUnretainedValue() }
        let size = app.windows.firstMatch.frame.size
        var record = alloc("XCSynthesizedEventRecord")
        let named = call(record, "initWithName:interfaceOrientation:", Named.self); record = named.0(record, named.1, "draw", XCUIDevice.shared.orientation == .landscapeLeft ? 3 : 1)
        let add = call(record, "addPointerEventPath:", Add.self)
        for points in fingers {
            var spots: [CGPoint] = []
            for (a, b) in zip(points, points.dropFirst()) {
                let p = CGPoint(x: a.0 * size.width, y: a.1 * size.height), q = CGPoint(x: b.0 * size.width, y: b.1 * size.height)
                let steps = max(1, Int(hypot(q.x - p.x, q.y - p.y) / 6))
                for i in 0..<steps { let t = Double(i) / Double(steps); spots.append(CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t)) }
            }
            if let last = points.last { spots.append(CGPoint(x: last.0 * size.width, y: last.1 * size.height)) }
            var path = alloc("XCPointerEventPath")
            let start = call(path, "initForTouchAtPoint:offset:", Start.self); path = start.0(path, start.1, spots[0], 0)
            let move = call(path, "moveToPoint:atOffset:", Move.self), lift = call(path, "liftUpAtOffset:", Lift.self)
            for (i, spot) in spots.enumerated().dropFirst() { move.0(path, move.1, spot, hold + seconds * Double(i) / Double(spots.count)) }
            lift.0(path, lift.1, hold + seconds + rest)
            add.0(record, add.1, path)
        }
        let go = call(record, "synthesizeWithError:", Go.self); var error: NSError?
        if !go.0(record, go.1, &error) { print("LOOK drawing failed", error ?? "") }
        Thread.sleep(forTimeInterval: 0.25)
    }
    func word(_ x: Double, _ y: Double, _ wide: Double = 0.15) {
        draw((0...10).map { (x + wide * Double($0) / 10, y + ($0 % 2 == 0 ? 0.008 : -0.008)) })
    }
    func ring(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
        draw((0...36).map { let a = Double($0) / 36 * 2 * Double.pi; return (x + w * cos(a), y + h * sin(a)) })
    }
    func scribble(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ turns: Int = 14) {
        draw((0...turns).map { (x - w + 2 * w * Double($0) / Double(turns), y + ($0 % 2 == 0 ? h : -h)) })
    }
    func squeeze() { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("look.squeeze" as CFString), nil, nil, true) }
    func testPen() {
        continueAfterFailure = true
        print("LOOK range", PKEraserTool.EraserType.fixedWidthBitmap.validWidthRange, PKEraserTool.EraserType.fixedWidthBitmap.defaultWidth)
        make("Algorithms 1"); shot("new", wait: 1.5)
        word(0.15, 0.25); word(0.38, 0.25); word(0.6, 0.25); word(0.15, 0.32, 0.6); shot("words")
        scribble(0.455, 0.25, 0.09, 0.016); shot("scribbled", wait: 0.05); shot("gone")
        tap("Undo"); shot("undone"); tap("Redo"); shot("again")
        ring(0.225, 0.25, 0.11, 0.03); shot("ring"); at(0.225, 0.25).tap(); shot("tapped", wait: 1)
        at(0.02, 0.6).tap(); sleep(1); word(0.3, 0.5); shot("writes")
        ring(0.225, 0.25, 0.11, 0.03); at(0.33, 0.25).tap(); sleep(1); at(0.02, 0.6).tap(); shot("let-go")
        ring(0.225, 0.25, 0.11, 0.03); at(0.225, 0.25).tap(); sleep(1); at(0.225, 0.25).press(forDuration: 0.05, thenDragTo: at(0.4, 0.42)); shot("carried", wait: 1)
        at(0.02, 0.7).tap(); word(0.3, 0.6); shot("still-writes")
        ring(0.675, 0.25, 0.11, 0.03); at(0.675, 0.25).tap(); sleep(1); item("Ask Claude"); shot("asked", wait: 1.2)
        tap("Add the key")
        let key = app.secureTextFields["key"]; _ = key.waitForExistence(timeout: 5); key.tap(); key.typeText("sk-ant-demo"); tap("Save"); tap("Done"); shot("question", wait: 1)
        tap("send"); shot("answering", wait: 2.5); shot("answer", wait: 6)
        at(0.8, 0.5).press(forDuration: 0.05, thenDragTo: at(0.8, 0.6)); shot("beside")
        tap("Close"); shot("closed", wait: 1)
        app.buttons["tool-pen"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.5, 0.14), withVelocity: .default, thenHoldForDuration: 0.4); shot("bar-top", wait: 1); tap("tool-pen"); shot("bar-top-open"); line((0.5, 0.75), (0.7, 0.75)); shot("bar-top-writing")
        app.buttons["tool-pen"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.5, 0.95), withVelocity: .default, thenHoldForDuration: 0.4); sleep(1)
        tap("Claude"); shot("opened", wait: 1); tap("Claude"); sleep(1)
        squeeze(); shot("squeezed", wait: 1); tap("Eraser width"); shot("widths"); tap("Large eraser"); shot("large")
        line((0.2, 0.32), (0.45, 0.32)); shot("erased"); squeeze(); sleep(1); shot("squeezed-eraser"); tap("Small eraser"); line((0.55, 0.32), (0.75, 0.32)); shot("erased-small")
        tap("tool-eraser"); tap("tool-eraser"); shot("bar-widths"); tap("Medium eraser")
        squeeze(); sleep(1); tap("Ink 2"); word(0.2, 0.7); shot("blue")
        tap("tool-pen"); app.buttons["tool-lasso"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.97, 0.5), withVelocity: .default, thenHoldForDuration: 0.3); shot("bar-right")
        tap("Claude"); shot("bar-away", wait: 1); tap("Claude"); shot("bar-back", wait: 1)
        app.terminate(); app.launchArguments = ["-pencil", "YES"]; app.launch(); app.staticTexts["Algorithms 1"].firstMatch.tap(); shot("reopened", wait: 1.5)
        at(0.5, 0.8).press(forDuration: 0.05, thenDragTo: at(0.5, 0.62), withVelocity: .default, thenHoldForDuration: 0.3); shot("under-glass", wait: 1)
        tap("New page"); shot("second", wait: 1.2)
        at(0.9, 0.5).press(forDuration: 0.05, thenDragTo: at(0.5, 0.5), withVelocity: .slow, thenHoldForDuration: 0); shot("pull", wait: 0.1)
    }
    /// Filmed: fingers zoom, as they do beside a Pencil.
    func testZoom() {
        continueAfterFailure = true
        make("Algorithms 1"); sleep(1)
        for y in stride(from: 0.12, to: 0.95, by: 0.08) { word(0.1, y); word(0.4, y); word(0.7, y) }
        app.terminate(); app.launchArguments = ["-pencil", "YES"]; app.launch(); app.staticTexts["Algorithms 1"].firstMatch.tap(); shot("open", wait: 1.5)
        pinch(0.5, 0.5, from: 0.3, to: 0.1); shot("pinched", wait: 1)
        pinch(0.5, 0.4, from: 0.08, to: 0.28); shot("in", wait: 1); pinch(0.5, 0.5, from: 0.35, to: 0.05, seconds: 0.35); shot("out", wait: 1)
        XCUIDevice.shared.orientation = .landscapeLeft; shot("landscape", wait: 2)
        pinch(0.4, 0.5, from: 0.3, to: 0.2); shot("smaller", wait: 1); pinch(0.5, 0.5, from: 0.4, to: 0.1); shot("whole", wait: 1)
        tap("Claude"); shot("panel", wait: 1.2); tap("Claude"); shot("no-panel", wait: 1)
        pinch(0.5, 0.5, from: 0.1, to: 0.35); shot("large", wait: 1)
        XCUIDevice.shared.orientation = .portrait; shot("upright", wait: 2)
        tap("Claude"); shot("covered", wait: 1); at(0.4, 0.6).press(forDuration: 0.05, thenDragTo: at(0.1, 0.6), withVelocity: .default, thenHoldForDuration: 0.2); shot("pushed", wait: 1); tap("Claude"); shot("back", wait: 1)
    }
    // MARK: Folders, Drive, finding

    func press(_ start: String, long: Bool = false) {
        let e = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        guard e.waitForExistence(timeout: 6) else { print("LOOK no button \(start)"); return }
        if long { e.press(forDuration: 1.1) } else { e.tap() }
    }
    /// Out of a notebook: home, or to its folder.
    func out(_ to: String = "Home") { sleep(3); tap("home"); item(to); sleep(1) }
    func name(_ text: String) {
        let field = app.alerts.textFields.firstMatch
        guard field.waitForExistence(timeout: 5) else { print("LOOK nowhere to type \(text)"); return }
        field.typeText(text); app.alerts.buttons["OK"].tap(); sleep(1)
    }
    func add(_ what: String, _ text: String) { tap("Add"); item(what); name(text) }
    func write(_ lines: Int) { for i in 0..<lines { word(0.15, 0.2 + 0.07 * Double(i)); word(0.4, 0.2 + 0.07 * Double(i), 0.3) } }
    func any(_ name: String) -> XCUIElement { app.descendants(matching: .any)[name].firstMatch }
    func key() {
        tap("Settings"); sleep(1); app.swipeUp(); sleep(1); let key = app.secureTextFields["key"]
        if key.waitForExistence(timeout: 4) { key.tap(); key.typeText("sk-ant-demo"); tap("Save"); sleep(1) }
        tap("Done"); sleep(1)
    }
    func with(_ file: String?) { app.terminate(); app.launchArguments = file.map { ["-import", $0] } ?? []; app.launch(); sleep(3) }
    func rect(_ a: (Double, Double), _ b: (Double, Double)) { at(a.0, a.1).press(forDuration: 0.05, thenDragTo: at(b.0, b.1), withVelocity: .slow, thenHoldForDuration: 0.2) }
    /// Changes something on the stand-in Drive, behind the app's back.
    func control(_ query: String) {
        var read: InputStream?, write: OutputStream?
        Stream.getStreamsToHost(withName: "127.0.0.1", port: 8787, inputStream: &read, outputStream: &write)
        read?.open(); write?.open()
        let ask = Array("GET /control?\(query.replacingOccurrences(of: " ", with: "+")) HTTP/1.0\r\n\r\n".utf8)
        _ = write?.write(ask, maxLength: ask.count)
        var buffer = [UInt8](repeating: 0, count: 4000)
        let n = read?.read(&buffer, maxLength: buffer.count) ?? 0
        print("LOOK drive", String(decoding: buffer.prefix(max(n, 0)), as: UTF8.self).components(separatedBy: "\r\n").last ?? "")
        read?.close(); write?.close()
    }
    func signIn() {
        press("Sign in to Google Drive")
        let go = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Continue"].firstMatch
        if go.waitForExistence(timeout: 60) { shot("google"); go.tap() } else { print("LOOK no Google sheet") }
        sleep(4)
    }

    /// An imported page: up to the top, any area, the window that moves, the way home, reading.
    func testPage() {
        continueAfterFailure = true
        app.launch(); sleep(4); key(); with("/tmp/Homework 3.pdf"); shot("pdf", wait: 1)
        tap("tool-lasso"); rect((0.08, 0.38), (0.7, 0.46)); shot("area", wait: 1); item("Screenshot"); shot("screenshot", wait: 3); at(0.5, 0.9).tap(); sleep(1); at(0.5, 0.9).tap(); sleep(1)
        rect((0.08, 0.17), (0.75, 0.24)); sleep(1); item("Ask Claude"); shot("asked", wait: 1.2); any("type").tap(); any("type").typeText("Prove it"); tap("send"); shot("answer", wait: 9)
        let top = any("top"); print("LOOK top", top.exists, top.frame)
        top.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.2)).press(forDuration: 0.1, thenDragTo: at(0.35, 0.55), withVelocity: .slow, thenHoldForDuration: 0.2); shot("moved", wait: 1)
        let corner = any("resize"); print("LOOK corner", corner.frame); corner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.85, 0.92), withVelocity: .slow, thenHoldForDuration: 0.2); shot("larger", wait: 1)
        any("type").tap(); shot("typing", wait: 1.5); any("type").typeText("x\n"); sleep(1)
        tap("tool-pen"); at(0.95, 0.3).press(forDuration: 0.05, thenDragTo: at(0.1, 0.3), withVelocity: .slow, thenHoldForDuration: 0); shot("between", wait: 0.3); shot("next", wait: 1.5)
        tap("Close"); sleep(1); tap("Pages"); sleep(1); tap("Bookmark 2"); sleep(1); tap("Only bookmarks"); shot("bookmarks", wait: 1); tap("All pages"); sleep(1); any("overview-3").tap(); shot("third", wait: 1.2); at(0.8, 0.8).tap(); sleep(1)
        word(0.3, 0.3); shot("writing", wait: 0.1); shot("home-again", wait: 3); tap("home"); shot("popup", wait: 1); at(0.8, 0.8).tap(); sleep(1)
        tap("Read"); shot("reading", wait: 1.2); at(0.9, 0.6).press(forDuration: 0.05, thenDragTo: at(0.1, 0.6), withVelocity: .fast, thenHoldForDuration: 0); at(0.1, 0.6).press(forDuration: 0.05, thenDragTo: at(0.9, 0.6), withVelocity: .fast, thenHoldForDuration: 0); shot("reading-2", wait: 1.2); at(0.5, 0.5).tap(); shot("back", wait: 1.2)
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(2); shot("wide"); XCUIDevice.shared.orientation = .portrait; sleep(1)
    }
    /// The home page, twins, instructions, finding.
    func testHome() {
        continueAfterFailure = true
        app.launch(); sleep(4); shot("empty"); key(); add("New folder", "Algorithms"); press("Algorithms"); add("New notebook", "Lecture 4"); write(3); out("Algorithms"); shot("folder")
        tap("Instructions for Claude"); shot("instructions", wait: 1); tap("Cancel"); sleep(1); tap("Add"); shot("add", wait: 1); at(0.5, 0.8).tap(); sleep(1)
        with("/tmp/Homework 3.pdf"); out(); shot("home", wait: 2); with("/tmp/Homework 3.pdf"); shot("twin", wait: 1); app.alerts.buttons["Open it"].tap(); shot("opened", wait: 1.5); with(nil)
        with("/tmp/Homework 3.pdf"); app.alerts.buttons["Import again"].tap(); sleep(2); out(); sleep(6); shot("twice")
        let find = app.textFields["find"].firstMatch; find.tap(); find.typeText("BFS"); shot("looking", wait: 1); shot("found", wait: 9); find.typeText("\n"); shot("best", wait: 2); tap("home"); shot("popup", wait: 1); at(0.8, 0.8).tap(); sleep(1); tap("Read"); shot("read", wait: 1.2); at(0.5, 0.5).tap(); sleep(1); tap("home"); item("Lecture 4"); shot("switched", wait: 1.5); tap("Read"); shot("read-squares", wait: 1.2); at(0.5, 0.5).tap(); sleep(1)
        out(); find.tap(); find.typeText("nothing like this\n"); shot("nothing", wait: 4)
    }
    /// Typing in LaTeX: an imported page, and a change by saying so.
    func testType() {
        continueAfterFailure = true
        app.launch(); sleep(4); key(); with("/tmp/Homework 3.pdf"); tap("Share"); item("Typed, in LaTeX"); shot("form", wait: 1.5); tap("Type it"); shot("typing", wait: 5); shot("checking", wait: 9); print("LOOK typed", any("wish").waitForExistence(timeout: 120)); shot("result", wait: 2); app.swipeUp(); shot("result-2", wait: 1)
        let wish = any("wish"); wish.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap(); shot("wish-tapped", wait: 2); print("LOOK keyboard", app.keyboards.firstMatch.exists)
        if app.keyboards.firstMatch.exists { app.typeText("Call it changed") }; shot("wish"); tap("Change it"); print("LOOK change", Date()); shot("changing", wait: 1); for i in 1...6 { shot("changed-\(i)", wait: 8) }
        print("LOOK asks", Date()); print("LOOK changed", any("wish").waitForExistence(timeout: 60), Date()); tap("Edit the LaTeX"); shot("latex", wait: 1); tap("Cancel"); sleep(6); tap("Share"); shot("share", wait: 1); at(0.5, 0.5).tap(); sleep(1); tap("Save"); shot("saved", wait: 2)
        out(); shot("home", wait: 1); press("Homework 3 typed"); shot("opened", wait: 3)
    }
    /// Something small to restore: a notebook, and a PDF that was written on.
    func testSeed() {
        continueAfterFailure = true
        app.launch(); sleep(5); key(); add("New folder", "Algorithms"); press("Algorithms"); add("New notebook", "Lecture 4"); write(3); tap("Page"); item("Add after"); sleep(1); write(5); out()
        with("/tmp/Homework 3.pdf"); tap("tool-pen"); word(0.2, 0.35, 0.4); word(0.2, 0.38, 0.4); sleep(1); out(); with(nil)
        tap("Settings"); signIn(); sleep(20); shot("synced"); tap("Done"); shot("top")
        control("do=doc&name=Instructions&in=Algorithms&text=We write T(n) for the running time."); control("do=pdf&name=Slides.pdf&in=Algorithms"); control("do=tree&as=1")
        tap("Settings"); sleep(1); tap("Sync now"); sleep(14); tap("Done"); press("Algorithms"); shot("slides", wait: 1); press("Slides"); shot("slides-open", wait: 4); word(0.3, 0.4); sleep(1); out("Algorithms"); sleep(16); shot("slides-after"); control("do=tree&as=2")
    }
    /// The app was deleted and installed again.
    func testRestore() {
        continueAfterFailure = true
        app.launch(); sleep(3)
        if !app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Algorithms'")).firstMatch.waitForExistence(timeout: 14) { tap("Settings"); signIn(); sleep(16); tap("Done") }
        shot("restored", wait: 1); press("Algorithms"); shot("folder", wait: 1); press("Lecture 4"); shot("page", wait: 2)
        tap("Claude"); sleep(1); any("type").tap(); any("type").typeText("What do we call the running time?"); tap("send"); shot("answered", wait: 8); tap("Close"); out(); press("Homework 3"); shot("paper", wait: 3); control("do=tree&as=4")
    }
    func testReader() {
        continueAfterFailure = true
        app.launch(); sleep(2); signIn(); sleep(20); key(); shot("top"); press("Algorithms"); shot("folder", wait: 2); press("Lecture 4"); shot("page", wait: 6); shot("page-later", wait: 6)
        app.swipeDown(velocity: .slow); shot("up", wait: 2.5); at(0.5, 0.4).doubleTap(); shot("near", wait: 3); at(0.5, 0.4).doubleTap(); sleep(2); tap("Read"); shot("reading", wait: 2); at(0.5, 0.5).tap(); sleep(1)
        tap("Claude"); shot("bar", wait: 2); any("type").tap(); shot("typing", wait: 2); any("type").typeText("Prove it"); tap("send"); for i in 1...9 { shot("answer-\(i)", wait: 0.5) }; shot("answered", wait: 8)
        at(0.5, 0.2).tap(); sleep(1); shot("closed"); tap("Claude"); shot("again", wait: 2); tap("Earlier answers"); shot("earlier", wait: 2); any("type").tap(); any("type").typeText("And why?"); tap("send"); for i in 1...6 { shot("second-\(i)", wait: 0.5) }; shot("second", wait: 8); at(0.5, 0.2).tap(); sleep(1)
        app.navigationBars.buttons.firstMatch.tap(); sleep(1); press("Slides"); shot("slides", wait: 5); app.navigationBars.buttons.firstMatch.tap(); sleep(1); press("Notebooks"); sleep(1); press("Homework 3"); shot("paper", wait: 6); app.swipeUp(); shot("paper-2", wait: 3)
    }
    func testPhoneType() {
        continueAfterFailure = true
        app.launch(); sleep(2); signIn(); sleep(20); key(); press("Homework 3"); sleep(3); tap("Share"); shot("menu", wait: 1); item("Typed, in LaTeX"); shot("form", wait: 2); tap("Type it"); shot("busy", wait: 8); shot("result", wait: 45); at(0.5, 0.7).press(forDuration: 0.05, thenDragTo: at(0.5, 0.2)); shot("result-2", wait: 3); app.navigationBars.buttons["Save"].firstMatch.tap(); shot("saving", wait: 2); sleep(14); shot("saved"); app.navigationBars.buttons.firstMatch.tap(); shot("home", wait: 8); control("do=tree&as=typed")
    }
    /// A PDF on Drive that is only looked at stays the way it is.
    func testUntouched() {
        continueAfterFailure = true
        app.launch(); sleep(3); tap("Settings"); signIn(); sleep(30); shot("signed-in"); tap("Done"); shot("top", wait: 2)
        control("do=pdf&name=Handout.pdf&in=Algorithms"); tap("Settings"); sleep(1); tap("Sync now"); sleep(14); tap("Done"); press("Algorithms"); shot("folder", wait: 2); press("Handout"); shot("open", wait: 4); out("Algorithms"); sleep(30); control("do=tree&as=looked"); shot("looked")
        press("Handout"); sleep(2); tap("tool-pen"); word(0.3, 0.4); sleep(1); out("Algorithms"); sleep(30); control("do=tree&as=written"); shot("written")
    }
    /// PowerPoint slides: as a notebook, inside a notebook, and lying on Drive.
    func testSlides() {
        continueAfterFailure = true
        app.launch(); sleep(4); key(); with("/tmp/Lecture 5.pptx"); shot("first", wait: 3)
        tap("Pages"); sleep(1); any("overview-2").tap(); sleep(1); tap("Pages"); shot("formulas", wait: 1.5)
        tap("tool-pen"); word(0.2, 0.33, 0.5); shot("written", wait: 1)
        tap("tool-lasso"); rect((0.2, 0.12), (0.8, 0.27)); shot("area", wait: 1); item("Ask Claude"); shot("asked", wait: 1.2)
        if any("type").exists { any("type").tap(); any("type").typeText("Prove it"); tap("send"); shot("answer", wait: 9); tap("Close"); sleep(1) }
        out(); shot("home", wait: 2); with("/tmp/Lecture 5.pptx"); shot("twin", wait: 1); with("/tmp/Broken.pptx"); shot("broken", wait: 1); with(nil)
        add("New notebook", "Mine"); write(2); sleep(1); app.terminate(); app.launchArguments = ["-add", "/tmp/Lecture 5.pptx"]; app.launch(); sleep(2); press("Mine"); shot("added", wait: 4); tap("Pages"); shot("added-overview", wait: 2)
    }
    func testDriveSlides() {
        continueAfterFailure = true
        app.launch(); sleep(5); key(); add("New folder", "Physics"); tap("Settings"); signIn(); sleep(20); tap("Done")
        control("do=pptx&name=Lecture 6.pptx&in=Physics"); tap("Settings"); sleep(1); app.swipeUp(); sleep(1); tap("Sync now"); sleep(14); tap("Done"); press("Physics"); shot("folder", wait: 1); press("Lecture 6"); shot("open", wait: 5); tap("tool-pen"); word(0.3, 0.3); sleep(1); out("Physics"); sleep(25); shot("after"); control("do=tree&as=slides"); press("Lecture 6"); shot("again", wait: 3)
    }
    func testPhoneSlides() {
        continueAfterFailure = true
        app.launch(); sleep(2); signIn(); sleep(20); control("do=pptx&name=Lecture 7.pptx&in=Algorithms"); app.terminate(); app.launch(); sleep(14); press("Algorithms"); shot("folder", wait: 2); press("Lecture 7"); shot("open", wait: 7)
    }
    /// The pen's width and pressure, the highlighter, the way home, and back and forth.
    func testWidth() {
        continueAfterFailure = true
        make("Widths"); sleep(1); word(0.1, 0.2, 0.3); shot("bar", wait: 1); tap("Undo"); shot("undone"); tap("Redo"); sleep(1)
        func tune() { tap("tool-pen"); sleep(1); if !app.buttons["Pen width"].exists { tap("tool-pen") } }
        tune(); shot("hanging"); tap("Pen width"); shot("sheet", wait: 1.5)
        app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 0.6); app.buttons["Off"].firstMatch.tap(); shot("set"); at(0.5, 0.15).tap(); sleep(1); word(0.1, 0.3, 0.3)
        for (name, y) in [("Strong", 0.4), ("A little", 0.5)] { tune(); tap("Pen width"); sleep(1); app.buttons[name].firstMatch.tap(); at(0.5, 0.15).tap(); sleep(1); word(0.1, y, 0.3) }
        tap("tool-marker"); line((0.1, 0.5), (0.4, 0.5)); shot("marked"); tap("tool-marker"); shot("lights", wait: 1); tap("Highlighter 3"); line((0.1, 0.4), (0.4, 0.4)); shot("all")
        tap("home"); shot("home-menu", wait: 1); item("Home"); sleep(1); tap("Settings"); shot("settings", wait: 1)
    }
    /// Asks about a lecture from inside other notes, with Claude and then with Gemini.
    func testShelf() {
        continueAfterFailure = true
        app.launch(); sleep(4); key(); with("/tmp/Lecture 5.pptx"); sleep(1); out(); sleep(6); with(nil)
        add("New notebook", "Notes"); write(2); tap("Claude"); sleep(1); any("type").tap(); any("type").typeText("What does the lecture say?"); tap("send"); for i in 1...3 { shot("asked-\(i)", wait: 0.4) }; shot("answer", wait: 8); tap("Close"); out()
        tap("Settings"); sleep(1); app.swipeUp(); let key = app.secureTextFields["key"]; key.tap(); key.typeText("AIza-wrong"); tap("Save"); shot("wrong", wait: 2); app.alerts.buttons["OK"].tap(); sleep(1)
        key.tap(); key.typeText(XCUIKeyboardKey.delete.rawValue); key.typeText("AIza-demo"); tap("Save"); shot("gemini", wait: 2); app.swipeUp(); shot("models", wait: 1); tap("Done"); sleep(1)
        press("Notes"); shot("sign", wait: 2); tap("Gemini"); sleep(1); any("type").tap(); any("type").typeText("What does the lecture say?"); tap("send"); shot("gemini-answer", wait: 5)
    }
    /// Every template, then one on the whole notebook and on a new page.
    func testSheets() {
        continueAfterFailure = true
        make("Templates"); sleep(1); word(0.2, 0.3, 0.4); sleep(1)
        func lay(_ name: String, all: Bool = false) { tap("Page"); item("Template"); sleep(1); if name == "lines" { shot("picker") }; if all { app.swipeUp(); app.switches.firstMatch.switches.firstMatch.tap() }; let b = app.buttons["sheet-" + name].firstMatch; if b.waitForExistence(timeout: 3) { b.tap() } else { print("LOOK no sheet \(name)") }; sleep(1) }
        for name in ["lines", "dots", "blank", "halves", "tasks", "music", "cornell"] { lay(name); shot(name) }
        tap("Page"); item("Add after"); sleep(1); shot("next"); word(0.2, 0.3, 0.4); lay("dots", all: true); tap("Pages"); shot("overview", wait: 2)
    }
    /// A picture is pasted, moved, made larger, taken in the hand again, undone; a page is copied.
    func testPictures() {
        continueAfterFailure = true
        func allow() { let b = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"].firstMatch; if b.waitForExistence(timeout: 3) { b.tap() } else { print("LOOK no paste question") } }
        UIPasteboard.general.image = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 600)).image { c in
            UIColor.systemTeal.setFill(); c.fill(CGRect(x: 0, y: 0, width: 900, height: 600)); UIColor.white.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 300, y: 150, width: 300, height: 300))
            ("Whiteboard" as NSString).draw(at: CGPoint(x: 40, y: 40), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 80), .foregroundColor: UIColor.white]) }
        make("Photos"); sleep(1); word(0.2, 0.25, 0.5); sleep(1)
        tap("Page"); shot("menu", wait: 1); item("Paste"); allow(); shot("pasted", wait: 2)
        let holder = any("holder")
        if holder.waitForExistence(timeout: 3) {
            holder.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.35, 0.35)); shot("moved")
            holder.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).press(forDuration: 0.1, thenDragTo: at(0.9, 0.7)); shot("grown")
        } else { print("LOOK no holder") }
        at(0.5, 0.93).tap(); sleep(1); word(0.2, 0.4, 0.5); shot("written-over"); tap("tool-lasso"); at(0.4, 0.45).tap(); shot("in-hand", wait: 1)
        tap("Undo"); sleep(1); tap("Undo"); shot("undone", wait: 1); tap("Redo"); sleep(1); tap("tool-pen")
        tap("Page"); item("Copy page"); sleep(1); tap("Page"); item("Paste"); if XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"].exists { allow() }; shot("page-pasted", wait: 2); tap("Pages"); shot("overview", wait: 2); any("overview-1").tap(); sleep(1); tap("Pages"); sleep(1)
        tap("Page"); item("Choose a photo"); sleep(4); shot("library"); app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch.tap(); shot("photo", wait: 4)
        tap("Delete the picture"); shot("deleted", wait: 1); out(); press("Photos"); shot("reopened", wait: 2)
    }
    /// The bar is set up: a tool goes away, another comes, one changes sides, one grows. Two notebooks have it.
    func testBar() {
        continueAfterFailure = true
        app.launch(); sleep(2); add("New notebook", "One"); shot("before", wait: 1); word(0.2, 0.3, 0.3); sleep(1); out(); tap("Settings"); sleep(1); tap("Top bar"); shot("editor", wait: 1.5)
        func take(_ name: String, to: XCUICoordinate) { let e = any("bar-" + name); if e.waitForExistence(timeout: 3) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.2, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.4); sleep(1) } else { print("LOOK no bar-\(name)") } }
        take("eraser", to: at(0.3, 0.9)); shot("eraser-away"); take("photo", to: at(0.97, 0.05)); shot("photo-in"); take("undo", to: at(0.2, 0.05)); shot("undo-up"); take("home", to: at(0.3, 0.9)); shot("home-stays")
        any("bar-pen").tap(); sleep(1); app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 1); shot("large"); take("ai", to: any("bar-redo").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))); shot("ai-below")
        tap("Done"); sleep(1); tap("Done"); sleep(1); press("One"); shot("one", wait: 1.5); tap("tool-pen"); sleep(1); tap("tool-pen"); shot("hanging", wait: 1); at(0.5, 0.6).tap(); sleep(1); out(); add("New notebook", "Two"); shot("two", wait: 1); out()
        tap("Settings"); sleep(1); tap("Top bar"); sleep(1); app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 1); shot("all-large", wait: 1); tap("Reset"); shot("reset", wait: 1); tap("Done"); sleep(1); tap("Done")
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(2); press("One"); shot("wide", wait: 1.5); XCUIDevice.shared.orientation = .portrait
    }
}
