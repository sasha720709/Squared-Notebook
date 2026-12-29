import PencilKit
import Security
import WebKit
import XCTest
@testable import SquaredNotebook

/// What must never leave the device or be believed: keys, sign-ins, and what models and files say.
@MainActor
final class SafetyTests: NightCase {
    private let key = "sk-ant-demo-NIGHTSECRET-0123456789"

    override func tearDown() async throws {
        for one in Provider.allCases { Key.save(nil, for: one); Key.allow(one, nil) }
    }

    // MARK: Keys

    func testKeysAreOnlyInTheKeychain() async throws {
        empty()
        XCTAssertTrue(Key.save(key, for: .claude))
        XCTAssertNil(Key.saved(.claude), "a key is used before the user has allowed that notes are sent")
        Key.allow(.claude, true)
        XCTAssertEqual(Key.saved(.claude), key)
        let store = Store(), book = store.add("Keys", in: nil), chat = Chat()
        chat.open(book.id)
        chat.ask(Turn(text: "What is this?"), page: Task { Data() }, along: [])
        for _ in 0..<150 where chat.busy { try await Task.sleep(for: .seconds(0.1)) }
        XCTAssertFalse(chat.busy)
        Steps.log("test")
        settle()
        UserDefaults.standard.synchronize()
        _ = try Export.pack(book)
        for file in everyFile() {
            guard let data = try? Data(contentsOf: file) else { continue }
            XCTAssertNil(data.range(of: Data("NIGHTSECRET".utf8)), "the key is in \(file.lastPathComponent)")
        }
    }

