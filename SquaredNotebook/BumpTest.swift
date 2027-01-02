import CoreMotion
import Network
import SwiftUI
import UIKit

/// A test for testers only: two devices that are knocked together find each other. Nothing of the user's is sent, only
/// the word that a test note came, and only after a yes. The texts aren't translated for that reason.
@MainActor @Observable
final class Bumping {
    private static let service = "_openwrite-bump._tcp"

    /// What two devices say to each other, one line each.
    private struct Word: Codable {
        enum Kind: String, Codable { case hello, ping, pong, knock, chose, offer, yes, no, pull, land }
        var kind: Kind
        var name: String?
        var at: Double?
        var mine: Double?
        var strength: Double?
        var limit: Double?
        /// It shows the page for the swipe.
        var swipes: Bool?
    }

    final class Peer: Identifiable {
        let id: String
        let line: NWConnection
        var offset = Offset()
        /// How much it moved at most in the last seconds, and what would have been a knock there.
        var moved: [(at: Double, most: Double, limit: Double)] = []
        let swipes: Bool
        init(id: String, line: NWConnection, swipes: Bool) { (self.id, self.line, self.swipes) = (id, line, swipes) }
    }

    /// Different at every start, and says nothing about whose it is.
    let name = (Phone.here ? "iPhone " : "iPad ") + String(Int.random(in: 100...999))
    /// For the swipe (`SwipeTest.swift`): no knocks are listened to.
    private let swipes: Bool
    /// How far the other device has pulled its note, from 0 to 1, and how many have come.
    private(set) var pulled = 0.0
    private(set) var landed = 0
    /// Where a note would go. With several it isn't clear.
    var target: String? {
        let all = peers.filter(\.swipes)
        return all.count == 1 ? all.first?.id : nil
    }
    private(set) var peers: [Peer] = []
    private(set) var says = "Knock the two devices together"
    private(set) var good = false
    /// The device that was found last, until a note has gone there.
    private(set) var partner: String?
    /// Who wants to send something.
    var asks: String?
    private(set) var right = 0
    private(set) var alone = 0
    private(set) var unclear = 0
    /// It stays when the page is closed.
    private(set) var log = UserDefaults.standard.stringArray(forKey: "bump.log") ?? [] { didSet { UserDefaults.standard.set(log, forKey: "bump.log") } }
    private(set) var trouble: String?

    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var lines: [NWConnection] = []
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var feeler = Feeler()
    @ObservationIgnored private var others = Partner()
    @ObservationIgnored private var beat: Task<Void, Never>?
    /// Every time is counted from here, by the clock that the motion sensor has too: how long a device has been on is
    /// nobody else's business.
    @ObservationIgnored private var began = CACurrentMediaTime()
    private var now: Double { CACurrentMediaTime() - began }
    /// What this device has chosen, and what the others have: both have to have chosen each other.
    @ObservationIgnored private var chosen: (id: String, knock: Knock, apart: Double)?
    @ObservationIgnored private var choices: [(id: String, time: Double)] = []
    /// Knocks that nobody else has told of yet.
    @ObservationIgnored private var waiting: [Knock] = []
    /// When something last went well. Picking the devices up afterwards is felt by only one of them, and mustn't look like a failure.
    @ObservationIgnored private var went = -Double.infinity
    /// Who was offered a note, and who may still bring one.
    @ObservationIgnored private var offered: String?
    @ObservationIgnored private var trusted: String?

    init(swipes: Bool = false) { self.swipes = swipes }

