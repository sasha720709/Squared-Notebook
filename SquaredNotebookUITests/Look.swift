import XCTest

final class Look: XCTestCase {
    let app = XCUIApplication()
    var n = 0
    func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        n += 1
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: String(format: "/tmp/shots/%@%02d-%@.png", ProcessInfo.processInfo.environment["TAG"] ?? "", n, name)))
    }
    func line(_ a: (Double, Double), _ b: (Double, Double)) {
        let page = app.windows.firstMatch
        page.coordinate(withNormalizedOffset: CGVector(dx: a.0, dy: a.1))
            .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: b.0, dy: b.1)))
    }
    func testReal() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch(); app.buttons["new"].firstMatch.tap()
        let name = app.alerts.textFields.firstMatch
        _ = name.waitForExistence(timeout: 5); name.typeText("Algorithms"); app.alerts.buttons["Create"].tap(); shot("wide")
        line((0.3, 0.6), (0.5, 0.45)); shot("finger")
        app.staticTexts["1 / 1"].firstMatch.tap(); shot("menu"); app.buttons["New page after this one"].firstMatch.tap(); shot("p2")
        app.buttons["Previous page"].firstMatch.tap()
        line((0.5, 0.75), (0.5, 0.15)); line((0.5, 0.75), (0.5, 0.15)); shot("scrolled"); line((0.5, 0.75), (0.5, 0.15)); line((0.5, 0.75), (0.5, 0.15)); shot("turned")
        app.buttons["ask"].firstMatch.tap(); line((0.3, 0.3), (0.5, 0.5)); shot("asked")
        app.buttons["Answers"].firstMatch.tap(); shot("panel")
    }
    func testLook() {
        continueAfterFailure = true
        if ProcessInfo.processInfo.environment["WIDE"] != nil { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch(); shot("shelf")
        app.buttons["new"].tap()
        let name = app.alerts.textFields.firstMatch
        _ = name.waitForExistence(timeout: 5); name.typeText("Calculus 2"); app.alerts.buttons["Create"].tap()
        shot("page")
        line((0.2, 0.2), (0.4, 0.3)); line((0.4, 0.2), (0.2, 0.3)); line((0.5, 0.25), (0.7, 0.25)); line((0.5, 0.28), (0.7, 0.28))
        shot("ink")
        app.buttons["Undo"].firstMatch.tap(); shot("undo"); app.buttons["Redo"].firstMatch.tap()
        app.pinch(withScale: 2.5, velocity: 2); shot("zoomed")
        app.pinch(withScale: 0.2, velocity: -2); shot("out")
        app.buttons["ask"].firstMatch.tap(); shot("asking")
        line((0.15, 0.17), (0.75, 0.33)); shot("circled")
        if app.buttons["Add the key"].waitForExistence(timeout: 5) {
            app.buttons["Add the key"].tap()
            let key = app.secureTextFields["key"]; _ = key.waitForExistence(timeout: 5); key.tap(); key.typeText("sk-ant-demo")
            shot("settings"); app.buttons["Save"].tap(); shot("saved"); app.buttons["Done"].firstMatch.tap()
        }
        shot("question")
        let pad = app.descendants(matching: .any)["pad"].firstMatch
        if pad.exists {
            pad.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3)).press(forDuration: 0.05, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.7)))
        }
        let type = app.descendants(matching: .any)["type"].firstMatch
        if type.exists { type.tap(); type.typeText("Solve this for x") }
        shot("typed")
        app.buttons["send"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1); shot("waiting"); Thread.sleep(forTimeInterval: 6); shot("answer")
        app.buttons["Answers"].firstMatch.tap(); shot("closed")
        line((0.2, 0.5), (0.4, 0.5)); shot("more-ink")
        app.buttons["Next page"].firstMatch.tap(); shot("page2"); app.buttons["Previous page"].firstMatch.tap(); shot("page1")
        app.terminate(); app.launch(); shot("shelf-again")
        app.staticTexts["Calculus 2"].tap(); app.buttons["Answers"].firstMatch.tap(); shot("reopened")
    }
}
