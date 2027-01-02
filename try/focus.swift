import SwiftUI
import UIKit

private struct Bare: View {
    @State private var text = ""
    var body: some View { NavigationStack { VStack { TextField("Search", text: $text).textFieldStyle(.roundedBorder).padding(40); Spacer() } } }
}

/// A key of a real keyboard goes down and up: without one UIKit keeps its focus off.
private enum Keys {
    static let tab = 48, down = 125, letter = 45
    private typealias Make = @convention(c) (UnsafeRawPointer?, UInt16, Bool) -> UnsafeMutableRawPointer?
    private typealias Post = @convention(c) (pid_t, UnsafeMutableRawPointer) -> Void
    private static func find<T>(_ name: String, _ kind: T.Type) -> T? { dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: kind) } }
    static let here = find("CGEventCreateKeyboardEvent", Make.self) != nil && find("CGEventPostToPid", Post.self) != nil

    static func press(_ code: Int) {
        guard let make = find("CGEventCreateKeyboardEvent", Make.self), let post = find("CGEventPostToPid", Post.self) else { return }
        for down in [true, false] { if let event = make(nil, UInt16(code), down) { post(getpid(), event) } }
    }

    /// The same by the system's own script, which the test Macs allow.
    static func script(_ code: Int) {
        var pid = pid_t(), words: [UnsafeMutablePointer<CChar>?] = (["osascript", "-e", "tell application \"System Events\" to key code \(code)"] as [String]).map { strdup($0) } + [nil]
        let went = posix_spawn(&pid, "/usr/bin/osascript", nil, nil, &words, environ)
        if went != 0 { say("   no script: \(went)") }
    }
}

extension Try {
    /// Pages of the settings are opened and left again while a keyboard's focus is on: on the iPad UIKit itself closed the app there.
    func focus() async {
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), window = view.window!, words = CommandLine.arguments
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        func kit(_ one: some View) -> UIViewController { UIHostingController(rootView: one.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Talk())) }
        func every<T>(_ kind: T.Type, in one: UIView) -> [T] { ((one as? T).map { [$0] } ?? []) + one.subviews.flatMap { every(kind, in: $0) } }
        func stacks(_ one: UIViewController) -> [UINavigationController] { ((one as? UINavigationController).map { [$0] } ?? []) + one.children.flatMap(stacks) }
        if words.contains("fields") {
            // Every field that lies in a form takes the letters of a real keyboard.
            let folder = store.addFolder("Algorithms", in: nil).id, book = store.add("Waves", in: folder).id
            for (name, page) in [("the syllabus of a course", AnyView(CourseView(folder: folder))), ("typing it up", AnyView(CopyView(id: book))), ("the key", AnyView(NavigationStack { AISettings() })), ("the university", AnyView(NavigationStack { MoodlePage() }))] {
                let host = kit(page)
                window.rootViewController = host
                window.makeKeyAndVisible()
                await wait(1.5)
                let fields: [UIView & UITextInput] = every(UITextField.self, in: host.view).filter { !$0.isHidden } + every(UITextView.self, in: host.view).filter { $0.isEditable }
                check(!fields.isEmpty, name + ": no field")
                for field in fields {
                    let took = (field as UIView).becomeFirstResponder()
                    await wait(0.3)
                    for _ in 0..<3 { Keys.press(Keys.letter); await wait(0.12) }
                    await wait(0.2)
                    let text = (field as? UITextField)?.text ?? (field as? UITextView)?.text ?? ""
                    check(took && text.contains("nnn"), "\(name): a field doesn't take letters: \(took) “\(text)”")
                    say("\(name): \(type(of: field)) holds \(text.count) letters")
                }
            }
            say("focus: \(wrong) things wrong")
            window.rootViewController = self
            return
        }
        let home = words.contains("bare") ? kit(Bare()) : kit(LibraryView())
        window.rootViewController = home
        window.makeKeyAndVisible()
        await wait(2)
        let system = UIFocusSystem.focusSystem(for: window)
        say("a focus system: \(system != nil), key window \(window.isKeyWindow), app \(UIApplication.shared.applicationState.rawValue), scene \(window.windowScene?.activationState.rawValue ?? -9)")
        func now(_ name: String) { say("   \(name): the focus is on \(system?.focusedItem.map { String(describing: type(of: $0)) } ?? "nothing")") }
        say("   keys can be made: \(Keys.here)")
        let scripted = words.contains("scripted")
        func press(_ code: Int) async { if scripted { Keys.script(code); await wait(0.9) } else { Keys.press(code); await wait(0.35) } }
        // Your AI, Handwriting, Your notebooks, Moodle, Move from GoodNotes.
        let rows = [IndexPath(item: 0, section: 1), IndexPath(item: 1, section: 1), IndexPath(item: 0, section: 2), IndexPath(item: 0, section: 3), IndexPath(item: 0, section: 5)]
        let rounds = words.compactMap { Int($0) }.first ?? 10
        var went = 0
        for n in 0..<rounds {
            if !words.contains("untyped") {
                guard let field = every(UITextField.self, in: home.view).first else { say("nowhere to type"); break }
                let took = field.becomeFirstResponder()
                await press(Keys.letter)
                if n < 3 { say("   takes letters: \(took) “\(field.text ?? "")”"); now("typing") }
                field.text = ""
                field.sendActions(for: .editingChanged)
                field.resignFirstResponder()
                await wait(0.3)
                if n < 3 { now("typed") }
            }
            let sheet = kit(SettingsView())
            home.present(sheet, animated: true)
            await wait(1)
            guard let stack = stacks(sheet).first, let list = every(UICollectionView.self, in: sheet.view).first else { say("no list in the settings"); break }
            func ask(_ one: UICollectionView) {
                guard words.contains("asked") else { return }
                let cell = one.indexPathsForVisibleItems.sorted().dropFirst(1).first.flatMap { one.cellForItem(at: $0) }
                for to in [one, cell].compactMap({ $0 as UIFocusEnvironment? }) { system?.requestFocusUpdate(to: to); system?.updateFocusIfNeeded() }
            }
            ask(list)
            if words.contains("keys") { await press(Keys.tab); if n < 3 { now("after Tab") }; await press(Keys.down); if n < 3 { now("after the arrow") } }
            if n < 3 { now("settings, \(list.numberOfSections) sections, may have the focus \(list.allowsFocus)") }
            for _ in 0..<2 {
                let row = rows[n % rows.count]
                list.delegate?.collectionView?(list, didSelectItemAt: row)
                await wait(0.3)
                if stack.viewControllers.count == 1 { list.delegate?.collectionView?(list, performPrimaryActionForItemAt: row) }
                await wait(0.9)
                let deep = stack.viewControllers.count
                if n < 3 { now("in the page “\(stack.topViewController?.navigationItem.title ?? stack.topViewController?.title ?? "?")”, \(deep) deep") }
                if deep > 1 { went += 1; if let inner = every(UICollectionView.self, in: stack.topViewController!.view).first { ask(inner); await wait(0.1); if n < 3 { now("asked in it") } } }
                stack.popViewController(animated: true)
                await wait(1.1)
                if n < 3 { now("back") }
            }
            sheet.dismiss(animated: true)
            await wait(0.7)
        }
        say("focus: \(went) times into a page and back, the app is still there")
        window.rootViewController = self
    }
}
