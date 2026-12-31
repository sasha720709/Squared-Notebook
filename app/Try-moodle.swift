import CryptoKit
import PDFKit
import SwiftUI
import UIKit

/// A pretend Moodle: answers what the app asks, and notes who was asked with the sign-in.
final class Campus: URLProtocol {
    nonisolated(unsafe) static var token: String?
    nonisolated(unsafe) static var valid = true
    nonisolated(unsafe) static var asked: [String] = []
    nonisolated(unsafe) static var strangers: [String] = []
    static let root = "https://moodle.bgu.ac.il/moodle"
    /// Somebody in the third year: many courses, and what lecturers write comes with all of its formatting.
    static let heavy = CommandLine.arguments.contains("heavy")
    static let words = String(repeating: "<p dir=\"rtl\" style=\"text-align: right;\"><span style=\"font-size: 0.9375rem;\">יש להגיש את העבודה בזוגות עד יום חמישי &nbsp;(<strong>לא יתקבלו הגשות באיחור</strong>). See the <a href=\"https://moodle.bgu.ac.il/moodle/mod/page/view.php?id=1\">rules</a>.</span></p>\r\n", count: 10)

    override class func canInit(with request: URLRequest) -> Bool { CommandLine.arguments.contains("moodle") }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    static func pdf(_ words: String, _ pages: Int) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { context in
            for page in 1...pages {
                context.beginPage()
                ("\(words), page \(page)" as NSString).draw(at: CGPoint(x: 60, y: 60), withAttributes: [.font: UIFont.systemFont(ofSize: 22)])
            }
        }
    }

    private static func file(_ name: String, host: String = "moodle.bgu.ac.il") -> [String: Any] {
        ["type": "file", "filename": name, "fileurl": "https://\(host)/moodle/webservice/pluginfile.php/1/\(name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!)?forcedownload=1", "filesize": 34_000]
    }

    private static func crowd(_ start: Double) -> [[String: Any]] {
        var all: [[String: Any]] = []
        for id in 1...30 { all.append(["id": id, "fullname": "Course \(id)", "startdate": start, "enddate": 0]) }
        return all
    }

    private static func pile(_ now: Double) -> [String: Any] {
        var courses: [[String: Any]] = []
        for course in 1...30 {
            var tasks: [[String: Any]] = []
            let due = now + (course < 6 ? 2.0 : -20.0) * 86_400
            for one in 1...8 {
                let sheet = file("hw\(one).pdf")
                tasks.append(["id": course * 100 + one, "cmid": course * 1000 + one, "course": course, "name": "Homework \(one)", "duedate": due, "timemodified": now, "intro": words, "introattachments": [sheet]])
            }
            courses.append(["id": course, "assignments": tasks])
        }
        return ["courses": courses]
    }

    private static func answer(_ what: String, _ fields: [String: String]) -> Any {
        let now = Date.now.timeIntervalSince1970.rounded(), day = 86_400.0
        if heavy, what == "core_enrol_get_users_courses" { return crowd(now - 60 * day) }
        if heavy, what == "mod_assign_get_assignments" { return pile(now) }
        func task(_ id: Int, _ course: Int, _ name: String, due: Double, from: Double = 0, changed: Double = 0, words: String = "", _ files: [[String: Any]] = []) -> [String: Any] {
            ["id": id, "cmid": id + 100, "course": course, "name": name, "duedate": due, "allowsubmissionsfromdate": from, "timemodified": changed, "intro": words, "introattachments": files]
        }
        switch what {
        case "core_webservice_get_site_info": return ["userid": 7, "fullname": "Dana Levi"]
        case "core_enrol_get_users_courses":
            return [["id": 1, "fullname": "אלגוריתמים / Algorithms", "displayname": "אלגוריתמים / Algorithms", "startdate": now - 60 * day, "enddate": 0],
                    ["id": 2, "fullname": "Databases &amp; Queries", "startdate": now - 60 * day, "enddate": now + 40 * day],
                    ["id": 3, "fullname": "Old course", "startdate": now - 500 * day, "enddate": now - 300 * day]]
        case "mod_assign_get_assignments":
            guard fields["courseids[0]"] == "1", fields["courseids[2]"] == "3" else { return ["exception": "x", "errorcode": "invalidparameter", "message": "courses missing"] }
            return ["warnings": [], "courses": [
                ["id": 1, "assignments": [
                    task(11, 1, "Homework 5", due: now + 2 * day, [file("hw5.pdf"), file("graph.png"), file("starter.zip"), file("spy.pdf", host: "elsewhere.example")]),
                    task(12, 1, "Homework 4", due: now - 2 * day, [file("hw4.pdf")]),
                    task(13, 1, "Homework 6", due: now + 9 * day),
                    task(14, 1, "Handed in", due: now + 1 * day)]],
                ["id": 2, "assignments": [
                    task(21, 2, "תרגיל 3", due: now + 5 * day, words: "<p>כתבו שאילתה &lt;SQL&gt;<br>בזוגות.</p><style>p{}</style>"),
                    task(22, 2, "Without a date", due: 0, changed: now - 3 * day, words: "<p>Read.</p>"),
                    task(23, 2, "Without a date, old", due: 0, changed: now - 90 * day),
                    task(24, 2, "Broken", due: now + 20 * day, [file("gone.pdf")]),
                    task(25, 2, "Not yet", due: now + 20 * day, from: now + 10 * day)]],
                ["id": 3, "assignments": []]]]
        case "mod_assign_get_submission_status": return ["lastattempt": fields["assignid"] == "14" ? ["submission": ["status": "submitted"]] : ["submission": ["status": "new"]], "warnings": []] as [String: Any]
        case "core_course_get_contents":
            guard fields["courseid"] == "1" else { return [] }
            return [["id": 1, "name": "General", "modules": [["id": 501, "name": "Syllabus", "modname": "resource", "contents": [file("syllabus.pdf")]], ["id": 502, "name": "Zoom", "modname": "url", "contents": [["type": "url", "filename": "x", "fileurl": "https://zoom.us/1"]]]]],
                    ["id": 2, "name": "Homework", "modules": [["id": 113, "name": "Homework 6", "modname": "assign"], ["id": 503, "name": "Sheet 6", "modname": "resource", "contents": [file("sheet.pdf")]], ["id": 504, "name": "Sheet 7", "modname": "resource", "contents": [file("sheet7.pdf")]]]]]
        default: return ["exception": "x", "errorcode": "nofunction", "message": "There is no \(what)"]
        }
    }

    override func startLoading() {
        let url = request.url!, host = url.host() ?? ""
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var some = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&some, maxLength: 4096), count > 0 { body.append(contentsOf: some.prefix(count)) }
        }
        let text = String(decoding: body, as: UTF8.self), secret = "secret+/token"
        if host != "moodle.bgu.ac.il", url.absoluteString.contains("secret") || text.contains("secret") { Self.strangers.append(host) }
        var parts = URLComponents()
        parts.percentEncodedQuery = text.isEmpty ? url.query(percentEncoded: true) : text
        let fields = Dictionary((parts.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { $1 }
        var data = Data(), type = "application/json"
        func json(_ value: Any) { data = try! JSONSerialization.data(withJSONObject: value) }
        if url.path().hasSuffix("server.php") {
            Self.asked.append(fields["wsfunction"] ?? "?")
            json(Self.valid && fields["wstoken"] == secret ? Self.answer(fields["wsfunction"] ?? "", fields) : ["exception": "x", "errorcode": "invalidtoken", "message": "Invalid token"])
        } else if url.path().contains("pluginfile") {
            let name = url.lastPathComponent
            Self.asked.append(name)
            if fields["token"] != secret || name == "gone.pdf" { json(["error": "No file", "errorcode": "filenotfound"]) } else if name.hasSuffix("pdf") { (data, type) = (Self.pdf(name, name == "hw5.pdf" ? 3 : 1), "application/pdf") } else if name.hasSuffix("png") {
                (data, type) = (UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).pngData { UIColor.orange.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 300, height: 200)) }, "image/png")
            } else { (data, type) = (Data("zip".utf8), "application/zip") }
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": type])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// How long nothing else could happen, such as a line of the pen.
@MainActor private final class Still: NSObject {
    private(set) var gaps: [Double] = []
    private var last = 0.0, link: CADisplayLink?
    func start() { link = CADisplayLink(target: self, selector: #selector(step)); link?.add(to: .main, forMode: .common) }
    func stop() { link?.invalidate() }
    @objc private func step(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        if last > 0 { gaps.append((now - last) * 1000) }
        last = now
    }
    var longest: String { gaps.sorted(by: >).prefix(8).map { String(format: "%.0f", $0) }.joined(separator: ", ") }
}

extension Try {
    /// "moodle heavy": does the app stand still while it looks?
    private func heavily() async {
        Campus.token = "secret+/token"
        let moodle = Moodle.shared
        moodle.pretend()
        let one = ContinuousClock().measure { for _ in 1...20 { _ = Moodle.plain(Campus.words) } }
        say("plain: \(Campus.words.utf8.count) bytes take \(one / 20)")
        for turn in 1...4 {
            let still = Still(), from = CACurrentMediaTime()
            still.start()
            await wait(0.3)
            await moodle.look(now: true)
            let took = CACurrentMediaTime() - from - 0.3
            await wait(0.3)
            still.stop()
            say("HEAVY \(turn): \(moodle.open.count) open, trouble \(moodle.trouble ?? "none"), \(Int(took * 1000)) ms in all, longest stops \(still.longest) ms")
        }
        say("moodle heavy: \(wrong) things wrong")
    }

    func moodle() async {
        if Campus.heavy { return await heavily() }
        UserDefaults.standard.set(true, forKey: "welcomed")
        UserDefaults.standard.set(News.updates.count, forKey: "news")
        First.shared.done()
        high = true
        let cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store), moodle = Moodle.shared
        for folder in store.folders(in: nil) { store.delete(.folder(folder.id)) }
        for one in store.notebooks { store.delete(.notebook(one.id)) }
        for one in store.documents { store.delete(.document(one.id)) }
        func shot(_ name: String, _ all: some View, _ size: CGSize = CGSize(width: 840, height: 900), _ language: String = "en", dark: Bool = false) async {
            let right = language == "he"
            let host = UIHostingController(rootView: AnyView(all.environment(store).environment(cloud).environment(icloud).environment(reading).environment(Talk()).environment(Tabs())
                .environment(\.locale, Locale(identifier: language)).environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)))
            host.traitOverrides.layoutDirection = right ? .rightToLeft : .leftToRight
            host.traitOverrides.activeAppearance = .active
            host.traitOverrides.horizontalSizeClass = size.width < 600 ? .compact : .regular
            host.traitOverrides.userInterfaceStyle = dark ? .dark : .light
            addChild(host)
            host.view.frame = CGRect(origin: .zero, size: size)
            view.addSubview(host.view)
            host.didMove(toParent: self)
            await wait(1.2)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            shots.append((name, UIGraphicsImageRenderer(size: size, format: format).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: false) }))
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }

        // Signing in: the address, and what comes back.
        let way = Campus.root + "/auth/saml2/login.php?wants&idp=abc&passive=off"
        do {
            let start = try Moodle.start(Campus.root, Campus.root + "/admin/tool/mobile/launch.php", 1, [way])
            let items = URLComponents(url: start.url, resolvingAgainstBaseURL: false)?.queryItems ?? [], after = items.first { $0.name == "wantsurl" }?.value ?? ""
            say("start \(start.url.absoluteString.prefix(300))")
            check(items.contains { $0.name == "idp" && $0.value == "abc" } && items.contains { $0.name == "passive" } && items.filter { $0.name == "wants" }.count == 1, "the way to the university is broken")
            check(after.hasPrefix(Campus.root + "/admin/tool/mobile/launch.php?") && after.contains("passport=\(start.passport)") && after.contains("service=moodle_mobile_app") && after.contains("urlscheme=moodlemobile"), "it doesn't lead back: \(after)")
            let mine = Insecure.MD5.hash(data: Data((Campus.root + start.passport).utf8)).map { String(format: "%02x", $0) }.joined()
            func back(_ who: String, _ rest: String) -> URL { URL(string: "moodlemobile://token=" + Data((who + rest).utf8).base64EncodedString())! }
            for rest in [":::abcdef", ":::abcdef1:::private", ":::abcdef12:::p"] { check(Moodle.token(back(mine, rest), start)?.hasPrefix("abcdef") == true, "the sign-in isn't read: \(rest)") }
            check(Moodle.token(back("0123", ":::abcdef"), start) == nil && Moodle.token(URL(string: "moodlemobile://token=")!, start) == nil && Moodle.token(URL(string: "moodlemobile://x")!, start) == nil, "somebody else's sign-in is taken")
            check((try? Moodle.start(Campus.root, "https://elsewhere.example/launch.php", 2, [])) == nil, "it goes to another place")
            check((try? Moodle.start(Campus.root, nil, 1, [])) == nil, "it goes on without a way")
        } catch { check(false, "no start: \(error)") }
        await shot("settings, not signed in", NavigationStack { MoodlePage() }, CGSize(width: 600, height: 400))

        // What there is to do.
        Campus.token = "secret+/token"
        moodle.pretend()
        await moodle.look(now: true)
        say("homework: \(moodle.open.map(\.name)), trouble \(moodle.trouble ?? "none"), asked \(Campus.asked)")
        check(moodle.open.map(\.id) == [11, 21, 13, 24, 22], "not the right homework, or not in order")
        check(moodle.person == "Dana Levi" && moodle.course(2)?.name == "Databases & Queries", "names are wrong: \(moodle.course(2)?.name ?? "none")")
        guard let five = moodle.homework(11), let three = moodle.homework(21), let six = moodle.homework(13), let broken = moodle.homework(24), let undated = moodle.homework(22) else { return check(false, "homework is missing") }
        check(five.files.map(\.name) == ["hw5.pdf", "graph.png", "starter.zip"], "files: \(five.files.map(\.name))")
        check(three.words == "כתבו שאילתה <SQL>\nבזוגות.", "words: \(three.words)")
        let algorithms = store.addFolder("Algorithms", in: store.addFolder("Semester 3", in: nil).id)
        for name in ["Graphs", "Trees"] { let one = make(1, down: false); store.update(one) { ($0.name, $0.folder) = (name, algorithms.id) } }
        await shot("the main page", NavigationStack { FolderView(id: nil, path: .constant([])) })
        await shot("the main page, in Hebrew and dark", NavigationStack { FolderView(id: nil, path: .constant([])) }, CGSize(width: 840, height: 900), "he", dark: true)

        // A tap.
        do {
            let book = try await moodle.bring(five, five.files, store)
            check(store[book]?.pages.count == 4 && store[book]?.name == "Homework 5" && store[book]?.open == 0, "\(store[book]?.pages.count ?? 0) pages, open \(store[book]?.open ?? -1)")
            check(store.pathName(store[book]?.folder) == "Semester 3 › Algorithms", "it lies in \(store.pathName(store[book]?.folder))")
            check(store.documents(in: algorithms.id).map(\.name) == ["starter.zip"], "beside it: \(store.documents(in: algorithms.id).map(\.name))")
            check(!moodle.isNew(five) && moodle.notebook(five, store) == book, "it is still new")
            check(try await moodle.bring(five, five.files, store) == book && store.notebooks.count == 3, "a second tap makes a second one")
            // Moved elsewhere: the next one follows.
            let other = store.addFolder("Algo", in: nil)
            store.move(.notebook(book), to: other.id)
            let near = try await moodle.beside(six)
            check(near.all.map(\.name) == ["sheet.pdf", "sheet7.pdf"] && near.likely.map(\.name) == ["sheet.pdf"], "beside it lie \(near.all.map(\.name)), likely \(near.likely.map(\.name))")
            let next = try await moodle.bring(six, Array(near.likely), store)
            check(store[next]?.folder == other.id, "the next one doesn't follow into the folder")
            // Only words, in a course without a folder.
            let words = try await moodle.bring(three, [], store)
            check(store.pathName(store[words]?.folder) == "Databases & Queries" && store[words]?.pages.count == 1 && store[words]?.papers.count == 1, "words became \(store[words]?.pages.count ?? 0) pages in \(store.pathName(store[words]?.folder))")
            if let page = store[words]?.pages.first, let drawn = Papers.page(words, store[words]?.print(page)) { shots.append(("only words", Papers.image(drawn, CGSize(width: 420, height: 594)))) }
        } catch { check(false, "bringing it failed: \(error)") }
        let before = (store.notebooks.count, store.folders.count)
        do { _ = try await moodle.bring(broken, broken.files, store); check(false, "a file that isn't there came") } catch { say("not there: \(error.localizedDescription)") }
        check(before == (store.notebooks.count, store.folders.count) && moodle.bringing == nil, "something is left of it")

        // The AI.
        var done: [Deed] = []
        var shelf = Shelf(store: store, cloud: cloud, reading: reading, id: nil)
        shelf.did = { done.append($0) }
        let list = await shelf.act("courses", [:]) { _ in }
        say("courses: " + list.replacingOccurrences(of: "\n", with: " / "))
        check(list.contains("1: אלגוריתמים / Algorithms") && !list.contains("Old course") && list.contains("“Broken”") && !list.contains("secret"), "the list is wrong")
        let inside = await shelf.act("courses", ["course": 1]) { _ in }
        say("course 1: " + inside.replacingOccurrences(of: "\n", with: " / "))
        let tag = inside.components(separatedBy: "\n").first { $0.contains("syllabus.pdf") }.flatMap { $0.firstMatch(of: /\[(m\w+)\]/).map { String($0.1) } } ?? "?"
        let all = (store.notebooks.count, store.documents.count, store.folders.count)
        let came = await shelf.act("fetch", ["files": [tag], "name": "Syllabus"]) { _ in }
        say("fetch: \(came.replacingOccurrences(of: "\n", with: " / "))")
        check(store.notebooks.count == all.0 + 1 && store.notebooks.contains { $0.name == "Syllabus" && store.pathName($0.folder) == "Algo" }, "the syllabus isn't there")
        done.last?.back?()
        check(all == (store.notebooks.count, store.documents.count, store.folders.count), "it wasn't taken back")
        say("as a file, elsewhere: " + (await shelf.act("fetch", ["files": [tag], "as": "files", "folder": ["Exams", "Moed A"]]) { _ in }).replacingOccurrences(of: "\n", with: " / "))
        check(store.documents.contains { $0.name == "syllabus.pdf" && store.pathName($0.folder) == "Exams › Moed A" }, "the file isn't there")
        done.last?.back?()
        check(all == (store.notebooks.count, store.documents.count, store.folders.count), "the file wasn't taken back with its folders")
        for input in [["files": ["m00000000"]], ["homework": 999], [:], ["homework": 11], ["homework": 24]] as [[String: Any]] { say("fetch \(input): " + (await shelf.act("fetch", input) { _ in }).replacingOccurrences(of: "\n", with: " / ")) }

        // Hidden, and the sign-in that ends.
        moodle.hide(undated)
        check(!moodle.open.contains(undated) && moodle.hides, "it isn't hidden")
        await shot("settings, signed in", NavigationStack { MoodlePage() }, CGSize(width: 600, height: 400))
        Campus.valid = false
        await moodle.look(now: true)
        check(moodle.ended && moodle.signed && !moodle.open.isEmpty, "an ended sign-in isn't noticed")
        await shot("the sign-in has ended", NavigationStack { FolderView(id: nil, path: .constant([])) })
        check(Campus.strangers.isEmpty, "the sign-in went to \(Campus.strangers)")
        moodle.signOut()
        check(moodle.open.isEmpty && !moodle.signed && !Shelf.hands.contains { $0["name"] as? String == "courses" }, "something is left after signing out")
        // As it is for everybody else: nothing of it, and no gap where it would be.
        await shot("the main page, not signed in", NavigationStack { FolderView(id: nil, path: .constant([])) })
        say("moodle: \(wrong) things wrong")
    }
}
