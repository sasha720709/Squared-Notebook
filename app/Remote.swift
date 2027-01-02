import QuickLook
import SwiftUI

/// Claude from outside: in its own app or in the browser it sees the open page and does things here. It can't reach
/// this device by itself, so both meet in a small cloud of ours (the folder `cloud`). While the app is on the screen it
/// keeps a line to there and answers at once; when it is left, it sends the open page along, for a "check" in Claude,
/// and the list of what is here. What Claude is asked for meanwhile waits there, and is done as soon as the app is back.
/// Who also keeps their notebooks in our cloud lets Claude read all of them there: see Vault.swift.
/// An iPhone does the same, except for what needs a pen. In one account Claude asks the device that was used last.
@MainActor @Observable
final class Remote {
    static let shared = Remote()
    /// Where that cloud is. Without one, nothing of this can be seen or switched on.
    static let home = URL(string: Calls.on ? "https://nowhere.invalid" : "http://localhost:8787")

    var on = UserDefaults.standard.bool(forKey: "remote")
    /// Claude is connected. The cloud says so.
    var linked = UserDefaults.standard.bool(forKey: "remote.linked") { didSet { UserDefaults.standard.set(linked, forKey: "remote.linked") } }
    /// What has to be typed in when it is connected.
    private(set) var code: String?
    /// There is no code, or it isn't good any more.
    var stale: Bool { code == nil || until < .now }
    private(set) var trouble: String?
    /// What Claude wants to show the user.
    var goal: Goal?
    /// What Claude did here and the user hasn't been told yet, with the way back.
    var deeds: [Deed] = []

    @ObservationIgnored private var store: Store!
    @ObservationIgnored private var cloud: Cloud!
    @ObservationIgnored private var reading: Reading!
    @ObservationIgnored private var until = Date.distantPast
    @ObservationIgnored private var asking = false
    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private var line: URLSessionWebSocketTask?
    /// What came in already. After a bad connection something may come twice.
    @ObservationIgnored private var seen: Set<String> = []
    /// How far the clock of this device is ahead of the cloud's, in milliseconds.
    @ObservationIgnored private var ahead: Double?
    /// One after the other.
    @ObservationIgnored private var last: Task<Void, Never>?
    /// When it was last made sure that what other devices did is here too.
    @ObservationIgnored private var met = Date.distantPast
    /// Something that Claude asked for waits for that.
    @ObservationIgnored private var meeting = false
    /// When the cloud was last told that this device is being used.
    @ObservationIgnored private var touched = Date.distantPast
    /// It was switched off, and the cloud hasn't heard of it yet.
    @ObservationIgnored private var leaving: Bool {
        get { UserDefaults.standard.bool(forKey: "remote.leaving") }
        set { UserDefaults.standard.set(newValue, forKey: "remote.leaving") }
    }

    private static let secret = Secret(name: "remote", whenLocked: true)

    func begin(_ store: Store, _ cloud: Cloud, _ reading: Reading) {
        (self.store, self.cloud, self.reading) = (store, cloud, reading)
    }

    // MARK: On and off