    private static var way: NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let way = NWParameters(tls: nil, tcp: tcp)
        way.includePeerToPeer = true
        return way
    }

    func start() {
        guard listener == nil else { return }
        (trouble, began) = (nil, CACurrentMediaTime())
        do {
            let listener = try NWListener(using: Self.way)
            listener.service = NWListener.Service(name: name, type: Self.service)
            listener.newConnectionHandler = { [weak self] line in MainActor.assumeIsolated { self?.open(line) } }
            listener.stateUpdateHandler = { [weak self] state in MainActor.assumeIsolated { if case .failed(let error) = state { self?.trouble = error.localizedDescription } } }
            listener.start(queue: .main)
            self.listener = listener
        } catch { trouble = error.localizedDescription }
        let browser = NWBrowser(for: .bonjour(type: Self.service, domain: nil), using: Self.way)
        browser.browseResultsChangedHandler = { [weak self] found, _ in MainActor.assumeIsolated { self?.meet(found) } }
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .waiting: self?.trouble = "Allow “Local Network” for Open Write in the Settings app"
                case .failed(let error): self?.trouble = error.localizedDescription
                case .ready: self?.trouble = nil
                default: break
                }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
        (feeler, others, waiting, went) = (Feeler(), Partner(), [], -.infinity)
        if swipes { return }
        if motion.isAccelerometerAvailable {
            motion.accelerometerUpdateInterval = 0.01
            motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
                guard let data else { return }
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.feel(data.acceleration.x, data.acceleration.y, data.acceleration.z, at: data.timestamp - self.began)
                }
            }
        } else { trouble = "No motion sensor" }
        beat = Task { [weak self] in
            while !Task.isCancelled {
                self?.ping()
                try? await Task.sleep(for: .seconds(0.4))
            }
        }
    }

    func stop() {
        motion.stopAccelerometerUpdates()
        beat?.cancel()
        listener?.cancel()
        browser?.cancel()
        lines.forEach { $0.cancel() }
        (beat, listener, browser, lines, peers, chosen, choices) = (nil, nil, nil, [], [], nil, [])
        (partner, asks, offered, trusted) = (nil, nil, nil, nil)
        pulled = 0
    }

    func again() {
        (right, alone, unclear, log) = (0, 0, 0, [])
        (says, good) = ("Knock the two devices together", false)
    }

    // MARK: The line between two devices

    private func meet(_ found: Set<NWBrowser.Result>) {
        for one in found {
            // One of the two calls, or there would be two lines.
            guard case .service(let other, _, _, _) = one.endpoint, name < other, !peers.contains(where: { $0.id == other }), !lines.contains(where: { $0.endpoint == one.endpoint }) else { continue }
            open(NWConnection(to: one.endpoint, using: Self.way))
        }
    }

    private func open(_ line: NWConnection) {
        lines.append(line)
        line.stateUpdateHandler = { [weak self, weak line] state in
            MainActor.assumeIsolated {
                guard let self, let line else { return }
                switch state {
                case .ready:
                    self.send(Word(kind: .hello, name: self.name, swipes: self.swipes), line)
                    self.listen(line, Data())
                case .failed, .cancelled: self.close(line)
                default: break
                }
            }
        }
        line.start(queue: .main)
    }

    private func close(_ line: NWConnection) {
        guard lines.contains(where: { $0 === line }) else { return }
        lines.removeAll { $0 === line }
        if let gone = peers.first(where: { $0.line === line })?.id {
            if partner == gone { partner = nil }
            if asks == gone { asks = nil }
        }
        peers.removeAll { $0.line === line }
        if target == nil { pulled = 0 }
        line.cancel()
        // It may still be there, and only the line broke.
        if let browser { meet(browser.browseResults) }
    }

    private func listen(_ line: NWConnection, _ old: Data) {
        line.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, done, error in
            let heard = CACurrentMediaTime()
            MainActor.assumeIsolated {
                guard let self else { return }
                var rest = old + (data ?? Data())
                while let end = rest.firstIndex(of: 10) {
                    if let word = try? JSONDecoder().decode(Word.self, from: Data(rest[rest.startIndex..<end])) { self.hear(word, line, at: heard - self.began) }
                    rest = Data(rest[rest.index(after: end)...])
                }
                // Nobody who means well says so much at once.
                if done || error != nil || rest.count > 4096 { self.close(line) } else { self.listen(line, rest) }
            }
        }
    }

    private func send(_ word: Word, _ line: NWConnection) {
        guard let data = try? JSONEncoder().encode(word) else { return }
        line.send(content: data + [10], completion: .contentProcessed { _ in })
    }
    private func send(_ kind: Word.Kind, to id: String?) { if let peer = peers.first(where: { $0.id == id }) { send(Word(kind: kind), peer.line) } }

    private func ping() { for peer in peers { send(Word(kind: .ping, at: now), peer.line) } }

    private func hear(_ word: Word, _ line: NWConnection, at heard: Double) {
        if word.kind == .hello {
            guard let id = word.name, id.count < 20, id != name, !peers.contains(where: { $0.id == id || $0.line === line }) else { return }
            peers.append(Peer(id: id, line: line, swipes: word.swipes == true))
            peers.sort { $0.id < $1.id }
            return
        }
        guard let peer = peers.first(where: { $0.line === line }) else { return }
        switch word.kind {
        case .ping:
            send(Word(kind: .pong, at: word.at, mine: heard, strength: feeler.most, limit: feeler.limit), line)
            if peers.first === peer { feeler.forget() }
        case .pong:
            guard let asked = word.at, let mine = word.mine else { return }
            peer.offset.heard(asked: asked, answered: mine, heard: heard)
            if let most = word.strength, let limit = word.limit { peer.moved = peer.moved.suffix(9) + [(heard, most, limit)] }
        case .knock:
            guard let at = word.at, let strength = word.strength, let time = peer.offset.here(at), let doubt = peer.offset.doubt else { return }
            others.hear(from: peer.id, Knock(time: time, strength: strength), doubt: doubt)
            // One that came late belongs to a knock that was felt here long ago.
            if let knock = waiting.first(where: { others.find($0) != .nobody }) { choose(knock) }
        case .chose:
            if let at = word.at, let time = peer.offset.here(at) {
                choices.append((peer.id, time))
                agree()
            }
        // Only from the device that was knocked with this one.
        case .offer: if peer.id == trusted { asks = peer.id } else { send(.no, to: peer.id) }
        case .yes: if offered == peer.id { tell("The test note arrived on \(peer.id)", true); offered = nil }
        case .no: if offered == peer.id { tell("\(peer.id) said no", false); offered = nil }
        case .pull: if swipes, peer.id == target { pulled = min(max(word.at ?? 0, 0), 1) }
        case .land: if swipes, peer.id == target { (pulled, landed) = (0, landed + 1) }
        case .hello: break
        }
    }

    /// The finger moves the note, or has let it go: then it is there.
    func pull(_ far: Double) { if let peer = peers.first(where: { $0.id == target }) { send(Word(kind: .pull, at: far), peer.line) } }
    func land() { send(.land, to: target) }

    // MARK: Knocks

    private func feel(_ x: Double, _ y: Double, _ z: Double, at time: Double) {
        guard let knock = feeler.feel(x, y, z, at: time) else { return }
        for peer in peers { send(Word(kind: .knock, at: knock.time, strength: knock.strength), peer.line) }
        Task {
            try? await Task.sleep(for: .seconds(Partner.patience))
            guard listener != nil else { return }
            choose(knock)
        }
    }

    private func choose(_ knock: Knock) {
        let found = others.find(knock), strong = Self.g(knock.strength)
        waiting.removeAll { $0 == knock }
        if found == .nobody {
            // The pen taps too, and a hand trembles. Nobody wants to read of that.
            guard knock.strength >= Partner.hard else { return }
            waiting.append(knock)
            Task {
                try? await Task.sleep(for: .seconds(Partner.late))
                guard listener != nil, waiting.contains(knock) else { return }
                waiting.removeAll { $0 == knock }
                lonely(knock)
            }
            return
        }
        (chosen, partner) = (nil, nil)
        switch found {
        case .nobody: break
        case .several:
            unclear += 1
            tell("Several at once. Knock again", false, strong)
        case .one(let id, let apart):
            chosen = (id, knock, apart)
            if let peer = peers.first(where: { $0.id == id }) { send(Word(kind: .chose, at: knock.time), peer.line) }
            agree()
            Task {
                try? await Task.sleep(for: .seconds(Partner.late + 0.5))
                guard let chosen, chosen.knock == knock else { return }
                self.chosen = nil
                unclear += 1
                tell("\(id) didn’t agree. Knock again", false, strong)
            }
        }
    }

    /// Nobody else felt it. The list says what the others felt instead.
    private func lonely(_ knock: Knock) {
        alone += 1
        let why = peers.isEmpty ? "not connected" : peers.contains { $0.offset.doubt == nil } ? "clocks not compared yet"
            : others.nearest(knock).map { $0.apart < 3 ? "\($0.from) felt \(Self.g($0.strength)), \(Int(($0.apart * 1000).rounded())) ms apart" : "the other felt nothing" } ?? "the other felt nothing"
        // Read at its next answers after the knock.
        let most = peers.first?.moved.filter { $0.at > knock.time && $0.at < knock.time + 1 }.max { $0.most < $1.most }
        let there = most.map { ", it moved \(Self.g($0.most)) of \(Self.g($0.limit))" } ?? ", no answer from it"
        if now - went > 8 { (says, good) = ("Only this device felt a knock", false) }
        note("Only this device (\(Self.g(knock.strength)); \(why)\(peers.isEmpty ? "" : there))")
    }
    private static func g(_ strength: Double) -> String { strength.formatted(.number.precision(.fractionLength(2))) + " g" }

    private func agree() {
        choices.removeAll { $0.time < now - 5 }
        guard let chosen, choices.contains(where: { $0.id == chosen.id && abs($0.time - chosen.knock.time) < 0.1 }) else { return }
        (self.chosen, choices, partner, trusted) = (nil, [], chosen.id, chosen.id)
        right += 1
        tell("Found \(chosen.id)", true, "\(Self.g(chosen.knock.strength)), \(Int((chosen.apart * 1000).rounded())) ms apart, \(Int(((now - chosen.knock.time) * 1000).rounded())) ms until found")
        feeler.rest(until: now + 1)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func tell(_ text: String, _ good: Bool, _ more: String = "") {
        (says, self.good) = (text, good)
        if good { went = now }
        note(text + (more.isEmpty ? "" : " (\(more))"))
    }
    private func note(_ line: String) { log = Array(([Date.now.formatted(date: .omitted, time: .standard) + "  " + line] + log).prefix(60)) }

    // MARK: The test note

    func offer() {
        guard let partner else { return }
        (offered, self.partner) = (partner, nil)
        send(.offer, to: partner)
        tell("\(partner) is asked", true)
    }

    func answer(_ yes: Bool, _ id: String) {
        send(yes ? .yes : .no, to: id)
        (trusted, partner) = (nil, nil)
        tell(yes ? "A test note came from \(id)" : "Not taken from \(id)", yes)
    }
}

