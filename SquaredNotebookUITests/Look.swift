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
        app.launch(); tap("new")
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
    func back() { app.navigationBars.buttons.firstMatch.tap(); sleep(1) }
    func name(_ text: String) {
        let field = app.alerts.textFields.firstMatch
        guard field.waitForExistence(timeout: 5) else { print("LOOK nowhere to type \(text)"); return }
        field.typeText(text); app.alerts.buttons["OK"].tap(); sleep(1)
    }
    func add(_ what: String, _ text: String) { tap("Add"); item(what); name(text) }
    func write(_ lines: Int) { for i in 0..<lines { word(0.15, 0.2 + 0.07 * Double(i)); word(0.4, 0.2 + 0.07 * Double(i), 0.3) } }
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
        if go.waitForExistence(timeout: 10) { shot("google"); go.tap() } else { print("LOOK no Google sheet") }
        sleep(4)
    }
    func testLibrary() {
        continueAfterFailure = true
        app.launch(); shot("empty", wait: 1.5)
        add("New folder", "Semester 3"); shot("one"); press("Semester 3")
        add("New folder", "Algorithms"); add("New folder", "Calculus 2"); shot("semester"); press("Algorithms")
        add("New folder", "Homework"); tap("new"); name("Lecture 4"); write(3); tap("Page"); item("Add after"); sleep(1); write(5); shot("written"); back(); shot("course")
        tap("new"); name("HW 2"); write(4); back(); sleep(1)
        let cover = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'HW 2'")).firstMatch, home = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Homework'")).firstMatch
        drag(cover, onto: home); shot("dragged", wait: 1.2)
        press("Notebooks"); shot("top", wait: 1)
        tap("Settings"); shot("settings", wait: 1)
        let key = app.secureTextFields["key"]; _ = key.waitForExistence(timeout: 5); key.tap(); key.typeText("sk-ant-demo"); tap("Save"); sleep(1)
        app.swipeDown(); signIn(); shot("signed-in"); sleep(14); shot("synced"); tap("Done"); control("do=tree&as=1")
        let find = app.textFields["find"].firstMatch
        find.tap(); find.typeText("shortest"); shot("quick", wait: 1); tap("Clear")
        find.tap(); find.typeText("open the context on BFS\n"); shot("asking", wait: 0.6); shot("opened", wait: 4)
        tap("Claude"); shot("knows", wait: 1); tap("Close"); sleep(1); back(); shot("behind", wait: 1); press("Notebooks"); sleep(1)
        control("do=rename&name=Algorithms&to=Algorithms (Weiss)"); control("do=doc&name=Course brief&in=Algorithms (Weiss)&text=We write T(n) for the running time.")
        control("do=pdf&name=Lecture 4.pdf&in=Algorithms (Weiss)"); control("do=folder&name=Physics&in=Semester 3")
        tap("Google Drive"); tap("Sync now"); sleep(12); shot("synced-again"); tap("Done"); press("Semester 3"); shot("from-drive", wait: 1); press("Algorithms"); shot("documents", wait: 1)
        press("Lecture 4.pdf"); shot("pdf", wait: 3); tap("Close"); sleep(1)
        tap("Course"); shot("course-sheet", wait: 1); tap("Cancel"); sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lecture 4'")).element(boundBy: 0).tap(); sleep(1); word(0.2, 0.7); tap("Claude"); sleep(1); tap("send"); shot("with-brief", wait: 6); tap("Close"); sleep(1); back()
        press("Homework"); sleep(1); shot("homework"); if !app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'HW 2'")).firstMatch.exists { print("LOOK the drag did nothing"); back() }
        press("HW 2", long: true); item("Move to…"); shot("move", wait: 1); press("Calculus 2"); shot("moved", wait: 1); press("Semester 3"); sleep(1); press("Calculus 2"); shot("in-calculus", wait: 1)
        press("HW 2", long: true); item("Delete"); shot("deleting", wait: 1); app.alerts.buttons["Delete"].tap(); shot("deleted", wait: 1)
        sleep(28); control("do=tree&as=2")
        tap("Settings"); sleep(1); app.swipeUp(); shot("bin", wait: 1); tap("Put back"); tap("Done"); shot("back", wait: 1)
        sleep(28); control("do=tree&as=3")
    }
    /// The header, the answers and the voice.
    func testHead() {
        continueAfterFailure = true
        app.launch(); sleep(1); tap("Settings")
        let key = app.secureTextFields["key"]; if key.waitForExistence(timeout: 4) { key.tap(); key.typeText("sk-ant-demo"); tap("Save"); sleep(1) }; tap("Done"); sleep(1)
        make("Algorithms 1"); shot("header", wait: 1.5); word(0.15, 0.25); word(0.38, 0.25); word(0.6, 0.25)
        tap("tool-pen"); shot("colours"); tap("Colour 3"); shot("picked"); word(0.15, 0.32, 0.6); tap("tool-pen"); sleep(1); word(0.15, 0.4); shot("let-go"); tap("tool-pen"); sleep(1); tap("Other colour"); shot("other", wait: 2.5); at(0.1, 0.9).tap(); sleep(1); tap("tool-pen"); sleep(1); tap("Colour 2"); shot("blue")
        tap("tool-eraser"); shot("eraser"); tap("tool-eraser"); shot("widths"); tap("Large eraser"); line((0.6, 0.25), (0.78, 0.25)); shot("erased")
        tap("tool-lasso"); tap("tool-lasso"); sleep(1); tap("Rectangle"); at(0.12, 0.21).press(forDuration: 0.05, thenDragTo: at(0.56, 0.29), withVelocity: .slow, thenHoldForDuration: 0.2); shot("rectangle"); at(0.3, 0.25).tap(); shot("menu", wait: 1); item("Ask Claude"); shot("asked", wait: 1.2)
        let type = app.descendants(matching: .any)["type"].firstMatch; type.tap(); type.typeText("Explain this, and then tell me what I should write in the next line, please"); shot("typed"); tap("send"); shot("answer", wait: 7)
        let corner = app.descendants(matching: .any)["resize"].firstMatch; print("LOOK corner", corner.exists, corner.frame)
        corner.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)).press(forDuration: 0.1, thenDragTo: at(0.75, 0.85), withVelocity: .slow, thenHoldForDuration: 0.3); shot("resized", wait: 1)
        tap("tool-pen"); word(0.2, 0.9); shot("writes-beside"); sleep(2); at(0.9, 0.93).tap(); shot("tapped-away", wait: 1.2); tap("Claude"); shot("opened", wait: 1.2)
        tap("Say it")
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<2 { let ok = board.buttons.matching(NSPredicate(format: "label IN {'Allow', 'OK'}")).firstMatch; if ok.waitForExistence(timeout: 6) { shot("may-I"); ok.tap(); sleep(1) } }
        shot("listening", wait: 2); tap("Write it down"); shot("writing", wait: 0.5); shot("said", wait: 25)
        tap("Close"); sleep(1); tap("Page"); shot("page-menu"); item("Add before"); shot("coming", wait: 0.05); shot("before", wait: 1); tap("Page"); item("Add after"); shot("after", wait: 1.2); shot("quiet", wait: 2)
    }
    func testColour() {
        continueAfterFailure = true
        make("Colours"); sleep(1); tap("tool-pen"); sleep(1); tap("Other colour"); shot("other", wait: 1); shot("other-4", wait: 3); shot("other-9", wait: 5); print("LOOK", app.windows.count, app.otherElements["PopoverDismissRegion"].exists)
        at(0.1, 0.9).tap(); sleep(1); word(0.2, 0.3); shot("then")
    }
    /// Pages at a glance, two kinds of lasso, a PDF to write on, sharing.
    func testPages() {
        continueAfterFailure = true
        make("Lecture 5"); sleep(1); write(2); tap("Page"); item("Add after"); sleep(1); write(4); tap("Page"); item("Add after"); sleep(1); write(6)
        tap("Pages"); shot("overview", wait: 1.2); tap("Bookmark 2"); shot("marked"); app.descendants(matching: .any)["overview-1"].firstMatch.tap(); shot("first", wait: 0.6)
        drag(app.descendants(matching: .any)["overview-3"].firstMatch, onto: app.descendants(matching: .any)["overview-1"].firstMatch); shot("moved", wait: 1.2)
        at(0.8, 0.8).tap(); shot("closed", wait: 1); print("LOOK", app.buttons["Undo"].firstMatch.isEnabled)
        tap("tool-lasso"); tap("tool-lasso"); shot("kinds"); tap("Freehand"); shot("free"); ring(0.3, 0.24, 0.2, 0.07); shot("circled"); at(0.3, 0.24).tap(); shot("menu", wait: 1); at(0.9, 0.9).tap(); sleep(1)
        tap("Page"); shot("page-menu"); item("Clear"); shot("cleared", wait: 1); tap("Undo"); shot("back", wait: 1)
        tap("Share"); shot("share-menu"); item("This page"); shot("sharing", wait: 4); app.tap(); sleep(1); at(0.2, 0.9).tap(); sleep(1)
        tap("Page"); item("Delete"); shot("sure", wait: 1); app.alerts.buttons["Delete"].tap(); shot("deleted", wait: 1.2)
        app.terminate(); app.launchArguments = ["-import", "/tmp/Homework 3.pdf"]; app.launch(); shot("pdf", wait: 3); tap("tool-pen"); word(0.2, 0.35, 0.4); word(0.2, 0.38, 0.4); shot("pdf-ink")
        ring(0.4, 0.365, 0.28, 0.035); at(0.4, 0.365).tap(); sleep(1); item("Ask Claude"); shot("pdf-asked", wait: 1.5); tap("Close"); sleep(1)
        at(0.9, 0.6).press(forDuration: 0.05, thenDragTo: at(0.2, 0.6), withVelocity: .fast, thenHoldForDuration: 0); sleep(1)
        tap("Pages"); shot("pdf-overview", wait: 1.5); app.descendants(matching: .any)["overview-2"].firstMatch.tap(); at(0.8, 0.9).tap(); shot("slides", wait: 1.5); word(0.5, 0.3); pinch(0.5, 0.25, from: 0.05, to: 0.16); shot("near", wait: 1.5)
        tap("Pages"); sleep(1); app.descendants(matching: .any)["overview-3"].firstMatch.tap(); at(0.8, 0.9).tap(); shot("turned", wait: 1.5); back(); shot("library", wait: 1.5)
    }
    /// The PDF to hand in.
    func testCopy() {
        continueAfterFailure = true
        app.launch(); sleep(2); press("Semester 3"); sleep(1); press("Algorithms"); sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lecture 4'")).element(boundBy: 0).tap(); sleep(1)
        tap("Share"); shot("menu"); item("Typed, in LaTeX"); shot("form", wait: 1)
        let title = app.textFields["title"].firstMatch; title.tap(); title.typeText(": homework"); let lines = app.descendants(matching: .any)["lines"].firstMatch; lines.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.15)).tap(); lines.typeText("\nAlexander Ishutkin\n28 December 2026"); shot("filled")
        tap("Make"); shot("typing", wait: 1); shot("made", wait: 9); app.swipeUp(); shot("made-2", wait: 1); app.swipeUp(); app.swipeUp(); shot("made-3", wait: 1)
        tap("Back"); shot("again", wait: 1); app.swipeUp(); tap("Edit the typed text"); shot("tex", wait: 1); tap("Cancel"); sleep(1); tap("Make"); sleep(4); tap("Save"); shot("saved", wait: 1); back(); shot("folder", wait: 1)
        sleep(30); control("do=tree&as=5")
    }
    func testHang() {
        continueAfterFailure = false
        app.launch(); sleep(6); tap("Settings"); let key = app.secureTextFields["key"]; if key.waitForExistence(timeout: 4) { key.tap(); key.typeText("sk-ant-demo"); tap("Save"); sleep(1) }; tap("Done"); sleep(1)
        add("New folder", "Semester 3"); press("Semester 3"); tap("new"); name("Lecture 4"); write(3); sleep(1); back(); sleep(1); print("LOOK one")
        app.terminate(); app.launchArguments = ["-import", "/tmp/Homework 3.pdf"]; app.launch(); sleep(3); tap("tool-pen"); word(0.2, 0.35, 0.4); sleep(1); back(); sleep(4); print("LOOK two"); shot("two"); app.terminate()
        app.launchArguments = []; app.launch(); sleep(3); print("LOOK three"); tap("Settings"); print("LOOK four"); shot("four"); tap("Done"); sleep(1)
        for n in 1...9 { tap("new"); name("Many \(n)"); word(0.2, 0.2 + 0.03 * Double(n)); word(0.5, 0.25); sleep(1); back() }
        app.terminate(); app.launch(); sleep(3); print("LOOK five"); shot("many"); tap("Settings"); print("LOOK six"); shot("six"); tap("Done")
    }
    /// Something small to restore: a notebook, and a PDF that was written on.
    func testSeed() {
        continueAfterFailure = true
        app.launch(); sleep(6); tap("Settings"); let key = app.secureTextFields["key"]; if key.waitForExistence(timeout: 4) { key.tap(); key.typeText("sk-ant-demo"); tap("Save"); sleep(1) }; tap("Done"); sleep(1)
        add("New folder", "Semester 3"); press("Semester 3"); add("New folder", "Algorithms"); press("Algorithms"); tap("new"); name("Lecture 4"); write(3); tap("Page"); item("Add after"); sleep(1); write(5); tap("Pages"); sleep(1); tap("Bookmark 1"); sleep(1); at(0.8, 0.9).tap(); sleep(1); back()
        app.terminate(); app.launchArguments = ["-import", "/tmp/Homework 3.pdf"]; app.launch(); sleep(3); tap("tool-pen"); word(0.2, 0.35, 0.4); word(0.2, 0.38, 0.4); sleep(1); back(); app.terminate()
        app.launchArguments = []; app.launch(); sleep(2); tap("Settings"); signIn(); sleep(20); shot("synced"); tap("Done"); shot("top"); control("do=doc&name=Course brief&in=Algorithms&text=We write T(n) for the running time."); control("do=tree&as=1")
    }
    /// The app was deleted and installed again.
    func testRestore() {
        continueAfterFailure = true
        app.launch(); sleep(2)
        if app.buttons["new"].firstMatch.waitForExistence(timeout: 3), !app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Semester 3'")).firstMatch.waitForExistence(timeout: 14) { tap("Settings"); signIn(); sleep(14); tap("Done") }
        shot("restored", wait: 1); press("Semester 3"); shot("semester", wait: 1); press("Algorithms"); shot("course", wait: 1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lecture 4'")).element(boundBy: 0).tap(); shot("page", wait: 2); tap("Claude"); shot("chat", wait: 2); let type = app.descendants(matching: .any)["type"].firstMatch; type.tap(); type.typeText("What do we call the running time?"); tap("send"); shot("answered", wait: 7); tap("Close"); sleep(1); tap("Pages"); shot("pages", wait: 1.5); at(0.8, 0.9).tap(); sleep(1); back(); press("Notebooks"); sleep(1); press("Homework 3"); shot("paper", wait: 3); back(); control("do=tree&as=4")
    }
    func testReader() {
        continueAfterFailure = true
        app.launch(); shot("start", wait: 1.5); signIn(); sleep(14); shot("top"); press("Semester 3"); shot("semester", wait: 1); press("Algorithms"); shot("course", wait: 1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lecture 4'")).element(boundBy: 0).tap(); shot("page", wait: 2); app.swipeRight(); shot("first", wait: 1); tap("Claude"); shot("chat", wait: 2)
        app.swipeDown(); app.swipeDown(); sleep(1); back(); if app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lecture 4.pdf'")).firstMatch.exists { press("Lecture 4.pdf"); shot("pdf", wait: 3); tap("Close"); sleep(1) }; press("Notebooks"); sleep(1); press("Homework 3"); shot("paper", wait: 3); tap("Pages"); shot("pages", wait: 1.5); app.swipeDown(); app.swipeDown(); sleep(1); tap("Share"); shot("share", wait: 1); at(0.5, 0.6).tap(); sleep(1); back(); tap("Settings"); shot("settings", wait: 1)
    }
    func testPhone() { continueAfterFailure = true; make("Calculus 2"); line((0.2, 0.3), (0.5, 0.4)); shot("page") }
    func testBar() {
        continueAfterFailure = true
        make("Calculus 2"); shot("bar")
        tap("tool-pen"); shot("colours"); tap("Colour 3"); shot("picked")
        line((0.2, 0.2), (0.4, 0.3)); shot("circle", wait: 0.5); line((0.4, 0.2), (0.2, 0.3)); shot("still")
        tap("Undo"); shot("undone"); tap("Redo")
        tap("tool-pen"); shot("open"); tap("tool-eraser"); shot("eraser"); line((0.2, 0.25), (0.4, 0.25)); shot("erased")
        tap("tool-eraser"); tap("tool-lasso"); line((0.17, 0.17), (0.43, 0.33)); shot("lasso")
        app.buttons["tool-lasso"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.97, 0.4), withVelocity: .default, thenHoldForDuration: 0.3); shot("side")
        tap("tool-lasso"); shot("side-open"); tap("tool-pen"); tap("tool-pen"); shot("side-colours")
    }
    func testLook() {
        continueAfterFailure = true
        make("Calculus 2"); shot("page")
        line((0.2, 0.2), (0.4, 0.3)); line((0.4, 0.2), (0.2, 0.3)); line((0.5, 0.25), (0.7, 0.25)); line((0.5, 0.28), (0.7, 0.28)); shot("ink")
        tap("Undo"); shot("undo"); tap("Redo"); shot("redo")
        tap("Colour 3"); line((0.2, 0.6), (0.7, 0.6)); shot("red")
        tap("tool-lasso"); line((0.17, 0.17), (0.43, 0.33)); shot("lassoed")
        at(0.3, 0.27).press(forDuration: 0.05, thenDragTo: at(0.55, 0.45)); shot("moved")
        tap("Undo"); shot("unmoved"); tap("Redo"); shot("removed")
        line((0.40, 0.33), (0.70, 0.53)); at(0.55, 0.45).tap(); shot("menu", wait: 1.2)
        item("Copy"); at(0.8, 0.8).tap(); shot("away"); at(0.5, 0.75).tap(); shot("paste", wait: 1.2); item("Paste"); shot("pasted")
        at(0.5, 0.75).tap(); sleep(1); item("Ask Claude"); shot("asked", wait: 1.5)
        tap("Add the key")
        let key = app.secureTextFields["key"]; _ = key.waitForExistence(timeout: 5); key.tap(); key.typeText("sk-ant-demo"); tap("Save"); tap("Done"); shot("question")
        let type = app.descendants(matching: .any)["type"].firstMatch
        if type.exists { type.tap(); type.typeText("Solve this") }
        tap("Share a Claude project with this notebook"); shot("course", wait: 1)
        let brief = app.descendants(matching: .any)["brief"].firstMatch
        if brief.waitForExistence(timeout: 3) { brief.tap(); brief.typeText("We write T(n) for the running time.") }
        tap("Save"); shot("knows", wait: 1)
        tap("send"); shot("answer", wait: 7); tap("Claude"); shot("closed", wait: 1)
        tap("tool-pen")
        let bar = app.buttons["tool-lasso"].firstMatch
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.03, 0.4), withVelocity: .default, thenHoldForDuration: 0.4); shot("left", wait: 1)
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.5, 0.12), withVelocity: .default, thenHoldForDuration: 0.4); shot("top", wait: 1)
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.6, 0.95), withVelocity: .fast, thenHoldForDuration: 0); shot("bottom", wait: 1)
        tap("New page"); shot("adding", wait: 0.05); shot("page2"); line((0.3, 0.3), (0.6, 0.3)); shot("page2ink")
        app.terminate()
        app.launchArguments = ["-pencil", "YES"]; app.launch(); app.staticTexts["Calculus 2"].firstMatch.tap(); shot("reopened", wait: 1.5)
        at(0.2, 0.5).press(forDuration: 0.05, thenDragTo: at(0.8, 0.5), withVelocity: .default, thenHoldForDuration: 0); shot("back", wait: 1)
        at(0.8, 0.5).press(forDuration: 0.05, thenDragTo: at(0.2, 0.5), withVelocity: .default, thenHoldForDuration: 0); shot("forth", wait: 1)
        at(0.9, 0.5).press(forDuration: 0.05, thenDragTo: at(0.3, 0.5), withVelocity: .slow, thenHoldForDuration: 1); shot("pulled", wait: 1.2)
        at(0.5, 0.8).press(forDuration: 0.05, thenDragTo: at(0.5, 0.3), withVelocity: .default, thenHoldForDuration: 0); shot("scrolled")
        app.buttons.matching(NSPredicate(format: "label CONTAINS '/ 3'")).firstMatch.tap(); tap("Delete this page"); sleep(1); app.alerts.buttons["Delete"].firstMatch.tap(); shot("deleted", wait: 1)
    }
}