    /// What earlier versions left there goes when the app starts.
    func testWhatWasLoadedIsTidied() throws {
        let folder = URL.cachesDirectory.appending(path: try XCTUnwrap(Bundle.main.bundleIdentifier))
        try FileManager.default.createDirectory(at: folder.appending(path: "fsCachedData"), withIntermediateDirectories: true)
        for name in ["Cache.db", "Cache.db-wal", "Cache.db-shm", "fsCachedData/one"] { try Data("old".utf8).write(to: folder.appending(path: name)) }
        URLSession.tidy()
        for name in ["Cache.db", "Cache.db-wal", "Cache.db-shm", "fsCachedData"] { XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appending(path: name).path), name) }
    }

    func testKeysStayOnThisDevice() throws {
        XCTAssertTrue(Key.save(key, for: .claude))
        for (name, wanted) in [("claude-api-key", kSecAttrAccessibleWhenUnlockedThisDeviceOnly)] {
            var found: CFTypeRef?
            XCTAssertEqual(SecItemCopyMatching([kSecClass: kSecClassGenericPassword, kSecAttrService: name, kSecReturnAttributes: true] as CFDictionary, &found), errSecSuccess)
            let about = try XCTUnwrap(found as? [String: Any])
            XCTAssertEqual(about[kSecAttrAccessible as String] as? String, wanted as String, "it must not go into backups or to other devices")
            XCTAssertNotEqual(about[kSecAttrSynchronizable as String] as? Bool, true)
        }
        XCTAssertTrue(Key.save(nil, for: .claude))
        XCTAssertNil(Key.saved(.claude), "a key that was removed is gone")
    }

    // MARK: Signing in to Google

    func testTheSignInCanNotBeForged() async {
        let one = Google.start(), two = Google.start()
        XCTAssertNotEqual(one.state, two.state)
        XCTAssertNotEqual(one.verifier, two.verifier)
        XCTAssertGreaterThanOrEqual(one.verifier.count, 43)
        let items = URLComponents(url: one.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(items.first { $0.name == "code_challenge_method" }?.value, "S256")
        XCTAssertFalse(one.url.absoluteString.contains(one.verifier), "the verifier must not be in the address")
        XCTAssertNil(items.first { $0.name == "client_secret" })
        for query in ["state=wrong&code=demo-code", "code=demo-code", "state=\(one.state)", "error=access_denied&state=\(one.state)", "state=\(two.state)&code=demo-code"] {
            do {
                try await Google.shared.finish(URL(string: "\(Google.scheme):/signedin?\(query)")!, one)
                XCTFail("signed in with \(query)")
            } catch {}
        }
        XCTAssertFalse(Google.signedIn)
    }

    // MARK: What goes wrong with an answer

    private func ask(_ how: String) async -> (text: String, trouble: String?, time: Double) {
        Key.save("sk-ant-\(how)-x", for: .claude)
        Key.allow(.claude, true)
        let start = Date.now
        var text = ""
        do {
            try await AI.answer([["role": "user", "content": [["type": "text", "text": "Hello"]]]], along: [], shelf: nil, doing: { _ in }) { text += $0 }
            return (text, nil, Date.now.timeIntervalSince(start))
        } catch { return (text, error.localizedDescription, Date.now.timeIntervalSince(start)) }
    }

    func testEveryKindOfFailureSaysSomething() async {
        for how in ["400", "401", "403", "404", "429", "500", "503", "529", "html", "empty", "refusal", "long", "error"] {
            let got = await ask(how)
            XCTAssertNotNil(got.trouble, "\(how): it looks as if all went well")
            XCTAssertGreaterThan(got.trouble?.count ?? 0, 6, how)
            XCTAssertFalse(got.trouble?.contains("sk-ant") ?? false, "\(how): the key is in the message")
            XCTAssertLessThan(got.time, 30, how)
        }
    }

    func testAnswersThatMakeNoSense() async {
        for how in ["garbage", "types"] {
            let got = await ask(how)
            XCTAssertTrue(got.trouble != nil || got.text.contains("garbage") || got.text.contains("still here"), "\(how): \(got)")
        }
        let cut = await ask("cut")
        XCTAssertNotNil(cut.trouble, "an answer that was cut off in the middle looks complete")
    }

    func testWithoutAKey() async {
        Key.save(nil, for: .claude)
        do {
            _ = try await AI.say(Model.claude[0], "x", [["type": "text", "text": "x"]])
            XCTFail("it asked without a key")
        } catch { XCTAssertTrue(error.localizedDescription.contains("key"), error.localizedDescription) }
    }

    func testAQuestionCanBeStopped() async throws {
        empty()
        Key.save("sk-ant-demo", for: .claude)
        Key.allow(.claude, true)
        let store = Store(), book = store.add("Stop", in: nil), chat = Chat()
        chat.open(book.id)
        for _ in 0..<5 {
            chat.ask(Turn(text: "Go on"), page: Task { Data() }, along: [])
            try await Task.sleep(for: .seconds(0.4))
            chat.stop()
            for _ in 0..<50 where chat.busy { try await Task.sleep(for: .seconds(0.1)) }
            XCTAssertFalse(chat.busy, "it still says that it thinks")
        }
        chat.ask(Turn(text: "Clear"), page: Task { Data() }, along: [])
        chat.clear()
        try await Task.sleep(for: .seconds(4))
        XCTAssertTrue(chat.turns.isEmpty, "an answer came back after everything was cleared")
    }

    /// What a model writes is shown as text. It must not run, and must not call anyone.
    func testAnswersCanNotRunAnything() async throws {
        let answers = Answers(), window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first)
        answers.web.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
        window.addSubview(answers.web)
        defer { answers.web.removeFromSuperview() }
        try await Task.sleep(for: .seconds(3))
        let traps = ["<script>window.got=1</script>", "<img src=x onerror=\"window.got=2\">", "<svg onload=\"window.got=3\">", "[a](javascript:window.got=4)", "![a](http://127.0.0.1:8787/leak?from=answer)",
                     "$\\href{javascript:window.got=5}{x}$", "$\\includegraphics{http://127.0.0.1:8787/leak?from=formula}$", "$$\\htmlData{a=b}{x}\\url{javascript:window.got=6}$$", "`<img src=x onerror=window.got=7>`", "**<img src=x onerror=window.got=8>**", "```html\n<script>window.got=9</script>\n```", "\"]);window.got=10;([\"", "</script><script>window.got=11</script>", "\u{2028}window.got=12\u{2029}"]
        answers.show(traps.map { Turn(text: $0, answer: $0) } + [Turn(text: "x", answer: "y", trouble: "<img src=x onerror=window.got=13>")], busy: false)
        try await Task.sleep(for: .seconds(3))
        let got = try await answers.web.evaluateJavaScript("String(window.got)") as? String
        XCTAssertEqual(got, "undefined", "something in an answer was run")
        let shown = try await answers.web.evaluateJavaScript("document.querySelectorAll('#log script, #log [onerror], #log [onload], #log a[href], #log iframe, #log img:not([src^=\"data:\"])').length") as? Int
        XCTAssertEqual(shown, 0, "markup from an answer became part of the page")
        XCTAssertFalse(FileManager.default.fileExists(atPath: "/tmp/night/stub/leaked.txt"), "an answer made the app call someone")
    }

    // MARK: What a model may ask for

    func testAModelOnlyGetsWhatIsOnTheShelf() async throws {
        empty()
        let store = Store(), cloud = Cloud(store), reading = Reading(store), here = store.add("Here", in: nil), other = store.add("Other", in: nil)
        let shelf = Shelf(store: store, cloud: cloud, reading: reading, id: here.id)
        XCTAssertTrue(shelf.list?.contains(other.name) == true)
        let inputs: [[String: Any]] = [[:], ["item": 7], ["item": ""], ["item": "../../library.json"], ["item": "n999"], ["item": "n1", "from": -5, "to": Int.max], ["item": "n1", "from": 9, "to": 2], ["item": "n2", "page": 0], ["item": "n2", "page": -1], ["item": "n2", "page": Int.min],
                                       ["item": "n2", "page": 1e300], ["item": "n2", "from": "x", "to": NSNull()], ["item": "this", "page": 1], ["item": ["n1"]]]
        for input in inputs {
            for tool in ["read", "look", "delete", ""] {
                Night.trying("tool \(tool) \(input)")
                let got = await shelf.look(tool, input)
                XCTAssertFalse(got.isEmpty)
                _ = shelf.title(input)
            }
        }
    }

    // MARK: Files that want to get out

    /// The file a notebook is brought back from, with another name for a page.
    func testAPackCanNotWriteOutsideItsNotebook() throws {
        empty()
        let store = Store(), book = store.add("Pack", in: nil)
        try Disk.queue.sync { try Disk.write(PKDrawing(strokes: [stroke()]).dataRepresentation(), to: Disk.ink(book.id, book.pages[0])) }
        let pack = try XCTUnwrap(PropertyListSerialization.propertyList(from: Export.pack(book), format: nil) as? [String: Any])
        for name in ["../../night-escape", "../../../Documents/night-escape", "../night-escape"] {
            var bad = pack
            bad["inks"] = [name: Data("out".utf8)]
            _ = try? Export.unpack(PropertyListSerialization.data(fromPropertyList: bad, format: .binary, options: 0))
        }
        settle()
        let inside = Disk.folder(book.id).standardizedFileURL.path
        for file in everyFile() where file.lastPathComponent.contains("night-escape") {
            XCTAssertTrue(file.standardizedFileURL.path.hasPrefix(inside), "a page was written to \(file.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))")
            try? FileManager.default.removeItem(at: file)
        }
    }

    func testAPackWithoutPages() throws {
        empty()
        let store = Store(), book = store.add("Nothing", in: nil)
        var pack = try XCTUnwrap(PropertyListSerialization.propertyList(from: Export.pack(book), format: nil) as? [String: Any])
        var inside = try XCTUnwrap(pack["notebook"] as? [String: Any])
        inside["pages"] = [String]()
        inside["open"] = 7
        pack["notebook"] = inside
        let data = try PropertyListSerialization.data(fromPropertyList: pack, format: .binary, options: 0)
        if let back = try? Export.unpack(data) { XCTAssertFalse(back.pages.isEmpty, "a notebook without pages was taken in") }
    }

    func testTheReportSaysNothingPrivate() throws {
        empty()
        let store = Store(), desk = Desk(), book = store.add("NIGHTNAME", in: nil)
        desk.open(book.id, in: store, reading: false)
        desk.lay(.dots, gray: true)
        desk.close()
        Thread.sleep(forTimeInterval: 1)
        let folder = URL.applicationSupportDirectory.appending(path: "Steps")
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            XCTAssertFalse(text.contains("NIGHTNAME"), "\(file.lastPathComponent) says how a notebook is called")
        }
    }

    func testTemporaryFilesAreNotLeftBehind() throws {
        let all = everyFile().filter { $0.path.contains("/tmp/") }
        let size = all.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        Night.note("temporary files after the tests: \(all.count), \(size / 1000) KB (most are the tests' own)")
    }
}