/// In Settings, for testers only.
struct BumpRow: View {
    var body: some View {
        if !Edition.store {
            Section { NavigationLink { BumpPage() } label: { Label { Text(verbatim: "Bump test") } icon: { Image(systemName: "iphone.radiowaves.left.and.right") } }
                SwipeRow()
            }
        }
    }
}

struct BumpPage: View {
    @State private var bumping = Bumping()
    /// Apple's tap is being tried, and ours must not get in its way.
    @State private var tapping = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Sheeted {
            Section {
                VStack(spacing: 14) {
                    Image(systemName: bumping.good ? "checkmark.circle.fill" : "iphone.radiowaves.left.and.right")
                        .font(.system(size: 46)).foregroundStyle(bumping.good ? Color.green : Color.secondary)
                    Text(verbatim: bumping.says).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                    if let partner = bumping.partner {
                        Button { bumping.offer() } label: { Text(verbatim: "Send a test note to \(partner)") }.buttonStyle(.borderedProminent)
                    }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 18)
            }
            Section {
                row("This device", bumping.name)
                ForEach(bumping.peers) { peer in row(peer.id, "Connected") }
                if bumping.peers.isEmpty { Text(verbatim: "Open this page on the other device too").foregroundStyle(.secondary) }
                if let trouble = bumping.trouble { Text(verbatim: trouble).foregroundStyle(.red) }
            }
            Section {
                row("Found", "\(bumping.right)")
                row("Only one felt it", "\(bumping.alone)")
                row("Unclear", "\(bumping.unclear)")
                Button { bumping.again() } label: { Text(verbatim: "Start over") }
            }
            if Phone.here {
                Section {
                    Button {
                        tapping = true
                        bumping.stop()
                        AppleTap.show {
                            tapping = false
                            bumping.start()
                        }
                    } label: { Text(verbatim: "Try Apple’s tap (two iPhones)") }
                }
            }
            if !bumping.log.isEmpty {
                Section {
                    Button { UIPasteboard.general.string = bumping.log.joined(separator: "\n") } label: { Text(verbatim: "Copy the list") }
                    ForEach(Array(bumping.log.enumerated()), id: \.offset) { Text(verbatim: $0.element).font(.footnote.monospacedDigit()) }
                }
            }
        }
        .navigationTitle(Text(verbatim: "Bump test"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(Text(verbatim: "Take a test note from \(bumping.asks ?? "")?"), isPresented: Binding { bumping.asks != nil } set: { if !$0 { bumping.asks = nil } }, presenting: bumping.asks) { id in
            Button { bumping.answer(true, id) } label: { Text(verbatim: "Yes") }
            Button(role: .cancel) { bumping.answer(false, id) } label: { Text(verbatim: "No") }
        }
        .onAppear { if !tapping { bumping.start() } }
        .onDisappear { bumping.stop() }
        // In the background the lines break anyway.
        .onChange(of: phase) { if phase == .active, !tapping { bumping.start() } else if phase == .background { bumping.stop() } }
    }

    private func row(_ name: String, _ value: String) -> some View { LabeledContent { Text(verbatim: value) } label: { Text(verbatim: name) } }
}

/// What iOS itself does when the tops of two iPhones come together: it asks the page on the screen what there is to share,
/// and sends it by AirDrop, after the other one has said yes.
final class AppleTap: UIViewController {
    private var closed: () -> Void = {}

    static func show(_ closed: @escaping () -> Void) {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard var top = windows.first?.rootViewController else { return closed() }
        while let next = top.presentedViewController { top = next }
        let page = AppleTap()
        page.closed = closed
        // On a sheet, iOS 18 was reported to offer nothing.
        page.modalPresentationStyle = .fullScreen
        top.present(page, animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let note = URL.temporaryDirectory.appending(path: "Test note.txt")
        try? Data("A test note from Open Write.".utf8).write(to: note)
        if let item = NSItemProvider(contentsOf: note) { activityItemsConfiguration = UIActivityItemsConfiguration(itemProviders: [item]) }
        let words = UILabel()
        words.text = "Hold the tops of the two iPhones together"
        words.font = .preferredFont(forTextStyle: .title2)
        words.textAlignment = .center
        words.numberOfLines = 0
        let done = UIButton(type: .system, primaryAction: UIAction(title: "Done") { [weak self] _ in
            guard let self else { return }
            let closed = closed
            dismiss(animated: true) { closed() }
        })
        let all = UIStackView(arrangedSubviews: [words, done])
        all.axis = .vertical
        all.spacing = 28
        all.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(all)
        NSLayoutConstraint.activate([
            all.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            all.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            all.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40)
        ])
    }
}
