import XCTest

/// Uses the app the way a person does. Pictures of what is on the screen are looked through afterwards.
class HandsCase: XCTestCase {
    static let folder = URL(filePath: "/tmp/night")
    static let seed = UInt64((try? String(contentsOf: folder.appending(path: "seed.txt"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 1
    let app = XCUIApplication()
    let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var count = 0
    private var short: String { name.split(separator: " ").last.map { String($0.dropLast()) } ?? name }

    override func setUp() {
        continueAfterFailure = true
        executionTimeAllowance = 900
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    func note(_ text: String) {
        let url = Self.folder.appending(path: "notes.txt")
        if !FileManager.default.fileExists(atPath: url.path) { try? Data().write(to: url) }
        guard let file = try? FileHandle(forWritingTo: url) else { return }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: Data("\(short): \(text)\n".utf8))
        try? file.close()
    }

    func shot(_ what: String, wait: Double = 0.7) {
        Thread.sleep(forTimeInterval: wait)
        count += 1
        let folder = Self.folder.appending(path: "shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.5)?.write(to: folder.appending(path: String(format: "%@-%02d-%@.jpg", short, count, what)))
    }

    /// Starts with nothing in it. More words are settings of the app.
    /// Whether the welcome of a first start is skipped.
    var greeted: Bool { !name.contains("testWelcome") }
    func begin(_ key: String? = nil, _ more: [String] = []) {
        app.terminate()
        app.launchArguments = (key.map { ["-withkey", $0] } ?? []) + more + ["-wipe"] + known
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60))
        Thread.sleep(forTimeInterval: 1.5)
        full()
    }
    /// iPadOS remembers the window a test before has made smaller. This one begins with all of the screen.
    func full() {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard"), screen = board.frame, all = board.coordinate(withNormalizedOffset: .zero)
        func small() -> CGRect? { let now = app.windows.firstMatch.frame; return now.width < screen.width - 40 || now.height < screen.height - 40 ? now : nil }
        guard let first = small() else { return }
        all.withOffset(CGVector(dx: first.midX, dy: first.minY + 6)).doubleTap(); Thread.sleep(forTimeInterval: 1.5)
        for _ in 0..<2 { if let now = small() { note("the window is still \(now)"); all.withOffset(CGVector(dx: now.maxX - 5, dy: now.maxY - 5)).press(forDuration: 0.4, thenDragTo: all.withOffset(CGVector(dx: screen.width - 2, dy: screen.height - 2)), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 1.5)
            if let now = small(), now.minX > 20 || now.minY > 20 { all.withOffset(CGVector(dx: now.midX, dy: now.minY + 6)).press(forDuration: 0.3, thenDragTo: all.withOffset(CGVector(dx: now.width / 2, dy: 6)), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 1.5) } } }
        note("the window was \(first), now \(app.windows.firstMatch.frame)")
    }
    /// Closes the app and opens it with what is in it.
    func again(_ more: [String] = []) {
        app.terminate()
        app.launchArguments = more + known
        app.launch()
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// The welcome was seen, and on an iPhone the alert about counting too (it comes once, 1.5 s after the library).
    var counting: Bool { false }
    private var known: [String] { (greeted ? ["-welcomed", "YES"] : []) + (UIDevice.current.userInterfaceIdiom == .pad || counting ? [] : ["-tally.told", "YES"]) }

    func here(_ what: String, _ file: StaticString = #filePath, _ line: UInt = #line) {
        XCTAssertEqual(app.state, .runningForeground, "the app is not open any more: \(what)", file: file, line: line)
    }

    // MARK: Finding things

    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func button(from start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", start, "Pinned, " + start)).firstMatch }
    func says(_ text: String, _ time: Double = 6) -> Bool { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)).firstMatch.waitForExistence(timeout: time) }

    @discardableResult func tap(_ name: String, _ time: Double = 6, _ file: StaticString = #filePath, _ line: UInt = #line) -> Bool {
        for all in [app.buttons, app.menuItems, app.switches, app.cells, app.staticTexts] {
            let one = all[name].firstMatch
            if one.waitForExistence(timeout: all === app.buttons ? time : 0.5) {
                if one.isHittable { one.tap() } else { one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
                return true
            }
        }
        shot("missing-" + name.filter(\.isLetter))
        note("no “\(name)” among: " + app.buttons.allElementsBoundByIndex.prefix(60).map(\.label).joined(separator: " | "))
        XCTFail("“\(name)” is not on the screen", file: file, line: line)
        return false
    }
    func open(_ start: String, _ file: StaticString = #filePath, _ line: UInt = #line) {
        let one = button(from: start)
        // A row further down in a window is only there once it is near.
        if !one.waitForExistence(timeout: 5) { for _ in 0..<4 where !one.exists { app.swipeUp(velocity: .slow); Thread.sleep(forTimeInterval: 0.6) } }
        guard one.waitForExistence(timeout: 3) else { shot("missing-" + start.filter(\.isLetter)); return XCTFail("nothing here begins with “\(start)”", file: file, line: line) }
        one.tap()
        Thread.sleep(forTimeInterval: 1)
    }
    func hold(_ start: String) {
        let one = button(from: start)
        if one.waitForExistence(timeout: 8) { one.press(forDuration: 1.2) } else { XCTFail("nothing here begins with “\(start)”") }
        Thread.sleep(forTimeInterval: 0.6)
    }
    func call(_ text: String, _ file: StaticString = #filePath, _ line: UInt = #line) {
        let field = app.alerts.textFields.firstMatch
        guard field.waitForExistence(timeout: 6) else { return XCTFail("nowhere to type a name", file: file, line: line) }
        field.tap()
        if let old = field.value as? String, old != "Name", !old.isEmpty { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
        if !text.isEmpty { field.typeText(text) }
        app.alerts.buttons["OK"].tap()
        Thread.sleep(forTimeInterval: 1)
    }
    /// A notebook asks more than a name. `more` are the choices to tap there.
    func make(_ what: String, _ name: String, _ more: [String] = []) {
        tap("Add"); tap(what)
        let field = app.textFields["new-name"].firstMatch
        guard what == "Notebook", field.waitForExistence(timeout: 6) else { return call(name) }
        // The sheet remembers what was chosen last.
        for one in more.contains("Downwards") ? more : more + ["Sideways"] { tap(one) }
        if !name.isEmpty { field.tap(); field.typeText(name) }
        tap("Create")
        Thread.sleep(forTimeInterval: 1)
    }
    /// Up to build 209 the button opens a menu with "Home" in it, later one tap leads to the folder.
    func home() {
        Thread.sleep(forTimeInterval: 0.8)
        let way = any("home")
        if UIDevice.current.userInterfaceIdiom == .phone, !way.exists { let back = app.buttons["Back"].firstMatch; if back.waitForExistence(timeout: 4) { back.tap() }; _ = app.buttons["Pages"].firstMatch.waitForNonExistence(timeout: 4); Thread.sleep(forTimeInterval: 1)
            if app.buttons["Pages"].firstMatch.exists { shot("still-here"); back.tap(); Thread.sleep(forTimeInterval: 2); if app.buttons["Pages"].firstMatch.exists { shot("still-here-twice"); XCTFail("the way back doesn't lead out, not at the second tap either") } else { note("the way back led out only at the second tap") } }; return }
        if way.waitForExistence(timeout: 8) { way.tap() } else { shot("no-way-home"); XCTFail("no way home") }
        Thread.sleep(forTimeInterval: 0.8)
        let menu = app.buttons.matching(NSPredicate(format: "label == 'Home' AND identifier != 'home'")).firstMatch
        if menu.waitForExistence(timeout: 1.5) { menu.tap() } else if way.exists, !way.waitForNonExistence(timeout: 3) {
            // A tap that was lost is another thing than a notebook that can't be left any more.
            shot("still-here"); way.tap(); Thread.sleep(forTimeInterval: 2)
            if way.exists { shot("still-here-twice"); XCTFail("the way home doesn't lead home, not at the second tap either") } else { note("the way home led home only at the second tap") }
        }
        Thread.sleep(forTimeInterval: 1)
    }
    /// "Customize" is called "Appearance" since the themes came.
    func appearance() { tap(app.buttons["Appearance"].firstMatch.waitForExistence(timeout: 4) ? "Appearance" : "Customize"); Thread.sleep(forTimeInterval: 0.8)
        if !app.buttons["Done"].firstMatch.waitForExistence(timeout: 3) { shot("no-appearance"); note("Appearance didn't open at the first tap"); tap("Appearance"); Thread.sleep(forTimeInterval: 0.8) }
    }
    func settings(_ row: String? = nil) {
        tap("Settings")
        // The keys are on a page of their own since "Your AI".
        let mine = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your AI'")).firstMatch
        if row == "AI", mine.waitForExistence(timeout: 4) { mine.tap(); Thread.sleep(forTimeInterval: 1); any("ai.notebook").tap(); return Thread.sleep(forTimeInterval: 1) }
        if let row {
            let one = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND elementType IN %@", row, [XCUIElement.ElementType.button, .cell, .staticText].map(\.rawValue)))
            let found = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch
            for _ in 0..<5 where !found.waitForExistence(timeout: 2) { app.swipeUp(velocity: .slow) }
            if found.exists { found.tap() } else if one.firstMatch.exists { one.firstMatch.tap() } else { shot("missing-" + row); XCTFail("no “\(row)” in the settings") }
        }
        Thread.sleep(forTimeInterval: 1)
    }
    /// Closes whatever lies over the page.
    func clear() {
        for name in ["Done", "Cancel", "Close", "OK"] {
            let one = app.buttons[name].firstMatch
            if one.exists, one.isHittable { one.tap(); Thread.sleep(forTimeInterval: 0.6) }
        }
    }

    // MARK: Fingers

    func at(_ x: Double, _ y: Double) -> XCUICoordinate { app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
    func line(_ a: (Double, Double), _ b: (Double, Double), _ speed: XCUIGestureVelocity = .default) { at(a.0, a.1).press(forDuration: 0.05, thenDragTo: at(b.0, b.1), withVelocity: speed, thenHoldForDuration: 0) }
    func word(_ x: Double, _ y: Double, _ wide: Double = 0.15) { touch([(0...10).map { (x + wide * Double($0) / 10, y + ($0 % 2 == 0 ? 0.008 : -0.008)) }]) }
    func pinch(_ x: Double, _ y: Double, from a: Double, to b: Double) { touch([[(x, y - a), (x, y - b)], [(x, y + a), (x, y + b)]], rest: 0.3) }

    /// Any number of fingers along any path, which the public calls can't do.
    /// `rate` is how many places a second are given; 0 gives only the corners, and the system finds the way between them. With 60 or more, all of them arrive at once.
    /// `late` is how much later each finger lands than the one before, and `each` how long each of them stays, if that isn't the same.
    func touch(_ fingers: [[(Double, Double)]], seconds: Double = 0.7, rest: Double = 0, late: Double = 0, rate: Double = 30, each: [Double] = []) {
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
        let place = app.windows.firstMatch.frame   // a small window doesn't begin at the corner of the screen
        var record = alloc("XCSynthesizedEventRecord")
        let named = call(record, "initWithName:interfaceOrientation:", Named.self)
        record = named.0(record, named.1, "touch", XCUIDevice.shared.orientation == .landscapeLeft ? 3 : 1)
        let add = call(record, "addPointerEventPath:", Add.self)
        for (n, points) in fingers.enumerated() {
            let seconds = each.indices.contains(n) ? each[n] : seconds, wait = Double(n) * late, corners = points.map { CGPoint(x: place.minX + $0.0 * place.width, y: place.minY + $0.1 * place.height) }
            guard let first = corners.first else { continue }
            var path = alloc("XCPointerEventPath")
            let start = call(path, "initForTouchAtPoint:offset:", Start.self)
            path = start.0(path, start.1, first, wait)
            let move = call(path, "moveToPoint:atOffset:", Move.self), lift = call(path, "liftUpAtOffset:", Lift.self)
            // Where the finger is at a part of its way.
            func spot(_ part: Double) -> CGPoint {
                let long = part * Double(corners.count - 1), at = min(Int(long), max(corners.count - 2, 0)), rest = long - Double(at)
                guard corners.count > 1 else { return first }
                return CGPoint(x: corners[at].x + (corners[at + 1].x - corners[at].x) * rest, y: corners[at].y + (corners[at + 1].y - corners[at].y) * rest)
            }
            let steps = rate > 0 ? max(corners.count - 1, Int(seconds * rate)) : max(corners.count - 1, 1)
            for step in 1...steps { move.0(path, move.1, spot(Double(step) / Double(steps)), wait + seconds * Double(step) / Double(steps)) }
            lift.0(path, lift.1, wait + seconds + max(rest, 0.005))
            add.0(record, add.1, path)
        }
        let go = call(record, "synthesizeWithError:", Go.self)
        var error: NSError?
        if !go.0(record, go.1, &error) { note("a touch failed: \(error?.localizedDescription ?? "")") }
        Thread.sleep(forTimeInterval: 0.2)
    }

    // MARK: What is on the disk

    /// The app's own folder. In the simulator it lies beside the one of these tests.
    var documents: URL? {
        let all = URL(filePath: NSHomeDirectory()).deletingLastPathComponent()
        let mine = ((try? FileManager.default.contentsOfDirectory(at: all, includingPropertiesForKeys: nil)) ?? []).filter { FileManager.default.fileExists(atPath: $0.appending(path: "Documents/Notebooks").path) }
        return mine.first?.appending(path: "Documents")
    }
    struct Book { var name: String; var pages: [String]; var inks: Int; var bytes: Int; var things = 0 }
    var books: [Book] {
        guard let root = documents?.appending(path: "Notebooks") else { return [] }
        return ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []).compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: "notebook.json")), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            let inks = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []).filter { $0.pathExtension == "ink" }
            return Book(name: json["name"] as? String ?? "", pages: json["pages"] as? [String] ?? [], inks: inks.count, bytes: inks.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }, things: (json["things"] as? [String: [Any]] ?? [:]).values.reduce(0) { $0 + $1.count })
        }
    }
    func book(_ name: String) -> Book? { books.first { $0.name == name } }

