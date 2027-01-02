import AuthenticationServices
import AVFoundation
import os
import PencilKit
import PhotosUI
import QuickLook
import Speech
import SwiftUI
import UIKit

/// What would lead out of this program: pickers for files and photos, the share sheet, a browser, the microphone. It is
/// counted, and answered as somebody would who changes their mind. A picker for files gives some every other time.
@MainActor private enum Fence {
    static var turned: [String: Int] = [:]
    static var files: [URL] = []
    private static var number = 0
    static func count(_ what: String) { turned[what, default: 0] += 1 }

    static func answer(_ other: UIViewController) {
        number += 1
        let takes = number % 2 == 0 && !files.isEmpty
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            switch other {
            case let one as UIDocumentPickerViewController: if takes { one.delegate?.documentPicker?(one, didPickDocumentsAt: files) } else { one.delegate?.documentPickerWasCancelled?(one) }
            case let one as PHPickerViewController: one.delegate?.picker(one, didFinishPicking: [])
            case let one as UIImagePickerController: one.delegate?.imagePickerControllerDidCancel?(one)
            case let one as UIActivityViewController: one.completionWithItemsHandler?(nil, false, nil, nil)
            case let one as QLPreviewController: one.delegate?.previewControllerDidDismiss?(one)
            default: break
            }
        }
    }

    static func up() {
        func swap(_ kind: AnyClass, _ old: Selector, _ new: Selector, of: Bool = false) {
            guard let a = of ? class_getClassMethod(kind, old) : class_getInstanceMethod(kind, old),
                  let b = of ? class_getClassMethod(kind, new) : class_getInstanceMethod(kind, new) else { return say("nothing to keep in: \(old)") }
            method_exchangeImplementations(a, b)
        }
        swap(UIViewController.self, NSSelectorFromString("presentViewController:animated:completion:"), #selector(UIViewController.fencedPresent(_:animated:completion:)))
        swap(UIApplication.self, NSSelectorFromString("openURL:options:completionHandler:"), #selector(UIApplication.fencedOpen(_:options:done:)))
        swap(UIScene.self, NSSelectorFromString("openURL:options:completionHandler:"), #selector(UIScene.fencedOpen(_:options:done:)))
        swap(ASWebAuthenticationSession.self, NSSelectorFromString("start"), #selector(ASWebAuthenticationSession.fencedStart))
        swap(ASAuthorizationController.self, NSSelectorFromString("performRequests"), #selector(ASAuthorizationController.fencedAsk))
        swap(AVAudioApplication.self, NSSelectorFromString("requestRecordPermissionWithCompletionHandler:"), #selector(AVAudioApplication.fencedHear(_:)), of: true)
        swap(SFSpeechRecognizer.self, NSSelectorFromString("requestAuthorization:"), #selector(SFSpeechRecognizer.fencedRead(_:)), of: true)
    }
}

extension UIViewController {
    @objc fileprivate func fencedPresent(_ other: UIViewController, animated: Bool, completion: (() -> Void)?) {
        let name = "\(type(of: other))"
        guard !["Activity", "DocumentPicker", "PHPicker", "PhotosPicker", "ImagePicker", "QLPreview", "DocumentCamera", "Mail", "Safari", "Print"].contains(where: name.contains) else {
            Fence.count(name)
            completion?()
            return Fence.answer(other)
        }
        fencedPresent(other, animated: animated, completion: completion)
    }
}
extension UIApplication {
    @objc fileprivate func fencedOpen(_ url: URL, options: NSDictionary, done: ((Bool) -> Void)?) {
        Fence.count("address \(url.scheme ?? "?")")
        DispatchQueue.main.async { done?(false) }
    }
}
extension UIScene {
    @objc fileprivate func fencedOpen(_ url: URL, options: NSObject?, done: ((Bool) -> Void)?) {
        Fence.count("address \(url.scheme ?? "?")")
        DispatchQueue.main.async { done?(false) }
    }
}
extension ASWebAuthenticationSession {
    @objc fileprivate func fencedStart() -> Bool {
        MainActor.assumeIsolated { Fence.count("sign in on the web") }
        return false
    }
}
extension ASAuthorizationController {
    @objc fileprivate func fencedAsk() { MainActor.assumeIsolated { Fence.count("sign in with Apple") } }
}
extension AVAudioApplication {
    @objc fileprivate class func fencedHear(_ done: @escaping (Bool) -> Void) { DispatchQueue.global().async { done(false) } }
}
extension SFSpeechRecognizer {
    @objc fileprivate class func fencedRead(_ done: @escaping (SFSpeechRecognizerAuthorizationStatus) -> Void) { DispatchQueue.global().async { done(.denied) } }
}

/// A bad network: what comes is late, wrong, or nothing at all.
final class RambleNet: URLProtocol {
    private static let count = OSAllocatedUnfairLock(initialState: 0)
    static var asked: Int { count.withLock { $0 } }
    private let over = OSAllocatedUnfairLock(initialState: false)

    override class func canInit(with request: URLRequest) -> Bool { CommandLine.arguments.contains("ramble") }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { over.withLock { $0 = true } }

    override func startLoading() {
        let number = Self.count.withLock { $0 += 1; return $0 }, late = [0, 0.05, 0.4, 2][number % 4]
        DispatchQueue.global().asyncAfter(deadline: .now() + late) { [self] in
            guard !over.withLock({ $0 }), let url = request.url else { return }
            let all: [(Int, String)] = [(0, ""), (200, "{}"), (401, "{\"error\":\"no\"}"), (0, ""), (200, "<html><body>Please sign in</body></html>"), (500, ""), (200, "[]"), (404, "Not found"), (429, "{}"), (200, "")]
            let (status, text) = all[number % all.count]
            guard status > 0, let head = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]) else {
                client?.urlProtocol(self, didFailWithError: URLError(number % 3 == 0 ? .timedOut : .notConnectedToInternet))
                return
            }
            client?.urlProtocol(self, didReceive: head, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(text.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}

/// When the main thread doesn't answer for more than a second, the system's own tool writes down where it stands.
private final class RambleWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var runs = true

    init() {
        Thread.detachNewThread { [self] in
            var number = 0
            while lock.withLock({ runs }) {
                let done = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { done.signal() }
                if done.wait(timeout: .now() + 1.2) == .timedOut {
                    number += 1
                    if number < 7 { Self.sample(number) }
                    done.wait()
                }
                usleep(50_000)
            }
        }
    }

    func stop() { lock.withLock { runs = false } }

    private static func sample(_ number: Int) {
        let file = NSTemporaryDirectory() + "ramble-\(number).txt", words = ["sample", "\(ProcessInfo.processInfo.processIdentifier)", "1", "-file", file]
        var child: pid_t = 0, state: Int32 = 0, all: [UnsafeMutablePointer<CChar>?] = words.map { strdup($0) }
        all.append(nil)
        defer { all.forEach { free($0) } }
        guard posix_spawn(&child, "/usr/bin/sample", nil, nil, all, nil) == 0 else { return print("Z S it stands still, and nothing can look where") }
        waitpid(child, &state, 0)
        let lines = (try? String(contentsOfFile: file, encoding: .utf8))?.components(separatedBy: "\n") ?? []
        let start = lines.firstIndex { $0.contains("com.apple.main-thread") } ?? 0
        let main = lines.dropFirst(start).prefix { !$0.contains("Thread_") || $0.contains("com.apple.main-thread") }
        print("Z S it stands still:")
        // What the app's own code was doing, and the very last calls.
        for line in main.filter({ $0.contains("(in Sheet)") }).prefix(30) + ["..."] + main.suffix(25) { print("Z S   " + line.trimmingCharacters(in: CharacterSet(charactersIn: " +!:|")).prefix(210)) }
        fflush(stdout)
    }
}

/// The same numbers for the same beginning.
private struct RambleDice: RandomNumberGenerator {
    var s: UInt64
    init(_ seed: Int) { s = UInt64(truncatingIfNeeded: seed) &* 0x9E37_79B9_7F4A_7C15 &+ 77 }
    mutating func next() -> UInt64 {
        s = s &+ 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func up(_ count: Int) -> Int { Int.random(in: 0..<max(count, 1), using: &self) }
    mutating func one<T>(_ all: [T]) -> T { all[up(all.count)] }
    mutating func chance(_ part: Double) -> Bool { Double.random(in: 0..<1, using: &self) < part }
    mutating func number(_ low: Double, _ high: Double) -> Double { Double.random(in: low..<max(high, low + 1), using: &self) }
}

@Observable private final class RamblePhase { var now = ScenePhase.active }
private struct RambleRoot: View {
    let phase: RamblePhase
    var body: some View { LibraryView().environment(\.scenePhase, phase.now) }
}

/// What VoiceOver finds, with the thing itself: that way it can be pressed.
private struct RambleSeen { let thing: NSObject, name: String, box: CGRect }

extension Try {
    /// "ramble": somebody who taps around in the whole app, as it is on an iPad: every button that can be found, menus,
    /// questions, swipes, pinches, writing with the Pencil and by keyboard, other sizes of the window. Meanwhile another
    /// device renames, deletes and adds things, the network is bad, the memory gets short, and the app is left and comes
    /// back. Nothing may close the app or make it stand still. What leads out of it is kept in. "ramble 7" does other
    /// things, "ramble 7 key" has an AI, a made-up one that wishes for anything, "ramble 7 narrow" a narrow window,
    /// "ramble 7 iphone" is an iPhone. Each deed is in the log behind "Z A". When the app closes, it opens again and
    /// goes on with what is kept: one line can find more than one way to close it.
    func ramble() async {
        // How often it was opened in this line, and when it all began: the workflow opens it again after it has closed.
        let around = ProcessInfo.processInfo.environment, round = around["RAMBLE_ROUND"].flatMap { Int($0) } ?? 0, first = around["RAMBLE_BEGUN"].flatMap { Double($0) } ?? Date.now.timeIntervalSince1970
        let left = 330 - (Date.now.timeIntervalSince1970 - first)
        if round > 0 { say("WRONG it has closed, for the \(round). time. \(Int(left)) s are left") }
        guard left > 20, round < 15 else { return say("ramble: closed \(round) times") }
        let words = CommandLine.arguments, given = words.compactMap { Int($0) }, seed = given.first ?? 1, most = given.count > 1 ? given[1] : 100_000, phone = words.contains("iphone")
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), phase = RamblePhase(), pulse = Pulse(), begun = CACurrentMediaTime()
        let watch = RambleWatch()
        defer {
            pulse.stop()
            watch.stop()
        }
        var dice = RambleDice(seed + round * 1000), number = 0, longest: [(Int, String)] = [], counts: [String: Int] = [:], used: [String: Int] = [:], odd: Set<String> = []
        // What an AI wishes for. What asks another one, a university or a web page has checks of its own.
        var wishes = AbsurdDice(seed + round * 1000)
        let tools = Dictionary((Shelf.tools + Shelf.outside + Shelf.hands).compactMap { tool in (tool["name"] as? String).map { ($0, tool["input_schema"] as? [String: Any] ?? [:]) } }) { one, _ in one }.filter { !["transcribe", "write", "mend", "change", "courses", "fetch"].contains($0.key) }
        guard let window = view.window else { return say("WRONG no window") }
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        if words.contains("key") {
            Stage.now = Stage()
            Key.allow(.claude, true)
        }
        Fence.up()
        Voices.on()
        desk.close()
        desk.strip.removeFromSuperview()

        // MARK: What is in the library

        let sheet = CGRect(x: 0, y: 0, width: 595, height: 842)
        let pdf = UIGraphicsPDFRenderer(bounds: sheet).pdfData { context in
            for page in 0..<5 {
                context.beginPage()
                for line in 0..<30 { ("Page \(page + 1), line \(line + 1): the trace is the sum of all eigenvalues" as NSString).draw(at: CGPoint(x: 50, y: 50 + line * 24), withAttributes: [.font: UIFont.systemFont(ofSize: 12)]) }
            }
        }
        let file = URL.temporaryDirectory.appending(path: "Lecture 4.pdf"), notes = URL.temporaryDirectory.appending(path: "Notes.txt")
        try! pdf.write(to: file)
        try! Data("Some notes\nthat somebody has typed\n".utf8).write(to: notes)
        Fence.files = [file, notes]
        let names = ["Optics", "Linear algebra", "שיעור 3", "Topological sort and what comes after it", "Quick note", "Физика", "Homework 4", "A", "Mechanics"]
        func fill() async {
            let top = store.addFolder(dice.one(["Physics", "Mathematics", "2027", "מדעי המחשב"]), in: nil), inside = store.addFolder("Week \(dice.up(9))", in: top.id)
            for _ in 0..<4 {
                let book = make(dice.up(5) + 1, down: dice.chance(0.5)), place = dice.one([nil, top.id, inside.id] as [UUID?]), name = dice.one(names)
                store.update(book) { ($0.name, $0.folder) = (name, place) }
            }
            if let new = try? await store.importPages(file, in: dice.chance(0.5) ? top.id : nil) { store.update(new.id) { $0.down = Bool.random() } }
            try? store.take([file, notes], into: dice.chance(0.5) ? inside.id : nil)
            if dice.chance(0.5) { _ = store.add("Board", in: nil, board: true) } else { _ = store.sketch(in: nil) }
        }
        for _ in 0..<(round == 0 ? 2 : 0) { await fill() }

        // MARK: The app

        let usual = phone ? CGRect(x: 0, y: 0, width: 393, height: 852) : words.contains("narrow") ? CGRect(x: 0, y: 0, width: 400, height: 860) : view.bounds
        var host: UIHostingController<AnyView>!
        func begin() {
            let new = UIHostingController(rootView: AnyView(RambleRoot(phase: phase).environment(store).environment(cloud).environment(icloud).environment(reading)))
            new.traitOverrides.activeAppearance = .active
            new.traitOverrides.horizontalSizeClass = usual.width < 600 ? .compact : .regular
            addChild(new)
            new.view.frame = usual
            view.addSubview(new.view)
            new.didMove(toParent: self)
            host = new
        }
        func end() {
            (window.rootViewController ?? self).dismiss(animated: false)
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        begin()
        await wait(1.5)

        /// What lies on top: a sheet, a popover, a question.
        func top() -> UIViewController {
            var one: UIViewController = window.rootViewController ?? self
            while let next = one.presentedViewController, !next.isBeingDismissed { one = next }
            return one
        }
        func seen(_ root: UIView) -> [RambleSeen] {
            let all = (root.window ?? window).bounds
            var found: [RambleSeen] = [], known: Set<ObjectIdentifier> = [], kept: [NSObject] = []
            func look(_ thing: NSObject) {
                guard known.insert(ObjectIdentifier(thing)).inserted, !thing.accessibilityElementsHidden else { return }
                kept.append(thing)
                if thing.isAccessibilityElement {
                    let box = thing.accessibilityFrame
                    if box.width > 3, box.height > 3, all.contains(CGPoint(x: box.midX, y: box.midY)) { found.append(RambleSeen(thing: thing, name: thing.accessibilityLabel ?? "?", box: box)) }
                    return
                }
                if let inside = thing.accessibilityElements, !inside.isEmpty { return inside.forEach { if let one = $0 as? NSObject { look(one) } } }
                let count = thing.accessibilityElementCount()
                if count != NSNotFound, count > 0 { for index in 0..<count { if let one = thing.accessibilityElement(at: index) as? NSObject { look(one) } } }
                else if let view = thing as? UIView, !view.isHidden { view.subviews.forEach(look) }
            }
            look(root)
            return found
        }
        /// Rather something that wasn't used yet. What leads back is always welcome.
        func fresh<T>(_ all: [T], _ name: (T) -> String) -> T {
            func often(_ one: T) -> Int { ["Done", "Cancel", "Close", "Back", "OK"].contains(name(one)) ? dice.up(4) : used[name(one), default: 0] }
            let some = (0..<3).map { _ in dice.one(all) }.map { ($0, often($0)) }, one = some.min { $0.1 < $1.1 }!.0
            used[name(one), default: 0] += 1
            return one
        }
        func spot() -> CGPoint {
            let box = host.view.convert(host.view.bounds, to: nil)
            return CGPoint(x: dice.number(box.minX + 3, box.maxX - 3), y: dice.number(box.minY + 3, box.maxY - 3))
        }
        func writing(_ root: UIView) -> UIView? {
            if root.isFirstResponder { return root }
            for one in root.subviews { if let found = writing(one) { return found } }
            return nil
        }

        /// What the menu of this thing would show. A field for text has one of the system's own, which is left alone.
        func shows(_ asks: UIContextMenuInteraction, _ at: CGPoint) -> UIContextMenuConfiguration? {
            guard let one = asks.delegate as? NSObject, !"\(type(of: one))".contains("UIText"), !"\(type(of: asks))".contains("UIText") else { return nil }
            let later = NSSelectorFromString("_contextMenuInteraction:configurationForMenuAtLocation:completion:")
            guard one.responds(to: later) else { return asks.delegate?.contextMenuInteraction(asks, configurationForMenuAtLocation: at) }
            typealias Ask = @convention(c) (NSObject, Selector, UIContextMenuInteraction, CGPoint, @escaping @convention(block) (UIContextMenuConfiguration?) -> Void) -> Void
            var found: UIContextMenuConfiguration?
            unsafeBitCast(one.method(for: later)!, to: Ask.self)(one, later, asks, at) { found = $0 }
            return found
        }
        /// SwiftUI says what is in a menu only when it opens.
        func unfold(_ later: UIDeferredMenuElement) -> [UIMenuElement] {
            // Only what can really be called, or the check itself would close.
            let give = class_getInstanceVariable(type(of: later), "_elementProvider").flatMap { object_getIvar(later, $0) }.map { $0 as AnyObject }
            guard let give, "\(object_getClass(give).map(NSStringFromClass) ?? "")".contains("Block") else {
                if odd.insert("later").inserted {
                    var count: UInt32 = 0, kind: AnyClass? = type(of: later), names: [String] = []
                    while let now = kind, now != NSObject.self {
                        if let all = class_copyIvarList(now, &count) { names += (0..<Int(count)).compactMap { ivar_getName(all[$0]).map { String(cString: $0) } } }
                        kind = class_getSuperclass(now)
                    }
                    say("a part of a menu that comes later can't be read: \(type(of: later)) has \(names.joined(separator: " ")), and \(give.flatMap { object_getClass($0) }.map(NSStringFromClass) ?? "nothing") to call")
                }
                return []
            }
            typealias Give = @convention(block) (@escaping @convention(block) ([UIMenuElement]) -> Void) -> Void
            var all: [UIMenuElement] = []
            unsafeBitCast(give, to: Give.self)({ all = $0 })
            return all
        }
        /// The system's menus aren't opened: on a Mac they would wait for a mouse. Their lines are called as the menu would.
        func lines(_ at: CGPoint, held: Bool) -> (menu: Bool, lines: [UIAction]) {
            var one = window.hitTest(at, with: nil), found = false
            while let now = one {
                let first = (now as? UIButton)?.showsMenuAsPrimaryAction == true || (now as? UIControl)?.showsMenuAsPrimaryAction == true
                if first { found = true }
                for case let asks as UIContextMenuInteraction in now.interactions where first || held {
                    guard let how = shows(asks, now.convert(at, from: nil)) else { continue }
                    typealias Give = @convention(block) ([UIMenuElement]) -> UIMenu?
                    let give = how.responds(to: NSSelectorFromString("actionProvider")) ? how.value(forKey: "actionProvider") : nil
                    let menu = give.flatMap { unsafeBitCast($0 as AnyObject, to: Give.self)([]) } ?? (now as? UIButton)?.menu
                    let all = menu.map(leaves) ?? []
                    if !all.isEmpty { return (true, all) }
                    if first, odd.insert("\(type(of: now))").inserted { say("a menu that can't be read: \(type(of: now)) asks \(asks.delegate.map { "\(type(of: $0))" } ?? "nobody"), gives \(give != nil), then \(menu.map { $0.children.map { "\(type(of: $0))" }.joined(separator: " ") } ?? "nothing")") }
                }
                if first, let menu = (now as? UIButton)?.menu { let all = leaves(menu); if !all.isEmpty { return (true, all) } }
                one = now.superview
            }
            return (found, [])
        }
        func leaves(_ menu: UIMenu) -> [UIAction] {
            menu.children.flatMap { one -> [UIAction] in
                if let inner = one as? UIMenu { return leaves(inner) }
                if let later = one as? UIDeferredMenuElement { return leaves(UIMenu(children: unfold(later))) }
                if let action = one as? UIAction, !action.attributes.contains(.disabled), !action.attributes.contains(.hidden) { return [action] }
                return []
            }
        }
        func tell(_ name: String) -> String { "“\(name.replacingOccurrences(of: "\n", with: " ").prefix(40))”" }
        /// A question of the system is answered, and what it asks to be typed is typed.
        func answer(_ alert: UIAlertController) async -> String {
            for field in alert.textFields ?? [] where dice.chance(0.7) {
                field.text = dice.one(["", "New name", "שם", "a/b", String(repeating: "long ", count: 30)])
                field.sendActions(for: .editingChanged)
            }
            guard !alert.actions.isEmpty else { alert.dismiss(animated: false); return "a question without an answer" }
            let action = dice.one(alert.actions)
            typealias Act = @convention(block) (UIAlertAction) -> Void
            let act = action.value(forKey: "handler").map { unsafeBitCast($0 as AnyObject, to: Act.self) }
            await withCheckedContinuation { done in alert.dismiss(animated: false) { done.resume() } }
            act?(action)
            return "answer \(tell(action.title ?? "?")) to \(tell(alert.title ?? alert.message ?? "?"))"
        }

        /// Pressed as VoiceOver does it: made-up fingers don't reach SwiftUI's own buttons. What doesn't hear that gets the finger.
        func press(_ one: RambleSeen, _ at: CGPoint) async -> String {
            let traits = one.thing.accessibilityTraits, name = tell(one.name)
            if traits.contains(.notEnabled), dice.chance(0.9) { return "off: \(name)" }
            if traits.contains(.adjustable), dice.chance(0.8) {
                for _ in 0...dice.up(4) { if dice.chance(0.5) { one.thing.accessibilityIncrement() } else { one.thing.accessibilityDecrement() } }
                return "move \(name)"
            }
            if let all = one.thing.accessibilityCustomActions, !all.isEmpty, dice.chance(0.2) {
                let action = dice.one(all)
                print("Z A     now \(tell(action.name)) of it")
                fflush(stdout)
                _ = action.actionHandler?(action)
                return "\(tell(action.name)) of \(name)"
            }
            if dice.chance(0.93), one.thing.accessibilityActivate() { return "press \(name)" }
            Finger.kind = .direct
            await play([Glide(from: at, to: at, start: 0.02, long: 0.04)])
            if dice.chance(0.06) { await play([Glide(from: at, to: at, start: 0.02, long: 0.03)]) }
            return "tap \(name)"
        }
        /// Return, as the keyboard sends it: a field for one line is done then.
        func enter(_ field: UIKeyInput) {
            if let one = field as? UITextField {
                if one.delegate?.textFieldShouldReturn?(one) != false { one.sendActions(for: .editingDidEndOnExit) }
            } else if let one = field as? UITextView {
                if one.delegate?.textView?(one, shouldChangeTextIn: one.selectedRange, replacementText: "\n") != false { one.insertText("\n") }
            } else { field.insertText("\n") }
        }

        // MARK: What somebody does

        func deed() async -> String {
            if let stage = Stage.now, stage.script.isEmpty {
                wishes.tags = store.notebooks.prefix(30).map { $0.id.uuidString.prefix(6).lowercased() } + store.folders.prefix(10).map(\.name)
                let name = wishes.chance(0.5) ? "edit" : wishes.one(tools.keys.sorted())
                stage.script = [(wishes.chance(0.3) ? "I look." : "", [(name, wishes.value((tools[name] ?? [:]).merging(["type": "object"]) { $1 }) as? [String: Any] ?? [:])]), (wishes.one(["Done.", "", "$$\\int_0^1 x\\,dx$$ and **bold**"]), [])]
            }
            let now = top()
            if let alert = now as? UIAlertController { return await answer(alert) }
            switch dice.up(100) {
            case 0..<56:
                // Mostly what lies on top, sometimes beside it.
                let root: UIView = now !== window.rootViewController && dice.chance(0.9) ? now.view : window
                let all = seen(root)
                guard !all.isEmpty else {
                    // While pages are only read, there are no buttons, and a tap anywhere brings them back.
                    let at = spot()
                    Finger.kind = .direct
                    await play([Glide(from: at, to: at, start: 0.02, long: 0.06)])
                    return "tap where there is no button"
                }
                let one = fresh(all) { $0.name }, at = CGPoint(x: one.box.midX, y: one.box.midY), menu = lines(at, held: false)
                if menu.menu {
                    guard !menu.lines.isEmpty else { return "a menu that can't be read: \(tell(one.name))" }
                    let line = fresh(menu.lines) { $0.title }
                    print("Z A     now \(tell(one.name)), then \(tell(line.title))")
                    fflush(stdout)
                    line.performWithSender(nil, target: nil)
                    return "\(tell(line.title)) in the menu \(tell(one.name))"
                }
                print("Z A     now \(tell(one.name)) at \(Int(at.x)) \(Int(at.y))")
                fflush(stdout)
                return await press(one, at)
            case 56..<62:
                let all = seen(window)
                let at = all.isEmpty || dice.chance(0.3) ? spot() : { CGPoint(x: $0.box.midX, y: $0.box.midY) }(dice.one(all)), menu = lines(at, held: true)
                if !menu.lines.isEmpty {
                    let line = fresh(menu.lines) { $0.title }
                    print("Z A     now \(tell(line.title)) of what is held")
                    fflush(stdout)
                    line.performWithSender(nil, target: nil)
                    return "\(tell(line.title)) in the menu of what is held"
                }
                Finger.kind = .direct
                await play([Glide(from: at, to: at, start: 0.02, long: 0.8)])
                return "hold"
            case 62..<68:
                let a = spot(), far = dice.number(60, 600), way: Double = dice.one([0, 0, .pi, .pi, .pi / 2, -.pi / 2, dice.number(0, 6)])
                Finger.kind = .direct
                await play([Glide(from: a, to: CGPoint(x: a.x + cos(way) * far, y: a.y + sin(way) * far), long: dice.number(0.06, 0.5))])
                return "swipe"
            case 68..<75:
                let a = spot(), far = dice.number(5, 300)
                var by: [CGPoint] = []
                for _ in 0..<dice.up(5) { by.append(CGPoint(x: a.x + dice.number(-far, far), y: a.y + dice.number(-far, far))) }
                Finger.kind = .pencil
                await play([Glide(from: a, to: CGPoint(x: a.x + dice.number(-far, far), y: a.y + dice.number(-far, far)), by: by, start: 0.02, long: dice.number(0.05, 0.5))])
                return "the Pencil"
            case 75..<77:
                let a = spot(), far = dice.number(0.3, 2.5), wide = dice.number(40, 160)
                Finger.kind = .direct
                await play([Glide(from: CGPoint(x: a.x - wide, y: a.y), to: CGPoint(x: a.x - wide * far, y: a.y), long: 0.3), Glide(from: CGPoint(x: a.x + wide, y: a.y), to: CGPoint(x: a.x + wide * far, y: a.y), long: 0.3)])
                return "two fingers"
            case 77..<83:
                guard let field = writing(window) as? UIKeyInput else { return "no keyboard" }
                if dice.chance(0.2) { for _ in 0..<dice.up(12) { field.deleteBackward() }; return "delete by keyboard" }
                field.insertText(dice.one(["abc", "trace", "שלום", "x^2 + 1", "🎉", String(repeating: "long ", count: 30), "' OR 1=1", "Optics"]))
                if dice.chance(0.5) { enter(field) }
                return "type"
            case 83..<86:
                let sizes = phone ? [usual.size, usual.size, CGSize(width: 375, height: 667), CGSize(width: 430, height: 932), CGSize(width: 852, height: 393), CGSize(width: 667, height: 375)] : [usual.size, usual.size, CGSize(width: 1180, height: 820), CGSize(width: 820, height: 1180), CGSize(width: 375, height: 820), CGSize(width: 590, height: 400), CGSize(width: 320, height: 480)]
                let size = dice.one(sizes)
                host.traitOverrides.horizontalSizeClass = size.width < 600 || phone ? .compact : .regular
                host.view.frame = CGRect(origin: .zero, size: size)
                host.view.layoutIfNeeded()
                return "another window, \(Int(size.width)) x \(Int(size.height))"
            case 86: NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: UIApplication.shared); return "memory is short"
            case 87:
                for (name, new) in [(UIApplication.willResignActiveNotification, ScenePhase.inactive), (UIApplication.didEnterBackgroundNotification, .background), (UIApplication.willEnterForegroundNotification, .inactive), (UIApplication.didBecomeActiveNotification, .active)] {
                    phase.now = new
                    NotificationCenter.default.post(name: name, object: UIApplication.shared)
                    await wait(dice.one([0, 0.05, 0.4]))
                }
                return "away and back"
            case 88..<93:
                // What came in from another device. It doesn't touch what is open here, except that it can go away.
                let used = store.inUse, free = store.notebooks.filter { !used.contains($0.id) }
                switch dice.up(8) {
                case 0, 1:
                    guard var book = free.randomElement(using: &dice) else { return "nothing for another device" }
                    (book.name, book.changed) = (dice.one(names), .now)
                    if dice.chance(0.3) { book.folder = store.folders.randomElement(using: &dice)?.id }
                    store.adopt(book)
                    return "another device renames a notebook"
                case 2:
                    guard let book = store.notebooks.randomElement(using: &dice) else { return "nothing for another device" }
                    store.delete(.notebook(book.id))
                    return "another device deletes a notebook" + (used.contains(book.id) ? " that is open" : "")
                case 3:
                    guard let folder = store.folders.randomElement(using: &dice) else { return "nothing for another device" }
                    store.forget(folder: folder.id)
                    return "another device deletes a folder"
                case 4:
                    store.adopt(Folder(name: dice.one(names), parent: dice.chance(0.5) ? store.folders.randomElement(using: &dice)?.id : nil))
                    return "another device adds a folder"
                case 5:
                    guard var folder = store.folders.randomElement(using: &dice) else { return "nothing for another device" }
                    folder.parent = store.folders.randomElement(using: &dice)?.id
                    store.adopt(folder)
                    return "another device moves a folder"
                case 6:
                    let book = make(dice.up(3) + 1, down: dice.chance(0.5)), name = dice.one(names), place = dice.chance(0.5) ? store.folders.randomElement(using: &dice)?.id : nil
                    store.update(book) { ($0.name, $0.folder) = (name, place) }
                    return "another device adds a notebook"
                default:
                    guard let one = store.documents.randomElement(using: &dice) else { return "nothing for another device" }
                    store.delete(.document(one.id))
                    return "another device deletes a file"
                }
            case 93:
                window.overrideUserInterfaceStyle = window.overrideUserInterfaceStyle == .dark ? .light : .dark
                return "day or night"
            case 94, 95:
                guard let open = Desk.opened.last else { return "no notebook is open" }
                if dice.chance(0.6) { open.undo() } else { open.redo() }
                return "undo or redo"
            case 96..<99:
                guard now !== window.rootViewController else { return "nothing lies on top" }
                now.dismiss(animated: dice.chance(0.5))
                return "put away what lies on top"
            default:
                end()
                await wait(0.3)
                begin()
                await wait(1)
                return "closed and opened"
            }
        }

        func shot(_ name: String) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }))
        }

        // MARK: The round

        var last: [String] = [], same = 0
        let light = Weight.now
        while CACurrentMediaTime() - begun < left - 12, number < most, wrong < 25 {
            number += 1
            _ = pulse.take()
            print("Z A \(number)")
            fflush(stdout)
            let what = await deed()
            eventEnds()
            await wait(dice.one([0, 0, 0.05, 0.1, 0.3, 0.8]))
            eventEnds()
            let told = pulse.take(), long = told.split(separator: " ").compactMap { Int($0) }.first ?? 0
            print("Z A \(number) \(what), \(long) ms")
            fflush(stdout)
            counts[String(what.prefix { !"“,".contains($0) }), default: 0] += 1
            longest.append((long, "\(number) \(what)"))
            check(long < 1500, "\(number): it stands still for \(long) ms after: \(what)")
            if let open = Desk.opened.last, let id = open.notebook, let book = store[id], !open.gone {
                check(open.count == book.pages.count, "\(number) \(what): \(open.count) pages on the screen, \(book.pages.count) kept")
                let keys = Set(book.pages.map(\.uuidString)), lost = Set((book.things ?? [:]).keys).union((book.pictures ?? [:]).keys).subtracting(keys)
                check(lost.isEmpty, "\(number) \(what): \(lost.count) pages that are gone still have something on them")
            }
            // Nothing new to see for a long time: somebody would close what is open.
            let here = seen(window).map(\.name)
            same = here == last ? same + 1 : 0
            last = here
            if same > 12 {
                say("\(number): always the same \(here.count) things to tap: \(here.prefix(6).map(tell).joined(separator: " "))")
                end()
                await wait(0.3)
                begin()
                await wait(1)
                same = 0
            }
            if number % 25 == 0 {
                // Left alone for a moment, nothing is held any more.
                await wait(2.6)
                check(!Upward.busy, "\(number): a swipe that never ends")
                if let open = Desk.opened.last, !open.gone, !open.reading { check(!open.writing, "\(number): the buttons stay away") }
                if store.notebooks.count < 5 { await fill() }
                if number % 100 == 0 { shot("ramble \(seed), after \(number)") }
            }
        }
        for (time, what) in longest.sorted(by: { $0.0 > $1.0 }).prefix(12) { say("\(time) ms: \(what)") }
        say("what was done: " + counts.sorted { $0.value > $1.value }.map { "\($0.key.trimmingCharacters(in: .whitespaces)) \($0.value)" }.joined(separator: ", "))
        say("pressed most: " + used.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(14).map { "\(tell($0.key)) \($0.value)" }.joined(separator: " ") + ", \(used.count) different ones")
        say("asked the network \(RambleNet.asked) times, \(Stage.now.map { "the AI \($0.heard.count) times, " } ?? "")\(light / 1_000_000) MB at the beginning, \(Weight.now / 1_000_000) MB at the end")
        end()
        await wait(0.5)
        NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: UIApplication.shared)
        await wait(3)
        say("\(Weight.now / 1_000_000) MB once all is closed and the memory was short, \(Desk.opened.count) notebooks are still open")
        say("led out of the app: " + Fence.turned.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        say("ramble \(seed): \(number) deeds in \(Int(CACurrentMediaTime() - begun)) s, \(store.notebooks.count) notebooks at the end, \(wrong) things wrong")
    }
}
