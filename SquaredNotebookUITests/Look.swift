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
        _ = name.waitForExistence(timeout: 5); name.typeText(title); app.alerts.buttons["Create"].tap()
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