    func turn(_ on: Bool) {
        guard on != self.on, Self.home != nil else { return }
        self.on = on
        UserDefaults.standard.set(on, forKey: "remote")
        (code, trouble) = (nil, nil)
        if on {
            // Whatever the cloud still has belongs to the old secret.
            if Account.shared.pass == nil, Self.secret.saved == nil || leaving {
                let old = leaving ? Self.secret.saved : nil
                var bytes = [UInt8](repeating: 0, count: 32)
                guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return }
                Self.secret.save(Data(bytes).base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: ""))
                leaving = false
                if let old { Task { _ = try? await ask("/app", "DELETE", secret: old) } }
            }
            leaving = false
            arrive()
        } else {
            hangUp()
            (linked, leaving) = (false, true)
            Task { await forget() }
        }
    }

    /// Everything that is there for Claude goes away, and Claude can't do anything any more.
    private func forget() async {
        guard leaving, (try? await ask("/app", "DELETE")) != nil, leaving else { return }
        leaving = false
        Self.secret.save(nil)
    }

    /// From now on this device belongs to an account, or to none any more. In an account, other devices may go on using
    /// what is connected.
    func moved(out: Bool = false) {
        hangUp()
        Self.secret.save(nil)
        code = nil
        if out {
            leaving = false
            rest()
        } else if UIApplication.shared.applicationState != .background { arrive() }
    }

    /// It is off, but nobody has said so. If Claude is connected to the account that somebody signs in to here, it goes on again.
    private func rest() {
        (on, linked) = (false, false)
        UserDefaults.standard.removeObject(forKey: "remote")
    }

    /// Installed again, or another device of the same account: Claude is connected already, and nobody has to switch it on
    /// here too.
    private func join() async {
        func may() -> Bool { !on && !leaving && Account.shared.pass != nil && UserDefaults.standard.object(forKey: "remote") == nil }
        guard may(), let there = try? await ask("/app/state", "GET")["linked"] as? Bool, there, may() else { return }
        turn(true)
    }

    /// A new one each time: it is good for ten minutes, and once. The cloud knows only the one that it made last, so
    /// never two questions at once.
    func newCode() async {
        guard !asking else { return }
        asking = true
        defer { asking = false }
        while on {
            let secret = pass
            var new: String?, trouble: String?
            do {
                do { new = try await ask("/app/code", "POST", secret: secret)["code"] as? String } catch let refused as Refused where refused.status == 402 {
                    // Paid a moment ago, and the cloud hasn't heard of it yet.
                    try await Vault.shared.bring()
                    new = try await ask("/app/code", "POST", secret: secret)["code"] as? String
                }
                if new?.count != 8 { throw Trouble(text: "This didn’t work. Try again.") }
            } catch { (new, trouble) = (nil, error.localizedDescription) }
            // Who switched it off and on again meanwhile has another secret, and this code is for the old one.
            guard secret == pass else { continue }
            (until, code, self.trouble) = (.now + 570, new.map { $0.prefix(4) + "-" + $0.suffix(4) }, trouble)
            return
        }
    }

    /// Opens Claude where the connector is added, filled in already.
    static var claude: URL? {
        guard let home else { return nil }
        var way = URLComponents(string: "https://claude.ai/customize/connectors")
        way?.queryItems = [.init(name: "modal", value: "add-custom-connector"), .init(name: "connectorName", value: "Open Write"), .init(name: "connectorUrl", value: home.appending(path: "mcp").absoluteString)]
        return way?.url
    }

    // MARK: The line

    /// By this the cloud knows who asks: the account, or without one only this device.
    private var pass: String? { Account.shared.pass?.token ?? Self.secret.saved }

    private func request(_ path: String, _ method: String, secret: String? = nil) throws -> URLRequest {
        guard let place = Self.home.flatMap({ URL(string: $0.absoluteString + path) }) else { throw Trouble(text: "This didn’t work. Try again.") }
        var request = URLRequest(url: place, timeoutInterval: 20)
        request.httpMethod = method
        if let secret = secret ?? pass { request.setValue("Bearer " + secret, forHTTPHeaderField: "Authorization") }
        // Only whoever can subscribe here is asked for a subscription.
        request.setValue(Subscription.sold ? "1" : "0", forHTTPHeaderField: "X-Sells")
        return request
    }

    /// The same way as a line that stays open.
    private func call() throws -> URLRequest {
        var request = try request("/app/socket" + (Phone.here ? "?phone" : ""), "GET")
        request.url = request.url.flatMap { URL(string: $0.absoluteString.replacingOccurrences(of: "https:", with: "wss:").replacingOccurrences(of: "http:", with: "ws:")) }
        return request
    }

    /// The cloud said no.
    struct Refused: LocalizedError {
        let status: Int
        var said = Data()
        var errorDescription: String? { String(localized: "This didn’t work. Try again.") }
    }

    @discardableResult func ask(_ path: String, _ method: String, _ body: [String: Any]? = nil, secret: String? = nil) async throws -> [String: Any] {
        if Calls.on { return try await Calls.answer(path, method) }
        var request = try request(path, method, secret: secret)
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if (request.httpBody?.count ?? 0) > 200_000 { request.timeoutInterval = 60 }
        }
        // Not in one line: "try?" would keep quiet about it when the cloud says no.
        let data = try await done(request)
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    /// A piece of a notebook. What is `large` waits for a connection that costs nothing.
    func send(_ path: String, _ piece: Data, large: Bool) async throws {
        var request = try request(path, "PUT")
        request.httpBody = piece
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        // Even over a slow line, 16 MB have to get through.
        request.timeoutInterval = 60
        if large { (request.allowsExpensiveNetworkAccess, request.allowsConstrainedNetworkAccess) = (false, false) }
        _ = try await done(request)
    }

    func fetch(_ path: String, _ part: Range<Int>? = nil) async throws -> Data {
        var request = try request(path, "GET")
        request.timeoutInterval = 60
        if let part { request.setValue("bytes=\(part.lowerBound)-\(part.upperBound - 1)", forHTTPHeaderField: "Range") }
        return try await done(request)
    }

    private func done(_ request: URLRequest) async throws -> Data {
        try Net.before(request)
        let (data, answer) = try await URLSession.own.data(for: request), status = (answer as? HTTPURLResponse)?.statusCode ?? 0
        try Net.after(request, data)
        guard (200..<300).contains(status) else { throw Refused(status: status, said: data) }
        return data
    }

    /// The app is on the screen.
    func arrive() {
        guard Self.home != nil else { return }
        guard on else {
            Task { if leaving { await forget() } else { await join() } }
            return
        }
        // On a new device the settings came along, but not the secret: nothing is connected there.
        guard pass != nil else { return rest() }
        guard run == nil else { return }
        met = .distantPast
        run = Task { [weak self] in
            var pause = 1.0
            while !Task.isCancelled, let self, let request = try? self.call() {
                let line = URLSession.own.webSocketTask(with: request)
                self.line = line
                line.resume()
                // Without a word for a while the line is cut.
                let beat = Task { while (try? await Task.sleep(for: .seconds(25))) != nil { try? await line.send(.string("ping")) } }
                while let message = try? await line.receive() {
                    pause = 1
                    if case .string(let text) = message { self.hear(text, line) }
                }
                let end = line.closeCode.rawValue
                beat.cancel()
                line.cancel()
                // Another device was opened after this one: it is that one's turn, until this one is opened again.
                guard !Task.isCancelled, end != 4000 else { break }
                try? await Task.sleep(for: .seconds(pause))
                pause = min(pause * 2, 60)
            }
            if !Task.isCancelled { self?.run = nil }
        }
    }

    /// Something is being written or read here. If the app is open on two devices, Claude looks at the one that was used last.
    func used() {
        guard on, Self.home != nil else { return }
        // The cloud from before knew only one line, and another device has taken it.
        guard run != nil else { return UIApplication.shared.applicationState == .active ? arrive() : () }
        guard touched < .now - 20, let line else { return }
        touched = .now
        Task { try? await line.send(.string("here")) }
    }

    func hangUp() {
        run?.cancel()
        line?.cancel(with: .goingAway, reason: nil)
        (run, line) = (nil, nil)
    }

    /// The app is left: the open page and the list of what is here go along, and iOS gives half a minute for it.
    func leave() {
        guard on, Self.home != nil, run != nil else { return }
        // Or it is just being connected, and the first "check" comes right after that.
        guard linked || !stale else { return hangUp() }
        var ticket = UIBackgroundTaskIdentifier.invalid
        func done() {
            guard ticket != .invalid else { return }
            UIApplication.shared.endBackgroundTask(ticket)
            ticket = .invalid
        }
        ticket = UIApplication.shared.beginBackgroundTask { done() }
        let ours = run
        Task {
            // A look at the files on the iPhone doesn't replace the page that was left on the iPad.
            let apart = Phone.here && Desk.opened.isEmpty
            var page = apart ? ["said": ""] : await see()
            if let shot = (page["shots"] as? [[String: Any]])?.first { page["shot"] = shot }
            page["shots"] = nil
            if !Phone.here { page["setup"] = Tailor.story(open: nil) }
            // Who has the notebooks there has the list there too.
            if !Vault.shared.on { page["library"] = Shelf(store: store, cloud: cloud, reading: reading, id: nil, lasting: true).list ?? "" }
            if !apart || !Vault.shared.on { _ = try? await ask("/app/page", "PUT", page) }
            // It may be back on the screen by now.
            if run == ours, (Calls.away || UIApplication.shared.applicationState == .background) { hangUp() }
            done()
        }
    }

    // MARK: What Claude asks for

    /// Until everything is done that has come in so far. Returns what the clock of the cloud said before that.
    func quiet() async -> Double? {
        guard line != nil, let ahead, !meeting else { return nil }
        let now = Date.now.timeIntervalSince1970 * 1000 - ahead
        await last?.value
        return now
    }

    /// Claude may speak of something that was made or moved on another device. That has to be here first, or it can't be
    /// found. By itself it comes at once when the app is opened, and every few minutes after that.
    private func meet(_ tool: String, _ input: [String: Any], looks: Bool) async {
        guard Vault.shared.on, !["see", "point", "page", "setup", "customize"].contains(tool), met < .now - 15 else { return }
        if met != .distantPast, !["library", "find"].contains(tool) {
            let all = [input] + ["changes", "items"].flatMap { input[$0] as? [[String: Any]] ?? [] }, shelf = Shelf(store: store, cloud: cloud, reading: reading, id: Desk.opened.last?.notebook, lasting: true)
            guard all.contains(where: { $0["item"] != nil && shelf.item($0["item"]) == nil }) else { return }
        }
        // The round doesn't wait for what is waiting for it. Then it doesn't tell the cloud that everything is done, and one more has to follow.
        if !looks { meeting = true }
        await Vault.shared.round(within: looks ? 10 : 60)
        met = .now
        guard !looks else { return }
        meeting = false
        Vault.shared.later()
    }

    private func hear(_ text: String, _ line: URLSessionWebSocketTask) {
        guard let message = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else { return }
        if let now = message["linked"] as? Bool {
            // The first word on a line only says how things are. Any other means that a code was taken just now.
            if now, !linked || message["now"] == nil { code = nil }
            linked = now
            if now != Vault.shared.linked {
                Vault.shared.linked = now
                // Now it needs pictures of the pages too.
                if now { Vault.shared.later() }
            }
        }
        if let now = (message["now"] as? NSNumber)?.doubleValue { ahead = Date.now.timeIntervalSince1970 * 1000 - now }
        guard let id = message["id"] as? String, let tool = message["tool"] as? String else { return }
        // What can't wait isn't done later either, when the device was asleep.
        if let until = (message["until"] as? NSNumber)?.doubleValue, Date.now.timeIntervalSince1970 * 1000 - (ahead ?? 0) > until { return }
        Task { try? await line.send(.string("got:" + id)) }
        guard seen.insert(id).inserted else { return }
        let input = message["input"] as? [String: Any] ?? [:], before = last
        let sight = message["sight"].flatMap { try? JSONSerialization.data(withJSONObject: $0, options: .fragmentsAllowed) }.flatMap { try? JSONDecoder().decode(Sight.self, from: $0) }
        let looks = ["see", "library", "find", "read", "look"].contains(tool), work = Task {
            // What only looks doesn't wait for a notebook that is being typed up.
            if !looks { await before?.value }
            await meet(tool, input, looks: looks)
            var answer = await act(tool, input, sight)
            answer["id"] = id
            for pause in [1.0, 4, 0] {
                if (try? await ask("/app/answer", "POST", answer)) != nil { break }
                if pause > 0 { try? await Task.sleep(for: .seconds(pause)) }
            }
        }
        if !looks { last = work }
    }

    private func act(_ tool: String, _ input: [String: Any], _ sight: Sight?) async -> [String: Any] {
        var shelf = Shelf(store: store, cloud: cloud, reading: reading, id: Desk.opened.last?.notebook, lasting: true)
        shelf.sight = sight
        shelf.goes = { [weak self] in self?.goal = $0 }
        // Marks are seen on the page, and are put away there.
        shelf.did = { [weak self] in if $0.sign != "scope" { self?.deeds.append($0) } }
        switch tool {
        case "see": return await see()
        case "library": return ["said": shelf.list ?? "There is nothing in the app yet."]
        case "read", "look":
            if tool == "look", case .notebook(let id)? = shelf.item(input["item"]), let book = store[id], let page = (input["page"] as? NSNumber)?.intValue, book.pages.indices.contains(page - 1) {
                for desk in Desk.opened where desk.notebook == id { desk.flush() }
                return await show(store[id] ?? book, book.pages[page - 1], "Page \(page) of “\(book.name)”.")
            }
            var said: [String] = [], shots: [[String: Any]] = []
            for part in await shelf.look(tool, input) {
                if let text = part["text"] as? String { said.append(text) }
                if let picture = (part["source"] as? [String: Any])?["data"] as? String, let image = Data(base64Encoded: picture).flatMap(UIImage.init) {
                    let small = await Studio.ask { Self.fit(image) }
                    shots.append(["name": Self.name, "picture": small.data.base64EncodedString()])
                }
            }
            return ["said": said.isEmpty ? "This is the page." : said.joined(separator: "\n"), "shots": shots]
        case "trash": return ["said": trash(input, shelf)]
        default: return ["said": Shelf.does(tool) ? await shelf.act(tool, input) { _ in } : "This version of the app can't do that. The user has to update it."]
        }
    }

    /// Only what can be put back.
    private func trash(_ input: [String: Any], _ shelf: Shelf) -> String {
        let all = input["items"] as? [[String: Any]] ?? []
        guard !all.isEmpty else { return "Say what to delete." }
        return all.map { one in
            let title = one["title"] as? String ?? ""
            guard let item = shelf.item(one["item"]), Organizer.named(item, title, store) else { return "“\(title)”: not done, there is nothing with this tag and this name." }
            if let gone = withAnimation(.glide, { store.delete(item) }) {
                deeds.append(Deed(sign: "trash", text: String(localized: "“\(gone.name)” deleted")) { [store] in store?.takeBack(gone) })
            }
            if case .folder = item { return "“\(title)”: in the trash, with everything in it. Its notebooks and documents can be put back for 30 days, in Settings under Trash." }
            return "“\(title)”: in the trash. It can be put back for 30 days, in Settings under Trash."
        }.joined(separator: "\n")
    }

    /// What was set up differently, for who has a notebook open.
    var setUps: Int { deeds.count { $0.names != nil } }
    func setUp() -> Deed? {
        let done = deeds.filter { $0.names != nil }
        guard let first = done.first else { return nil }
        deeds.removeAll { $0.names != nil }
        return done.dropFirst().reduce(first) { $0.with($1) }
    }

    /// What to tell the user on the home screen, once nothing more is going on.
    func told() -> (text: String, undo: () -> Void)? {
        let done = deeds
        deeds = []
        guard let first = done.first else { return nil }
        // The last one first, or a folder is taken away before what was moved into it.
        return (done.count == 1 ? first.text : String(localized: "Claude made \(done.count) changes"), { for deed in done.reversed() { deed.back?() } })
    }

    // MARK: Pages as Claude sees them

    /// The page that is open, or the one that was open last.
    private func see() async -> [String: Any] {
        let desk = Desk.opened.last
        desk?.flush()
        guard let book = desk.flatMap({ $0.notebook }).flatMap({ store[$0] }) ?? store.recent.first(where: { $0.seen != nil }) else { return ["said": "No notebook was opened yet. Ask the user to open one."] }
        let index = min(max(desk?.at ?? book.open, 0), book.pages.count - 1), page = book.pages[index]
        let shelf = Shelf(store: store, cloud: cloud, reading: reading, id: book.id, lasting: true)
        var said = book.isBoard ? "The whiteboard “\(book.name)”" : book.isCanvas ? "The canvas “\(book.name)”" : "Page \(index + 1) of \(book.pages.count) of the notebook “\(book.name)”"
        let path = store.pathName(book.folder)
        if !path.isEmpty { said += ", in “\(path)”" }
        said += desk == nil ? ". No notebook is open now: this is the page that was open last." : Phone.here ? ". The user has it open on the iPhone, where pages are only read." : ". The user has it open."
        said += " The tag of the notebook is \(shelf.tags.tag(.notebook(book.id)))."
        if let text = reading.texts[book.id]?[page.uuidString]?.text, !text.isEmpty {
            said += "\nThis was read from the page automatically, and perhaps before the last lines were written. Where it and the picture disagree, trust the picture:\n" + text.prefix(12_000)
        }
        return await show(book, page, said)
    }

    /// With the picture comes how places in it are counted.
    private func show(_ book: Notebook, _ page: UUID, _ said: String) async -> [String: Any] {
        let (picture, sight) = await Studio.ask {
            let area = book.area(page), small = Self.fit(Export.picture(book, page, scale: Sight.scale(area)))
            return (small.data, Sight(page: page, area: area, size: small.size))
        }
        var shot: [String: Any] = ["name": Self.name, "picture": picture.base64EncodedString()]
        if let data = try? JSONEncoder().encode(sight) { shot["sight"] = try? JSONSerialization.jsonObject(with: data) }
        let more = book.comments(page)
        return ["said": said + (more.isEmpty ? "" : "\n" + more) + "\nThe picture is \(sight.words) pixels large.", "shots": [shot]]
    }

    private static var name: String { "p" + UUID().uuidString.prefix(6).lowercased() }

    /// Claude's app takes about 150,000 letters as an answer, pictures included: it is made smaller until it fits.
    nonisolated static func fit(_ image: UIImage) -> (data: Data, size: CGSize) {
        let whole = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        // Things from elsewhere may be larger than any page.
        let most = min(1, 2300 / max(whole.width, whole.height, 1))
        var best = (data: Data(), size: whole)
        for (part, quality) in [(1.0, 0.7), (1, 0.5), (0.85, 0.5), (0.7, 0.45), (0.55, 0.4), (0.4, 0.35)] {
            let size = CGSize(width: max((whole.width * most * part).rounded(), 1), height: max((whole.height * most * part).rounded(), 1)), format = UIGraphicsImageRendererFormat()
            (format.scale, format.opaque) = (1, true)
            best = (UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: quality) { context in
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                image.draw(in: CGRect(origin: .zero, size: size))
            }, size)
            if best.data.count < 96_000 { break }
        }
        return best
    }
}

