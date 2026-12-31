import QuickLook
import SwiftUI

/// Claude from outside: in its own app or in the browser it sees the open page and does things here. It can't reach
/// this device by itself, so both meet in a small cloud of ours (the folder `cloud`). While the app is on the screen it
/// keeps a line to there and answers at once; when it is left, it sends the open page along, for a "check" in Claude,
/// and the list of what is here. What Claude is asked for meanwhile waits there, and is done as soon as the app is back.
/// If the user wants it, Claude also has a readable copy of all pages there: see Mirror.swift.
@MainActor @Observable
final class Remote {
    static let shared = Remote()
    /// Where that cloud is. Without one, nothing of this can be seen or switched on.
    static let home = URL(string: "https://mcp.open-write.workers.dev")

    private(set) var on = UserDefaults.standard.bool(forKey: "remote")
    /// Claude is connected. The cloud says so.
    private(set) var linked = UserDefaults.standard.bool(forKey: "remote.linked") { didSet { UserDefaults.standard.set(linked, forKey: "remote.linked") } }
    /// What has to be typed in when it is connected.
    private(set) var code: String?
    /// There is no code, or it isn't good any more.
    var stale: Bool { code == nil || until < .now }
    private(set) var trouble: String?
    /// What Claude wants to show the user.
    var goal: Goal?
    /// What Claude did here and the user hasn't been told yet, with the way back.
    private(set) var deeds: [Deed] = []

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
    @ObservationIgnored private var ahead = 0.0
    /// One after the other.
    @ObservationIgnored private var last: Task<Void, Never>?
    /// It was switched off, and the cloud hasn't heard of it yet.
    @ObservationIgnored private var leaving: Bool {
        get { UserDefaults.standard.bool(forKey: "remote.leaving") }
        set { UserDefaults.standard.set(newValue, forKey: "remote.leaving") }
    }

    private static let secret = Secret(name: "remote", whenLocked: true)

    func begin(_ store: Store, _ cloud: Cloud, _ reading: Reading) {
        (self.store, self.cloud, self.reading) = (store, cloud, reading)
        Mirror.shared.begin(store, cloud, reading)
    }

    // MARK: On and off

