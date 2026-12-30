import PencilKit
import XCTest

/// Fills the app with made-up notes and takes the pictures for the App Store. Everything in them is the app itself.
final class Pictures: HandsCase {
    private typealias Json = [String: Any]
    private struct Ink: Decodable { var ink: String; var color: String; var p: [[Double]] }

    private func save(_ name: String, wait: Double = 2) {
        Thread.sleep(forTimeInterval: wait)
        let folder = Self.folder.appending(path: "pictures")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data: Data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: folder.appending(path: name + ".png"))
    }

    // MARK: The notes

    private func color(_ hex: String) -> UIColor {
        let n = Int(hex, radix: 16) ?? 0
        let r = CGFloat((n >> 16) & 255) / 255
        let g = CGFloat((n >> 8) & 255) / 255
        let b = CGFloat(n & 255) / 255
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }

    private func drawing(_ inks: [Ink]) -> PKDrawing {
        var strokes: [PKStroke] = []
        for one in inks {
            let marker: Bool = one.ink == "marker"
            var points: [PKStrokePoint] = []
            for (n, p) in one.p.enumerated() {
                // The app's own pen: PencilKit draws a point twice as wide as its size, less four.
                let wide: CGFloat = marker ? CGFloat(p[2]) : CGFloat((p[2] + 4) / 2)
                let place = CGPoint(x: p[0], y: p[1])
                let size = CGSize(width: wide, height: wide)
                let time: TimeInterval = Double(n) * 0.01
                points.append(PKStrokePoint(location: place, timeOffset: time, size: size, opacity: 1, force: 1, azimuth: 0, altitude: 1.2))
            }
            // A curve ends at its last point only if that point is there three times.
            if let first = points.first, let last = points.last { points = [first, first] + points + [last, last] }
            let kind: PKInkingTool.InkType = marker ? .marker : .pen
            let path = PKStrokePath(controlPoints: points, creationDate: Date())
            strokes.append(PKStroke(ink: PKInk(kind, color: color(one.color)), path: path))
        }
        return PKDrawing(strokes: strokes)
    }

    /// The notebooks that were put there, by name.
    private var made: [String: String] = [:]

    /// Puts folders and notebooks where the app keeps them. The app must be closed.
    /// In a mess, some notes have no real name and lie on the main page, for the AI to put in order.
    private func fill(mess: Bool = false, dark: Bool = false) throws {
        guard let root = documents else { return XCTFail("the app has no folder yet") }
        let files = Self.folder.appending(path: "files")
        let data = try Data(contentsOf: files.appending(path: "pictures-ink.json"))
        let inks = try JSONDecoder().decode([String: [Ink]].self, from: data)
        let books = root.appending(path: "Notebooks")
        for old in try FileManager.default.contentsOfDirectory(at: books, includingPropertiesForKeys: nil) { try FileManager.default.removeItem(at: old) }

        let now: Double = Date().timeIntervalSinceReferenceDate
        var folders: [Json] = []
        var ids: [String: String] = [:]
        for name in ["Economics", "Mathematics", "Physics", "Personal"] {
            let id = UUID().uuidString
            ids[name] = id
            folders.append(["id": id, "name": name])
        }
        let library: Json = ["folders": folders, "documents": [Json](), "bin": [Json](), "goneFiles": [String](), "goneBooks": [String]()]
        try JSONSerialization.data(withJSONObject: library).write(to: root.appending(path: "library.json"))

        /// Name, folder, cover, pages.
        let loose: [(String, String?, String?, [String])] = [
            ("Note 28 Dec at 16:15", nil, nil, ["parts"]),
            ("Note 28 Dec at 10:02", nil, nil, ["pendulum"]),
            ("Note 27 Dec at 21:40", nil, nil, ["trip"]),
            ("Eigenvectors", "Mathematics", nil, ["eigen"]),
            ("Lecture 4", "Economics", nil, ["s1", "s2", "s3"]),
            ("Sketchbook", nil, nil, ["plant"]),
            ("Statistics", nil, "grid.sage", ["eigen"]),
        ]
        let tidy: [(String, String?, String?, [String])] = [
            ("Eigenvectors", nil, nil, ["eigen"]),
            ("Lecture 4", nil, nil, ["s1", "s2", "s3"]),
            ("Integrals", nil, nil, ["parts"]),
            ("Pendulum", nil, "waves.navy", ["pendulum"]),
            ("Sketchbook", nil, nil, ["plant"]),
            ("Statistics", nil, "grid.sage", ["eigen"]),
            ("Reading list", nil, "arches.sand", ["trip"]),
            ("Weekend", nil, "triangles.rose", ["trip"]),
            ("Exercises 3", "Mathematics", nil, ["parts"]),
            ("Exercises 4", "Mathematics", nil, ["eigen"]),
            ("Waves", "Physics", nil, ["pendulum"]),
            ("Lab report", "Physics", nil, ["pendulum"]),
            ("Lecture 3", "Economics", nil, ["trip"]),
            ("Packing", "Personal", nil, ["trip"]),
        ]
        let all = mess ? loose : tidy
        for (n, one) in all.enumerated() {
            let id = UUID().uuidString
            made[one.0] = id
            let place = books.appending(path: id)
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            var pages: [String] = []
            var prints: [String: Json] = [:]
            for (at, key) in one.3.enumerated() {
                let page = UUID().uuidString
                pages.append(page)
                try drawing(inks[key] ?? []).dataRepresentation().write(to: place.appending(path: page + ".ink"))
                if key.hasPrefix("s") { prints[page] = ["file": "lecture.pdf", "page": at, "tall": 0.5625] as Json }
            }
            let time: Double = now - Double(n) * 5400 - 600
            var book: Json = ["id": id, "name": one.0, "changed": time, "seen": time, "pages": pages, "open": 0]
            if let folder = one.1 { book["folder"] = ids[folder] }
            if let cover = one.2 { book["cover"] = cover }
            if one.0 == "Sketchbook" { book["canvas"] = true }
            if dark, prints.isEmpty { book["darks"] = pages }
            if !prints.isEmpty {
                book["prints"] = prints
                book["down"] = true
                try FileManager.default.copyItem(at: files.appending(path: "pictures-lecture.pdf"), to: place.appending(path: "lecture.pdf"))
            }
            try JSONSerialization.data(withJSONObject: book).write(to: place.appending(path: "notebook.json"))
            // The typed copy of this page, word for word what is written on it.
            if one.0 == "Integrals" {
                let body = "\\section*{Integration by parts}\n\\[\\int u\\,dv = uv - \\int v\\,du\\]\nFind $\\int x e^{-x}\\,dx$\n\\begin{align*}\nu &= x & dv &= e^{-x}\\,dx\\\\\ndu &= dx & v &= -e^{-x}\n\\end{align*}\n\\begin{align*}\n\\int x e^{-x}\\,dx &= -x e^{-x} + \\int e^{-x}\\,dx\\\\\n&= -x e^{-x} - e^{-x} + C\\\\\n&= \\underline{-(x+1)\\,e^{-x} + C}\n\\end{align*}\n\\textbf{Check: differentiate}\n\\[-e^{-x} + (x+1)\\,e^{-x} = x e^{-x}\\]"
                let copy: Json = ["name": "Integrals typed", "front": false, "title": "Integrals", "lines": "", "wishes": "", "body": body, "from": "", "ink": true]
                try JSONSerialization.data(withJSONObject: copy).write(to: place.appending(path: "copy.json"))
            }
            // What an AI says about the two notes, which are both here: "Eigenvectors" and "Pendulum".
            if one.0 == "Eigenvectors", !mess {
                let answer = "Yes. In “Pendulum”, page 1, you have one pendulum with $T = 2\\pi\\sqrt{L/g}$.\n\nJoin two of them with a spring, and you get a matrix with the same eigenvectors as $A$ on this page:\n\n$$v_1 = \\begin{pmatrix}1\\\\1\\end{pmatrix} \\quad v_2 = \\begin{pmatrix}1\\\\-1\\end{pmatrix}$$\n\nWith $v_1$ both swing together, with $v_2$ against each other."
                let turn: Json = ["id": UUID().uuidString, "text": "Do I need this for my physics notes?", "answer": answer]
                try JSONSerialization.data(withJSONObject: [turn]).write(to: place.appending(path: "chat.json"))
            }
        }
    }

    private func prepare(_ key: String?, mess: Bool = false, dark: Bool = false) throws {
        begin(key)
        tap("Add")
        tap("Quick note")
        word(0.3, 0.4)
        Thread.sleep(forTimeInterval: 2)
        home()
        app.terminate()
        Thread.sleep(forTimeInterval: 1)
        try fill(mess: mess, dark: dark)
        again(["-reading", "NO"])
    }

    // MARK: The pictures

    func testPictures() throws {
        try prepare(nil)
        save("home", wait: 4)
        for (name, file) in [("Eigenvectors", "handwriting"), ("Lecture 4", "slides"), ("Sketchbook", "canvas")] {
            open(name)
            if file == "slides" {
                // The highlighter of the app itself, over printed words.
                save("slides-plain", wait: 3)
                any("tool-marker").tap()
                Thread.sleep(forTimeInterval: 0.5)
                line((0.095, 0.2355), (0.545, 0.2355), .slow)
                Thread.sleep(forTimeInterval: 1)
                any("tool-pen").tap()
            }
            save(file, wait: 3)
            again(["-reading", "NO"])
            Thread.sleep(forTimeInterval: 1)
        }
        tap("Add")
        save("add", wait: 1)
        tap("Notebook")
        save("new-notebook", wait: 2)
    }

    func testPictureOfTheAnswer() throws {
        try prepare("sk-ant-demo")
        open("Eigenvectors")
        let ai = app.buttons["Claude"].firstMatch
        if ai.waitForExistence(timeout: 6) { ai.tap() } else { XCTFail("no button for the AI") }
        save("answer", wait: 4)
    }

    /// The two pictures with an open notebook, with three of them in tabs.
    func testPicturesWithTabs() throws {
        try prepare("sk-ant-demo")
        let ids: [String] = ["Eigenvectors", "Pendulum", "Integrals"].compactMap { made[$0] }
        let quoted: [String] = ids.map { "\"" + $0 + "\"" }
        again(["-reading", "NO", "-tabs.open", "(" + quoted.joined(separator: ",") + ")"])
        open("Eigenvectors")
        XCTAssertTrue(any("tabs").waitForExistence(timeout: 6), "no tabs")
        save("handwriting-tabs", wait: 3)
        let ai = app.buttons["Claude"].firstMatch
        if ai.waitForExistence(timeout: 6) { ai.tap() } else { XCTFail("no button for the AI") }
        save("answer-tabs", wait: 4)
    }

    /// The page where people bring their own AI: first without a key, then with two.
    func testPictureOfTheOwnAI() throws {
        try prepare(nil)
        settings("AI")
        save("own-ai-empty", wait: 2)
        try prepare("AIza-demo")
        again(["-reading", "NO", "-withkey", "sk-ant-demo"])
        settings("AI")
        save("own-ai", wait: 3)
        let device = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "AI on this")).firstMatch
        if device.waitForExistence(timeout: 4) { device.tap(); save("private-ai", wait: 2) } else { XCTFail("no row for the AI on this iPad") }
    }

    /// Setting the app up: the page with all choices, and arranging the buttons.
    func testPictureOfCustomize() throws {
        try prepare(nil)
        tap("Appearance")
        save("appearance", wait: 2)
        open("Arrange the buttons")
        save("arrange", wait: 2)
    }

    /// The same handwriting on dark paper.
    func testPictureOfDarkPaper() throws {
        try prepare(nil, dark: true)
        open("Eigenvectors")
        save("handwriting-dark", wait: 3)
    }

    /// The main page in every colour theme, and the page where they are chosen in one of them.
    func testPictureOfTheThemes() throws {
        try prepare(nil)
        for theme in ["classic", "mint", "blue", "purple", "orange", "rose", "sand", "cyberpunk"] {
            again(["-reading", "NO", "-theme", theme])
            save("home-" + theme, wait: 4)
        }
        again(["-reading", "NO", "-theme", "purple"])
        tap("Appearance")
        save("appearance-purple", wait: 2)
    }

    /// The AI names three notes and puts them in folders. The stand-in answers with what stub-organize.py says.
    func testPictureOfOrganizing() throws {
        try prepare("sk-ant-demo", mess: true)
        save("mess", wait: 3)
        tap("Organize")
        tap("Start")
        XCTAssertTrue(says("Organized: 3 changes", 20), "nothing was organized")
        save("organized", wait: 1)
        tap("Organize")
        save("organize", wait: 2)
    }

    /// A handwritten page typed in LaTeX, with the handwriting on the page after it.
    func testPictureOfTheTypedCopy() throws {
        try prepare("sk-ant-demo")
        hold("Integrals")
        tap("Typed, in LaTeX")
        tap("Type it")
        tap("Keep the typed text", 10)
        XCTAssertTrue(any("wish").waitForExistence(timeout: 40), "no typed copy")
        save("typed", wait: 4)
    }

    /// A model for each job. The simulator can't run the AI on the iPad, so the app is told that it is downloaded,
    /// as it is on an iPad where somebody has done that. Nothing in this test uses it.
    func testPictureOfEachJob() throws {
        try prepare("AIza-demo")
        again(["-reading", "NO", "-withkey", "sk-ant-demo", "-qwen.ready", "YES", "-organize", "YES",
               "-job.reading", "gemini-3.8-flash", "-job.naming", "qwen", "-job.finding", "qwen",
               "-job.organizing", "claude-sonnet-5-6", "-job.typing", "claude-opus-5-6"])
        settings("AI")
        save("own-ai-ready", wait: 3)
        let each = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Choose for each job")).firstMatch
        if each.waitForExistence(timeout: 4) { each.tap(); save("own-ai-jobs", wait: 2) } else { XCTFail("no row for each job") }
    }

    // MARK: The iPhone

    /// Nothing is written on an iPhone, so a file is imported first: that makes the app's folders.
    private func preparePhone(_ key: String?, _ more: [String] = []) throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "only on an iPhone")
        begin(key)
        again(["-import", "/tmp/night/files/Homework 3.pdf"])
        Thread.sleep(forTimeInterval: 4)
        app.terminate()
        Thread.sleep(forTimeInterval: 1)
        try fill()
        again(["-reading", "NO"] + more)
    }

    func testPhonePictureOfHome() throws {
        try preparePhone(nil)
        save("phone-home", wait: 4)
        open("Eigenvectors")
        save("phone-page", wait: 3)
    }

    func testPhonePictureOfTheAnswer() throws {
        try preparePhone("sk-ant-demo")
        open("Eigenvectors")
        let ask = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ask' OR label == 'Claude'")).firstMatch
        if ask.waitForExistence(timeout: 6) { ask.tap() } else { XCTFail("no button for the AI") }
        Thread.sleep(forTimeInterval: 2)
        // The panel opens low. Pulled up at its grip, it shows the answer.
        let grip = any("grip"); XCTAssertTrue(grip.waitForExistence(timeout: 5), "no grip"); let low = grip.frame.minY
        for speed in [XCUIGestureVelocity.default, .fast] where grip.frame.minY > low - 60 { grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: at(0.5, 0.42), withVelocity: speed, thenHoldForDuration: 0); Thread.sleep(forTimeInterval: 1.5); note("the grip went from \(low) to \(grip.frame.minY)") }
        XCTAssertLessThan(grip.frame.minY, low - 60, "the answer doesn't come up")
        save("phone-answer", wait: 4)
    }

    func testPhonePictureOfTheOwnAI() throws {
        try preparePhone("AIza-demo", ["-withkey", "sk-ant-demo", "-qwen.ready", "YES", "-organize", "YES", "-job.reading", "gemini-3.8-flash",
                                       "-job.finding", "qwen", "-job.typing", "claude-opus-5-6"])
        settings("AI")
        save("phone-own-ai", wait: 3)
        let each = app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Choose for each job")).firstMatch
        if each.waitForExistence(timeout: 4) { each.tap(); save("phone-own-ai-jobs", wait: 2) } else { XCTFail("no row for each job") }
    }

    func testPhonePictureOfTheTypedCopy() throws {
        try preparePhone("sk-ant-demo")
        hold("Integrals")
        // While the menu still opens, it takes no tap.
        Thread.sleep(forTimeInterval: 1.5)
        tap("Typed, in LaTeX")
        if app.buttons["Typed, in LaTeX"].firstMatch.waitForExistence(timeout: 1.5) { tap("Typed, in LaTeX") }
        tap("Type it")
        tap("Keep the typed text", 10)
        XCTAssertTrue(any("wish").waitForExistence(timeout: 40), "no typed copy")
        save("phone-typed", wait: 4)
    }
}
