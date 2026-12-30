import PencilKit
import SwiftUI
import UIKit

func say(_ text: String) { print("Z W " + text); fflush(stdout) }
extension Touched {
    init(_ at: CGPoint, _ time: Double, _ force: Double) { (self.at, self.time, self.force, number, azimuth, altitude) = (at, time, force, nil, 0.8, 1) }
}

func wave(_ from: CGPoint, _ long: Double, _ hex: String, _ kind: PKInkingTool.InkType = .pen, _ wide: Double = 5) -> PKStroke {
    PKStroke(ink: PKInk(kind, color: Ink.color(hex)), path: PKStrokePath(controlPoints: (0..<60).map { step in
        let part = Double(step) / 59
        return PKStrokePoint(location: CGPoint(x: from.x + part * long, y: from.y + (kind == .marker ? 0 : sin(part * 40) * 12)), timeOffset: part, size: CGSize(width: wide, height: wide), opacity: 1, force: 1, azimuth: 0, altitude: 1)
    }, creationDate: .now))
}

final class Try: UIViewController {
    let store = Store()
    var shots: [(String, UIImage)] = []

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        view.backgroundColor = .systemTeal
        UserDefaults.standard.set(true, forKey: "pencil")
        Task { @MainActor in
            await run()
            finish()
        }
    }

    func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    func shot(_ name: String, _ view: UIView, _ part: CGRect? = nil) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        shots.append((name, UIGraphicsImageRenderer(bounds: part ?? view.bounds, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }))
    }

    func put(_ all: some View, _ size: CGSize, dark: Bool = false) -> UIViewController {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        let host = UIHostingController(rootView: AnyView(all.tint(Color.vivid).environment(store).environment(cloud).environment(icloud).environment(reading)))
        addChild(host)
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        host.traitOverrides.activeAppearance = .active
        host.view.frame = CGRect(origin: .zero, size: size)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        return host
    }

    func away(_ host: UIViewController) {
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }

    func fill(_ sheets: [Sheet], _ tint: Tint, down: Bool = false) -> UUID {
        let book = store.add("Physics", in: nil).id, pages = sheets.map { _ in UUID() }
        var things = [Thing(.box, from: CGPoint(x: 60, y: 520), to: CGPoint(x: 230, y: 620), color: "2338B8"), Thing(.arrow, from: CGPoint(x: 240, y: 570), to: CGPoint(x: 340, y: 570), color: "000000"), Thing(.note, from: CGPoint(x: 360, y: 490), to: CGPoint(x: 520, y: 640), color: "FFD60A"), Thing(.text, from: CGPoint(x: 560, y: 540), to: CGPoint(x: 700, y: 580), color: "000000")]
        for (index, words) in ["Pressure", "", "A note", "Typed words"].enumerated() { things[index].words = words }
        things[3].grow()
        store.update(book) {
            $0.pages = pages
            $0.down = down ? true : nil
            $0.sheets = Dictionary(uniqueKeysWithValues: zip(pages.map(\.uuidString), sheets))
            for page in pages { $0.lay(tint, on: page.uuidString) }
            $0.things = [pages[0].uuidString: things]
        }
        var strokes = Ink.all.enumerated().map { wave(CGPoint(x: 60, y: 130 + Double($0.offset) * 50), 300, $0.element) }
        strokes += Ink.lights.enumerated().map { wave(CGPoint(x: 420, y: 130 + Double($0.offset) * 50), 340, $0.element, .marker, 24) }
        strokes += Ink.lights.enumerated().map { wave(CGPoint(x: 440, y: 130 + Double($0.offset) * 50), 140, "000000") }
        strokes += [wave(CGPoint(x: 60, y: 390), 300, "000000", .pencil, 6), wave(CGPoint(x: 420, y: 390), 300, "2338B8", .fountainPen, 6)]
        for page in pages { try! Disk.write(PKDrawing(strokes: strokes).dataRepresentation(), to: Disk.ink(book, page)) }
        return book
    }

    func run() async {

        do {
            func parts(_ c: UIColor) -> [Double] { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; c.getRed(&r, green: &g, blue: &b, alpha: &a); return [r, g, b, a] }
            func far(_ a: UIColor, _ b: UIColor) -> Double { zip(parts(a), parts(b)).map { abs($0 - $1) * 255 }.max()! }
            func lit(_ c: [Double]) -> Double { func f(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }; return 0.2126 * f(c[0]) + 0.7152 * f(c[1]) + 0.0722 * f(c[2]) }
            var worst = (0.0, ""), drift = (0.0, ""), faint = (99.0, ""), off = 0, marks = 0
            for r in 0...8 { for g in 0...8 { for b in 0...8 {
                let color = UIColor(red: Double(r) / 8, green: Double(g) / 8, blue: Double(b) / 8, alpha: 1), name = Ink.hex(color), plain = Ink.color(name)
                let first = PKDrawing(strokes: [wave(.zero, 50, name, .marker, 20)])
                var now = first
                for turn in 1...10 {
                    now = Ink.fit(now, dark: true)
                    if now.strokes[0].ink.color.cgColor.alpha >= 0.95 { marks += 1 }
                    if turn == 1 {
                        let seen = parts(Ink.seen(now.strokes[0].ink.color, true)), paper = 0.11
                        let over = (0..<3).map { seen[$0] * seen[3] + 1 - seen[3] }, bare = (0..<3).map { seen[$0] * seen[3] + paper * (1 - seen[3]) }
                        let clear = (lit(over) + 0.05) / (lit(bare) + 0.05)
                        if clear < faint.0 { faint = (clear, name) }
                    }
                    now = Ink.fit(now, dark: false)
                    if turn == 1 { let d = far(now.strokes[0].ink.color, plain); if d > worst.0 { worst = (d, name) }; if d > 1.5 { off += 1 } }
                }
                let d = far(now.strokes[0].ink.color, plain); if d > drift.0 { drift = (d, name) }
            } } }
            say("729 colours: once \(worst), ten times \(drift), changed by more than 1: \(off), not marked: \(marks), least contrast of white under it \(faint)")
        }
        First.shared.done()
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        for key in ["bar", "bar.board", "bar.canvas", "dock", "bar.solid", "bar.glass"] { UserDefaults.standard.removeObject(forKey: key) }
        for hex in Ink.all + Ink.lights + ["FFFFFF", "7D7D82"] {
            let seen = Ink.color(hex, dark: true)
            say("\(hex) looks \(Ink.hex(seen)), and that is kept as \(Ink.hex(Ink.kept(seen, dark: true)))")
        }
        // Does a tool that is made where it is dark keep its colour?
        UITraitCollection(userInterfaceStyle: .dark).performAsCurrent { say("a tool made in the dark writes \(Ink.hex(PKInkingTool(.pen, color: Ink.color("000000")).color)), blue \(Ink.hex(PKInkingTool(.pen, color: Ink.color("2338B8")).color))") }

        for hex in Ink.lights {
            let one = PKInkingTool(.marker, color: Ink.marker(Ink.color(hex)), width: 18).color
            let data = PKDrawing(strokes: [PKStroke(ink: PKInk(.marker, color: one), path: wave(.zero, 50, hex, .marker).path)]).dataRepresentation()
            let back = Ink.fit(try! PKDrawing(data: data), dark: false).strokes[0].ink.color
            say("marker \(hex): \(Ink.hex(one)) at \(one.cgColor.alpha), on white again \(Ink.hex(back)) at \(back.cgColor.alpha)")
        }
        let book = fill([.squares, .squares], .dark), page = store[book]!.pages[0]
        // Written before it was highlighted, and after.
        var strokes = Ink.lights.enumerated().flatMap { [wave(CGPoint(x: 60, y: 130 + Double($0.offset) * 50), 300, "000000", .pen, 3), wave(CGPoint(x: 50, y: 130 + Double($0.offset) * 50), 320, $0.element, .marker, 24)] }
        strokes += Ink.lights.enumerated().flatMap { [wave(CGPoint(x: 440, y: 130 + Double($0.offset) * 50), 320, $0.element, .marker, 24), wave(CGPoint(x: 450, y: 130 + Double($0.offset) * 50), 300, "000000", .pen, 3)] }
        strokes += [wave(CGPoint(x: 50, y: 400), 320, "FFD60A", .marker, 24), wave(CGPoint(x: 200, y: 400), 320, "FFD60A", .marker, 24)]
        try! Disk.write(PKDrawing(strokes: strokes).dataRepresentation(), to: Disk.ink(book, page))
        let desk = Desk()
        desk.open(book, in: store, reading: false)
        desk.strip.frame = CGRect(x: 0, y: 0, width: 840, height: 640)
        view.addSubview(desk.strip)
        desk.strip.layoutIfNeeded()
        await wait(1.5)
        func alphas(_ name: String) {
            func all(_ drawing: PKDrawing?) -> [String] { Array(Set((drawing?.strokes ?? []).filter { $0.ink.inkType == .marker }.map { "\(Ink.hex($0.ink.color)) \(String(format: "%.2f", $0.ink.color.cgColor.alpha))" })).sorted() }
            desk.flush()
            say("\(name): on the page \(all(desk.strip.page?.drawing)), in the file \(all(Disk.drawing(book, page)))")
        }
        alphas("dark")
        shot("dark", desk.strip)
        desk.pick(.marker)
        await wait(0.8)
        desk.strip.page?.write((0..<60).map { step in Touched(CGPoint(x: 60 + Double(step) * 6, y: 520), Double(step) / 100, 0.6) })
        await wait(1)
        alphas("dark, highlighted more")
        shot("dark, highlighted more", desk.strip)
        let bar = put(NotebookView(id: book, path: .constant([])), CGSize(width: 1100, height: 640))
        await wait(2)
        shot("with the bar", bar.view)
        away(bar)
        shots.append(("a screenshot", desk.screenshot(CGRect(x: 0, y: 0, width: 840, height: 640))))
        desk.lay(.squares, .blue)
        await wait(1.5)
        alphas("white")
        shot("the same on white", desk.strip)
        desk.undo()
        await wait(1)
        alphas("white, undone")
        shot("undone on white", desk.strip)
        desk.lay(.squares, .dark)
        await wait(1)
        desk.redo()
        await wait(1)
        alphas("dark, redone")
        shot("redone on dark", desk.strip)
        desk.lay(.squares, .blue)
        desk.go(to: 1)
        await wait(1)
        desk.go(to: 0)
        await wait(1.5)
        alphas("white, come back to")
        shot("white, come back to", desk.strip)
        desk.close()
    }

    func finish() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let columns = 3, small = CGSize(width: 640, height: 480), rows = (shots.count + columns - 1) / columns
        let sheet = UIGraphicsImageRenderer(size: CGSize(width: Double(columns) * (small.width + 10), height: Double(rows) * (small.height + 30)), format: format).image { _ in
            for (index, shot) in shots.enumerated() {
                let place = CGPoint(x: Double(index % columns) * (small.width + 10), y: Double(index / columns) * (small.height + 30)), part = min(small.width / shot.1.size.width, small.height / shot.1.size.height)
                (shot.0 as NSString).draw(at: place, withAttributes: [.font: UIFont.boldSystemFont(ofSize: 17), .foregroundColor: UIColor.white])
                shot.1.draw(in: CGRect(x: place.x, y: place.y + 22, width: shot.1.size.width * part, height: shot.1.size.height * part))
            }
        }
        let data = sheet.jpegData(compressionQuality: 0.85)!.base64EncodedString()
        for start in stride(from: 0, to: data.count, by: 4000) { print("P:" + data.dropFirst(start).prefix(4000)) }
        fflush(stdout)
        exit(0)
    }
}

final class Delegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1100, height: 900))
        window.rootViewController = Try()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

NSSetUncaughtExceptionHandler { error in
    print("Z W stopped: \(error.name.rawValue) \(error.reason ?? "")\n" + error.callStackSymbols.prefix(24).map { "Z W " + $0 }.joined(separator: "\n"))
    fflush(stdout)
}
_ = UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(Delegate.self))