    func turn(_ on: Bool) {
        guard on != self.on, Self.home != nil else { return }
        self.on = on
        UserDefaults.standard.set(on, forKey: "remote")
        (code, trouble) = (nil, nil)
        if on {
            // Whatever the cloud still has belongs to the old secret.
            if Self.secret.saved == nil || leaving {
                let old = leaving ? Self.secret.saved : nil
                var bytes = [UInt8](repeating: 0, count: 32)
                guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return }
                Self.secret.save(Data(bytes).base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: ""))
                leaving = false
                if let old { Task { _ = try? await ask("/app", "DELETE", secret: old) } }
            }
            arrive()
        } else {
            hangUp()
            Mirror.shared.stop()
            (linked, leaving) = (false, true)
            Task { await forget() }
        }
    }

    /// Everything about this device goes away there, and Claude can't do anything any more.
    private func forget() async {
        guard leaving, (try? await ask("/app", "DELETE")) != nil, leaving else { return }
        leaving = false
        Self.secret.save(nil)
    }

    /// A new one each time: it is good for ten minutes, and once. The cloud knows only the one that it made last, so
    /// never two questions at once.
    func newCode() async {
        guard !asking else { return }
        asking = true
        defer { asking = false }
        while on {
            let secret = Self.secret.saved
            var new: String?, trouble: String?
            do {
                new = try await ask("/app/code", "POST", secret: secret)["code"] as? String
                if new?.count != 8 { throw Trouble(text: "This didn’t work. Try again.") }
            } catch { (new, trouble) = (nil, error.localizedDescription) }
            // Who switched it off and on again meanwhile has another secret, and this code is for the old one.
            guard secret == Self.secret.saved else { continue }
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

    private func request(_ path: String, _ method: String, secret: String? = nil) throws -> URLRequest {
        guard let place = Self.home.flatMap({ URL(string: $0.absoluteString + path) }), let secret = secret ?? Self.secret.saved else { throw Trouble(text: "This didn’t work. Try again.") }
        var request = URLRequest(url: place, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue("Bearer " + secret, forHTTPHeaderField: "Authorization")
        return request
    }

    /// The same way as a line that stays open.
    private func call() throws -> URLRequest {
        var request = try request("/app/socket", "GET")
        request.url = request.url.flatMap { URL(string: $0.absoluteString.replacingOccurrences(of: "https:", with: "wss:")) }
        return request
    }

    /// The cloud said no.
    struct Refused: LocalizedError {
        let status: Int
        var errorDescription: String? { String(localized: "This didn’t work. Try again.") }
    }

    /// What is `large` can wait for a connection that costs nothing.
    @discardableResult func ask(_ path: String, _ method: String, _ body: [String: Any]? = nil, secret: String? = nil, large: Bool = false) async throws -> [String: Any] {
        var request = try request(path, method, secret: secret)
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return (try? JSONSerialization.jsonObject(with: try await done(request, large))) as? [String: Any] ?? [:]
    }

    /// A picture.
    func send(_ path: String, _ picture: Data, large: Bool) async throws {
        var request = try request(path, "PUT")
        request.httpBody = picture
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        _ = try await done(request, large)
    }

    private func done(_ request: URLRequest, _ large: Bool) async throws -> Data {
        var request = request
        if large { (request.allowsExpensiveNetworkAccess, request.allowsConstrainedNetworkAccess, request.timeoutInterval) = (false, false, 60) }
        let (data, answer) = try await URLSession.own.data(for: request), status = (answer as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Refused(status: status) }
        return data
    }

    /// The app is on the screen.
    func arrive() {
        guard Self.home != nil, !Phone.here else { return }
        guard on else {
            if leaving { Task { await forget() } }
            return
        }
        // On a new device the settings came along, but not the secret: nothing is connected there.
        guard Self.secret.saved != nil else { return turn(false) }
        guard run == nil else { return }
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

    private func hangUp() {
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
            var page = await see()
            page["id"] = nil
            if let shot = (page["shots"] as? [[String: Any]])?.first { page["shot"] = shot }
            page["shots"] = nil
            // With a copy, the list goes along with that.
            if Mirror.shared.on != true { page["library"] = Shelf(store: store, cloud: cloud, reading: reading, id: nil, lasting: true).list ?? "" }
            _ = try? await ask("/app/page", "PUT", page)
            // It may be back on the screen by now.
            if run == ours, UIApplication.shared.applicationState == .background { hangUp() }
            await Mirror.shared.sync()?.value
            done()
        }
    }

    // MARK: What Claude asks for

    private func hear(_ text: String, _ line: URLSessionWebSocketTask) {
        guard let message = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else { return }
        if let now = message["linked"] as? Bool {
            // The first word on a line only says how things are. Any other means that a code was taken just now.
            if now, !linked || message["now"] == nil { code = nil }
            linked = now
            if now { Mirror.shared.later() } else { Mirror.shared.stop() }
        }
        if let now = (message["now"] as? NSNumber)?.doubleValue { ahead = Date.now.timeIntervalSince1970 * 1000 - now }
        guard let id = message["id"] as? String, let tool = message["tool"] as? String else { return }
        // What can't wait isn't done later either, when the device was asleep.
        if let until = (message["until"] as? NSNumber)?.doubleValue, Date.now.timeIntervalSince1970 * 1000 - ahead > until { return }
        Task { try? await line.send(.string("got:" + id)) }
        guard seen.insert(id).inserted else { return }
        let input = message["input"] as? [String: Any] ?? [:], before = last
        let sight = message["sight"].flatMap { try? JSONSerialization.data(withJSONObject: $0, options: .fragmentsAllowed) }.flatMap { try? JSONDecoder().decode(Sight.self, from: $0) }
        let work = Task {
            // What only looks doesn't wait for a notebook that is being typed up.
            if !["see", "library", "find", "read", "look"].contains(tool) { await before?.value }
            var answer = await act(tool, input, sight)
            answer["id"] = id
            for pause in [1.0, 4, 0] {
                if (try? await ask("/app/answer", "POST", answer)) != nil { break }
                if pause > 0 { try? await Task.sleep(for: .seconds(pause)) }
            }
        }
        if !["see", "library", "find", "read", "look"].contains(tool) { last = work }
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
            guard case .notebook = item else { return "“\(title)”: not done. Only notebooks can be deleted from here; the user can delete it by holding it on the home screen." }
            if let gone = withAnimation(.glide, { store.delete(item) }) {
                deeds.append(Deed(sign: "trash", text: String(localized: "“\(gone.name)” deleted")) { [store] in store?.takeBack(gone) })
            }
            return "“\(title)”: in the trash. It can be put back for 30 days, in Settings under Trash."
        }.joined(separator: "\n")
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
        said += desk == nil ? ". No notebook is open now: this is the page that was open last." : ". The user has it open."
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
        return ["said": said + "\nThe picture is \(sight.words) pixels large.", "shots": [shot]]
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
            .modifier(Copying(away: Mirror.shared.covered || inside))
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

struct RemoteSection: View {
    var body: some View {
        Section {
            NavigationLink { RemoteSettings() } label: {
                LabeledContent { if Remote.shared.on { Text(Remote.shared.linked ? "Connected" : "Not connected yet") } } label: { Label("Connect to Claude", systemImage: "link") }
            }
        } footer: { Text("Write “check” in Claude, and it sees the page you have open here.") }
    }
}

struct RemoteSettings: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var copied = false
    @State private var more = false
    private var remote: Remote { .shared }
    private var connecting: Bool { remote.on && (!remote.linked || more) }

    var body: some View {
        Sheeted {
            Section {
                Toggle("Claude can use Open Write", isOn: Binding(get: { remote.on }, set: { remote.turn($0) }))
                if remote.on, remote.linked { LabeledContent("Claude") { Text("Connected") } }
            } footer: {
                Text("Claude then sees the page you have open, finds and reads your notebooks, points at places on the page, and makes, moves and renames things when you ask for it there. It never changes your handwriting, and what it deletes goes to the trash.\n\nFor this, pages pass through our server when Claude asks for one and when you leave the app. The last page stays there for a day at most, and the list of your notebooks, with a few words about each, for a week: so Claude can also make and move things while the app is closed. When you switch this off, everything there is deleted at once.")
            }
            if remote.on { CopySection() }
            if connecting { connect } else if remote.on { Section { Button("Connect another Claude account") { more = true; fresh() } } }
        }
        .modifier(Copying())
        .navigationTitle("Connect to Claude").navigationBarTitleDisplayMode(.inline)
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
                    Button(copied ? "Copied" : "Copy") {
                        UIPasteboard.general.string = code
                        copied = true
                    }
                    .buttonStyle(.bordered)
                }
                Button("Open Claude") { if let claude = Remote.claude { openURL(claude) } }
            } else if let trouble = remote.trouble {
                Text(trouble).foregroundStyle(.red)
            } else { ProgressView() }
            Button("New code") { fresh() }
        } header: { Text("Connect") } footer: {
            Text("Copy the code and open Claude. Add the connector there, tap Connect, and type in the code. It is good for ten minutes. Never give it to anyone.")
        }
    }

    private func fresh() {
        copied = false
        Task { await remote.newCode() }
    }
}