    /// Changes something on the stand-in for Drive, behind the app's back, and returns what is there.
    @discardableResult func drive(_ query: String) -> String {
        var parts = URLComponents(string: "http://127.0.0.1:8787/control")!
        parts.query = query
        let done = expectation(description: "drive")
        var text = ""
        // These tests may use no plain http, so the request is written by hand.
        DispatchQueue.global().async {
            var read: InputStream?, write: OutputStream?
            Stream.getStreamsToHost(withName: "127.0.0.1", port: 8787, inputStream: &read, outputStream: &write)
            read?.open(); write?.open()
            let ask = Array("GET /control?\(parts.percentEncodedQuery ?? "") HTTP/1.0\r\n\r\n".utf8)
            _ = write?.write(ask, maxLength: ask.count)
            var all = Data(), buffer = [UInt8](repeating: 0, count: 4000)
            while let got = read?.read(&buffer, maxLength: buffer.count), got > 0 { all.append(contentsOf: buffer.prefix(got)) }
            text = String(decoding: all, as: UTF8.self)
            read?.close(); write?.close()
            done.fulfill()
        }
        wait(for: [done], timeout: 20)
        if !text.contains("files") { note("the stand-in for Drive said: \(text.prefix(200))") }
        return (try? String(contentsOf: Self.folder.appending(path: "stub/drive-now.txt"), encoding: .utf8)) ?? ""
    }
}
