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

    /// Puts folders and notebooks where the app keeps them. The app must be closed.
    private func fill() throws {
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
        let all: [(String, String?, String?, [String])] = [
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
        for (n, one) in all.enumerated() {
            let id = UUID().uuidString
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
            if !prints.isEmpty {
                book["prints"] = prints
                book["down"] = true
                try FileManager.default.copyItem(at: files.appending(path: "pictures-lecture.pdf"), to: place.appending(path: "lecture.pdf"))
            }
            try JSONSerialization.data(withJSONObject: book).write(to: place.appending(path: "notebook.json"))
            if one.0 == "Integrals" {
                let answer = "Because $v$ itself is negative.\n\nYou chose $dv = e^{-x}\\,dx$, so $v = -e^{-x}$. The rule subtracts $\\int v\\,du$:\n\n$$-\\int \\left(-e^{-x}\\right)dx = +\\int e^{-x}\\,dx$$\n\nTwo minus signs make a plus. Your last line is right, and your check confirms it."
                let turn: Json = ["id": UUID().uuidString, "text": "Why is there a plus in the second line?", "answer": answer]
                try JSONSerialization.data(withJSONObject: [turn]).write(to: place.appending(path: "chat.json"))
            }
        }
    }

    private func prepare(_ key: String?) throws {
        begin(key)
        tap("Add")
        tap("Quick note")
        word(0.3, 0.4)
        Thread.sleep(forTimeInterval: 2)
        home()
        app.terminate()
        Thread.sleep(forTimeInterval: 1)
        try fill()
        again(["-reading", "NO"])
    }

    // MARK: The pictures

    func testPictures() throws {
        try prepare(nil)
        save("home", wait: 4)
        for (name, file) in [("Eigenvectors", "handwriting"), ("Lecture 4", "slides"), ("Sketchbook", "canvas")] {
            open(name)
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
        open("Integrals")
        let ai = app.buttons["Claude"].firstMatch
        if ai.waitForExistence(timeout: 6) { ai.tap() } else { XCTFail("no button for the AI") }
        save("answer", wait: 4)
    }
}