/// Goes where Claude was asked to go.
struct Called: ViewModifier {
    @Binding var path: [Route]
    @Environment(Store.self) private var store
    @Environment(Cloud.self) private var cloud
    @Environment(\.scenePhase) private var phase
    @State private var paper: Paper?
    @State private var other: URL?

    private struct Paper: Identifiable {
        let url: URL
        var id: URL { url }
    }

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $paper) { DocumentView(url: $0.url) }
            .quickLookPreview($other)
            .onChange(of: Remote.shared.goal) {
                // With two windows, the first one takes it.
                guard phase == .active, let goal = Remote.shared.goal else { return }
                Remote.shared.goal = nil
                follow(goal)
            }
            .task(id: news) {
                // Several things often come right after each other: they are told together, and taken back together.
                guard news > 0, (try? await Task.sleep(for: .seconds(1.5))) != nil, let (text, undo) = Remote.shared.told() else { return }
                Home.shared.say(plain: text, undo: undo)
            }
    }

    /// How much there is to tell. Inside a notebook it waits until the user is back on the home screen.
    private var news: Int { phase != .active || inside ? 0 : Remote.shared.deeds.count }
    private var inside: Bool { if case .notebook? = path.last { true } else { false } }

    private func follow(_ goal: Goal) {
        switch goal {
        case .folder(let folder): path = Route.to(folder, in: store)
        case .notebook(let book, let page):
            guard let there = store[book] else { return }
            let page = page.map { min($0, there.pages.count - 1) }
            if let desk = Desk.opened.last(where: { $0.notebook == book }) {
                if let page { desk.go(to: page) }
                return
            }
            if let page { store.update(book, quietly: true) { $0.open = page } }
            path = Route.to(there.folder, in: store) + [.notebook(book)]
        case .document(let document):
            guard let file = store.document(document).flatMap({ try? cloud.file($0) }) else { return }
            if file.pathExtension.lowercased() == "pdf" { paper = Paper(url: file) } else { other = file }
        }
    }
}

