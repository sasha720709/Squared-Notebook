import XCTest

/// Someone who presses everything, in no order. The night's seed decides what comes next, so the same seed does the same again.
final class MonkeyTests: HandsCase {
    private struct Rng: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }

    /// Buttons that lead out of the app. Other tests press them.
    private let not = ["Dictate", "About Dictation", "About Siri", "Enable Dictation", "Sign in to Google Drive", "Sign in to Google and bring them", "I need nothing from there", "Take a photo", "Scan", "Get a key", "Privacy", "Print", "AirDrop", "Continue with Apple", "Continue with Google", "Google Drive", "Sign in to Ben-Gurion University", "Sign in to Moodle again", "Open Claude", "Support"]

    private let words: [String] = ["abc", "שלום", "x^2 + 1", "🎉", "\n", String(repeating: "long ", count: 30), "<b>&amp;</b>", "' OR 1=1"]
    private func quick(_ fingers: Int, _ y: Double) -> [[(Double, Double)]] {
        var all: [[(Double, Double)]] = []
        for n in 0..<fingers { let x: Double = 0.4 + Double(n) / 10; all.append([(x, y), (x, y)]) }
        return all
    }

    private func buttons() -> [(String, CGRect)] {
        guard let root = try? app.snapshot() else { return [] }
        var all: [(String, CGRect)] = []
        func go(_ one: XCUIElementSnapshot) {
            if [.button, .menuItem, .switch, .cell, .slider, .textField, .textView, .searchField, .link].contains(one.elementType), one.isEnabled, one.frame.width > 4, one.frame.height > 4, root.frame.contains(CGPoint(x: one.frame.midX, y: one.frame.midY)) {
                let name = one.label.isEmpty ? one.identifier : one.label
                if !not.contains(where: { name.hasPrefix($0) }) { all.append((name, one.frame)) }
            }
            one.children.forEach(go)
        }
        go(root)
        return all
    }

    private func play(_ number: UInt64, minutes: Double, start: () -> Void) {
        executionTimeAllowance = minutes * 60 + 600
        var dice = Rng(s: Self.seed &* 31 &+ number), steps: [String] = [], crashes = 0, slow = 0, count = 0
        start()
        let end = Date().addingTimeInterval(minutes * 60)
        while Date() < end, crashes < 6 {
            count += 1
            let began = Date(), all = buttons(), size = app.windows.firstMatch.frame.size, took = Date().timeIntervalSince(began)
            if took > 12 { slow += 1; note("\(String(format: "%.0f", took)) seconds without an answer, after \(steps.suffix(4))"); if slow < 4 { shot("slow") } }
            let x = Double.random(in: 0.05...0.95, using: &dice), y = Double.random(in: 0.05...0.95, using: &dice), to = (Double.random(in: 0.05...0.95, using: &dice), Double.random(in: 0.05...0.95, using: &dice))
            let way = Int.random(in: 0..<100, using: &dice)
            if way < 55, let one = all.randomElement(using: &dice), size.width > 0 { add("press “\(one.0.prefix(40))”"); at(one.1.midX / size.width, one.1.midY / size.height).tap() }
            else if way < 60, let one = all.randomElement(using: &dice), size.width > 0 { add("hold “\(one.0.prefix(40))”"); at(one.1.midX / size.width, one.1.midY / size.height).press(forDuration: 1) }
            else if way < 75 { add("draw \(short(x, y)) to \(short(to.0, to.1))"); line((x, y), to, .fast) }
            else if way < 80 { add("pinch \(short(x, y))"); let near = Double.random(in: 0.03...0.35, using: &dice), far = Double.random(in: 0.03...0.35, using: &dice); pinch(x, 0.5, from: near, to: far) }
            else if way < 84 { let fingers = Int.random(in: 2...3, using: &dice); add("\(fingers) fingers"); for _ in 0..<Int.random(in: 1...6, using: &dice) { touch(quick(fingers, y), seconds: 0.05) } }
            else if way < 90, app.keyboards.firstMatch.exists { let word = words.randomElement(using: &dice)!; add("type \(word.prefix(12))"); app.typeText(word) }
            else if way < 93 { let side: UIDeviceOrientation = Bool.random(using: &dice) ? .landscapeLeft : .portrait; add("turn"); XCUIDevice.shared.orientation = side }
            else if way < 95 { add("go away and come back"); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 1); app.activate() }
            else if way < 96 { add("close and open"); again() }
            else { add("tap \(short(x, y))"); at(x, y).tap() }
            if app.state != .runningForeground {
                Thread.sleep(forTimeInterval: 1.5)
                if app.state == .notRunning || app.state == .unknown {
                    crashes += 1
                    note("THE APP CLOSED, after: \(steps.suffix(15).joined(separator: ", then "))"); shot("closed")
                    XCTFail("The app closed by itself after: \(steps.suffix(8).joined(separator: ", then "))")
                    again()
                } else { app.activate(); Thread.sleep(forTimeInterval: 1) }
            }
            // Apple's own page about dictation swallows everything else.
            if count % 8 == 0, app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Siri, Dictation & Privacy'")).firstMatch.exists { app.buttons["Done"].firstMatch.tap(); add("closed Apple's page about dictation") }
            if count % 40 == 0 { shot("step\(count)", wait: 0.2) }
            if count % 120 == 0 { again() }
        }
        note("\(count) steps, closed \(crashes) times, slow \(slow) times, \(books.count) notebooks at the end")
        for one in books where one.pages.isEmpty { XCTFail("“\(one.name)” has no pages any more") }
        again(); shot("end", wait: 2); here("the end")

        /// Written at once: when the app closes, the test may not get any further.
        func add(_ what: String) { steps.append(what); try? steps.suffix(40).joined(separator: "\n").write(toFile: "/tmp/night/out/last-steps-\(number).txt", atomically: true, encoding: .utf8) }
        func short(_ x: Double, _ y: Double) -> String { String(format: "%.2f,%.2f", x, y) }
    }

    func testHome() { play(1, minutes: 14) { begin("sk-ant-demo"); make("Folder", "One"); make("Notebook", "Two"); home() } }
    func testNotebook() { play(2, minutes: 14) { begin("sk-ant-demo"); make("Notebook", "Two"); word(0.3, 0.3) } }
    func testWhiteboard() { play(3, minutes: 14) { begin("sk-ant-demo"); make("Whiteboard", "Board"); word(0.3, 0.3) } }
    func testWithSlides() { play(4, minutes: 12) { begin("AIza-demo", ["-import", "/tmp/night/files/Lecture 5.pptx"]); Thread.sleep(forTimeInterval: 6) } }
    func testWithBadAnswers() { play(5, minutes: 10) { begin("sk-ant-markup-x"); make("Notebook", "Two"); word(0.3, 0.3) } }
    func testPhone() { play(6, minutes: 12) { begin("sk-ant-demo"); shot("start") } }
}