// MARK: Settings

struct RemoteSettings: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var copied = false
    @State private var more = false
    /// Connecting is for subscribers. Who is connected already stays so.
    @State private var offering = false
    private var remote: Remote { .shared }
    private var connecting: Bool { remote.on && (!remote.linked || more) }

    var body: some View {
        Sheeted {
            Section {
                Label("Manages your files", systemImage: "folder")
                Label("Writes down what you want", systemImage: "square.and.pencil")
                if Phone.here { Label("Finds and reads your pages", systemImage: "text.magnifyingglass") } else { Label("Checks what you write", systemImage: "checkmark.circle") }
            }
            Section {
                Toggle("Claude can use Open Write", isOn: Binding(get: { remote.on }, set: { if $0, Subscription.shared.asks || Subscription.shared.waits { offering = true } else { remote.turn($0) } }))
                if remote.on, remote.linked { LabeledContent("Claude") { Text("Connected") } }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    // Apple wants it said before it happens: the switch is the permission.
                    Text("What Claude looks at goes through our server to Anthropic.")
                    // Without an account every device is somebody else to Claude.
                    if Account.shared.pass == nil { Text("For iPad and iPhone together, use the Open Write cloud on both.") }
                }
            }
            if connecting { connect } else if remote.on { Section { Button("Connect another Claude account") { more = true; fresh() } } }
        }
        .navigationTitle("Connect to Claude").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $offering) { if !Subscription.shared.asks, Account.shared.pass != nil || !Subscription.sold { remote.turn(true) } } content: { SubscriptionPage() }
        .onChange(of: remote.linked && remote.code == nil) { if $1 { more = false } }
        // Not on the section: there it runs once for every row. And a new one when the old one isn't good any more, as
        // after a long while in Claude.
        .task(id: [connecting, phase == .active]) {
            while connecting, !Task.isCancelled {
                if remote.stale { fresh() }
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    private var connect: some View {
        Section {
            if let code = remote.code {
                HStack {
                    Text(code).font(.system(.title, design: .monospaced).weight(.semibold)).textSelection(.enabled).accessibilityIdentifier("remote.code")
                        .environment(\.layoutDirection, .leftToRight)
                    Spacer()
                    Button(copied ? "Copied" : "Copy") { copy(code) }.buttonStyle(.bordered)
                }
                Button("Open Claude") {
                    // On an iPhone both can't be seen at once, and who forgot it would have to come back.
                    copy(code)
                    if let claude = Remote.claude { openURL(claude) }
                }
            } else if let trouble = remote.trouble {
                Text(trouble).foregroundStyle(.red)
            } else { ProgressView() }
            Button("New code") { fresh() }
        } header: { Text("Connect") } footer: {
            Text("Copy the code. In Claude, add the connector, tap Connect and type it in. Never give it to anyone.")
        }
    }

    private func copy(_ code: String) {
        UIPasteboard.general.string = code
        copied = true
    }

    private func fresh() {
        copied = false
        Task { await remote.newCode() }
    }
}
