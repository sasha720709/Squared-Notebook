import os
import Foundation
import Observation
import Security

/// Something secret, kept in this device's Keychain and nowhere else.
struct Secret {
    let name: String
    /// Readable while the device is locked, for work that goes on in the background.
    var whenLocked = false

    private var query: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: name] }

    var saved: String? {
        if name == "remote" || name == "account" { return Calls.secrets[name] }
        var ask = query, found: CFTypeRef?
        ask[kSecReturnData] = true
        guard SecItemCopyMatching(ask as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Returns false if the Keychain didn't take it.
    @discardableResult func save(_ secret: String?) -> Bool {
        if name == "remote" || name == "account" { Calls.secrets[name] = secret; return true }
        SecItemDelete(query as CFDictionary)
        guard let secret else { return true }
        var add = query
        add[kSecValueData] = Data(secret.utf8)
        add[kSecAttrAccessible] = whenLocked ? kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly : kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}

/// Who answers. It goes by the key that was pasted.
enum Provider: String, CaseIterable, Identifiable {
    case claude, chatgpt, gemini, deepseek, kimi
    /// Those one can have a key for. In the App Store only who has been asked something with a real key: nobody has done
    /// that yet with the other three.
    static let offered: [Provider] = Edition.store ? [.claude, .gemini] : allCases
    var id: String { rawValue }
    var name: String {
        switch self {
        case .claude: "Claude"
        case .chatgpt: "ChatGPT"
        case .gemini: "Gemini"
        case .deepseek: "DeepSeek"
        case .kimi: "Kimi"
        }
    }
    var company: String {
        switch self {
        case .claude: "Anthropic"
        case .chatgpt: "OpenAI"
        case .gemini: "Google"
        case .deepseek: "DeepSeek"
        case .kimi: "Moonshot AI"
        }
    }
    /// Where the model that was chosen for the answers is kept.
    var chosen: String { self == .claude ? "model" : rawValue + ".model" }
    var helper: Helper { Helper(rawValue: rawValue) ?? .claude }
    /// Said before anything goes there.
    var terms: String {
        String(localized: "\(company) gets your questions, your pages and documents, and the names of your notebooks and folders. While “Let the AI read my pages” is on, changed pages go there by themselves. To end this, remove the key.")
            + (more.map { "\n\n" + $0 } ?? "")
    }
    /// What else has to be known about this company. The rest is in the privacy policy.
    private var more: String? {
        self == .gemini ? String(localized: "With a free key, Google may use what is sent to improve its products, and people may read it.") : nil
    }
    /// Google's and Moonshot's terms are for adults, and OpenAI's and DeepSeek's ask for a parent before that.
    var yes: String { self == .claude ? String(localized: "Allow") : String(localized: "I'm 18 or older, allow") }

    static var current: Provider {
        if let chosen = UserDefaults.standard.string(forKey: "provider").flatMap(Provider.init), Key.saved(chosen) != nil { return chosen }
        return allCases.first { Key.saved($0) != nil } ?? .claude
    }

    /// Claude's keys say what they are, and so do OpenAI's newer ones. Google's come in more than one form. Nothing for
    /// a key that several companies make alike: then the user says whose it is, so that it never goes to another one.
    static func of(_ key: String) -> Provider? {
        if key.hasPrefix("sk-ant") { return .claude }
        if key.hasPrefix("sk-proj-") || key.hasPrefix("sk-svcacct-") { return offered.contains(.chatgpt) ? .chatgpt : nil }
        return key.hasPrefix("sk-") ? nil : .gemini
    }
    /// Those whose keys look the same.
    static let alike = [Provider.chatgpt, .deepseek, .kimi].filter(offered.contains)
}

/// The API keys. They are typed into the app.
enum Key {
    private static func secret(_ provider: Provider) -> Secret { Secret(name: provider.rawValue + "-api-key") }
    /// Asked for all the time, also while something moves, and the Keychain is slow.
    private static let known = OSAllocatedUnfairLock(initialState: [Provider: String]())
    /// The key, once the user has allowed that notes go to its company. Without that it is as if there were none,
    /// so nothing can be sent.
    static func saved(_ provider: Provider) -> String? { allowed(provider) == true ? kept(provider) : nil }

    /// What the user said about sending notes there. Nothing if they were never asked, as with keys of older builds.
    static func allowed(_ provider: Provider) -> Bool? { UserDefaults.standard.object(forKey: "allowed." + provider.rawValue) as? Bool }
    static func allow(_ provider: Provider, _ yes: Bool?) {
        UserDefaults.standard.set(yes, forKey: "allowed." + provider.rawValue)
        // The signs of the AI look at it.
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "keys") + 1, forKey: "keys")
    }

    /// The key that is here, allowed or not.
    static func kept(_ provider: Provider) -> String? {
        if CommandLine.arguments.contains("flow") { return "sk-none" }
        if CommandLine.arguments.contains("key") { return provider == .claude ? "sk-ant-none" : nil }
        // One of a TestFlight build stays in the Keychain, also after the app was deleted.
        guard Provider.offered.contains(provider) else { return nil }
        if let key = known.withLock({ $0[provider] }) { return key }
        let key = secret(provider).saved
        if let key { known.withLock { $0[provider] = key } }
        return key
    }
    static var saved: String? { saved(.current) }

    /// A new key is the one in use from then on.
    @discardableResult static func save(_ key: String?, for provider: Provider) -> Bool {
        let done = secret(provider).save(key)
        known.withLock { $0[provider] = nil }
        UserDefaults.standard.set(key == nil ? nil : provider.rawValue, forKey: "provider")
        // The signs of the AI look at it.
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "keys") + 1, forKey: "keys")
        return done
    }
}

struct Model: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    /// Without what it is good for.
    var short: String { String(name.prefix { $0 != "," }) }

    /// The name ends at the comma, in every language: `short` goes by it.
    static let claude = [
        Model(id: "claude-opus-5-6", name: "Opus 5.6, " + String(localized: "the most careful")),
        Model(id: "claude-sonnet-5-6", name: "Sonnet 5.6, " + String(localized: "half the price")),
        Model(id: "claude-haiku-5-5", name: "Haiku 5.5, " + String(localized: "the cheapest")),
    ]

    static let chatgpt = [
        Model(id: "gpt-6.3-astra", name: "GPT-6.3 Astra, " + String(localized: "the most careful")),
        Model(id: "gpt-6.2-sol", name: "GPT-6.2 Sol"),
        Model(id: "gpt-6-luna", name: "GPT-6 Luna, " + String(localized: "the cheapest")),
    ]

    /// Only the one that sees pictures: to the other, a page is an empty picture.
    static let deepseek = [Model(id: "deepseek-flash", name: "DeepSeek Flash")]
    static let kimi = [
        Model(id: "kimi-k3.1-pro", name: "Kimi K3.1 Pro, " + String(localized: "the most careful")),
        Model(id: "kimi-k3.2-flash", name: "Kimi K3.2 Flash, " + String(localized: "the cheapest")),
    ]

    /// The one on this device.
    static var qwen: Model { Model(id: "qwen", name: LocalAI.chosen.family) }
    /// By its id alone: the name changes with the one that is chosen in the settings.
    var here: Bool { id == "qwen" }

    /// What can be chosen. Google's list comes from Google, so it is never out of date.
    static func all(_ provider: Provider) -> [Model] {
        switch provider {
        case .claude: return claude
        case .chatgpt: return chatgpt
        case .deepseek: return deepseek
        case .kimi: return kimi
        case .gemini: break
        }
        let known = UserDefaults.standard.data(forKey: "gemini.models").flatMap { try? JSONDecoder().decode([Model].self, from: $0) } ?? []
        return known.isEmpty ? [Model(id: "gemini-3.8-flash", name: "Gemini 3.8 Flash")] : known
    }

    /// All that can work right now, of whomever.
    static var able: [Model] {
        Helper.able.flatMap { one in Provider(rawValue: one.rawValue).map(all) ?? [.qwen] }
    }

    /// The one that answers.
    static var chosen: Model {
        let provider = Provider.current, all = all(provider), id = UserDefaults.standard.string(forKey: provider.chosen)
        return all.first { $0.id == id } ?? all[0]
    }

    /// For typing pages: the best of Claude, or what was chosen of the others.
    static var best: Model { Provider.current == .claude ? claude[0] : chosen }

    /// For small things, such as reading pages: the cheapest.
    static var small: Model {
        let provider = Provider.current
        guard provider != .claude else { return claude[2] }
        let all = all(provider)
        return all.first { $0.id.contains("flash-lite") } ?? all.first { $0.id.contains("flash") || $0.id.contains("luna") } ?? chosen
    }
}

/// One question with its answer.
struct Turn: Codable, Identifiable {
    var id = UUID()
    var text: String
    var part: Data?
    var hand: Data?
    var answer = ""
    var trouble: String?
    /// What was done for it on the home screen, for the next request.
    var did: String?

    /// The answers of two devices together: theirs, then the ones that only this one has.
    static func joined(_ theirs: Data?, _ mine: Data?) -> Data? {
        guard let mine else { return theirs }
        guard let theirs, let all = try? JSONDecoder().decode([Turn].self, from: theirs) else { return mine }
        let known = Set(all.map(\.id)), more = ((try? JSONDecoder().decode([Turn].self, from: mine)) ?? []).filter { !known.contains($0.id) }
        // Written anew it would have other bytes, and two devices would go on sending it to each other.
        return more.isEmpty ? theirs : try? JSONEncoder().encode(all + more)
    }
}

@MainActor @Observable
final class Chat {
    private(set) var turns: [Turn] = []
    private(set) var busy = false
    /// Where they are shown. The page for them is made when it is needed for the first time.
    var answers: Answers {
        if let made { return made }
        let new = Answers()
        made = new
        return new
    }
    @ObservationIgnored private var made: Answers?
    /// What is being looked up for the answer.
    private(set) var doing: String?
    /// What was done for the last question, and can be opened or taken back.
    private(set) var deeds: [Deed] = []
    /// Where to go now. The notebook goes there and forgets it.
    var goal: Goal?
    /// Where to go once the answer is there.
    @ObservationIgnored private var next: Goal?
    /// What closes this notebook, and so comes last of all.
    @ObservationIgnored private var after: [@MainActor () -> Void] = []
    /// A question that was chosen and may still get remarks before it is asked.
    var offer: String?
    /// Where no notebook belongs to it: nobody sees the answers right now.
    @ObservationIgnored var away: () -> Bool = { false }
    /// What goes along with a question besides the page, by name.
    var knows: [String] = []
    /// What is typed and not asked yet. It stays when the notebook is closed.
    @ObservationIgnored var draft = "" { didSet { if let notebook { Self.drafts[notebook] = draft.isEmpty ? nil : draft } } }
    @ObservationIgnored private static var drafts: [UUID: String] = [:]
    /// What has arrived of the answer and isn't shown yet.
    @ObservationIgnored private var rest = ""
    @ObservationIgnored private var showing: Task<Void, Never>?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var notebook: UUID?
    /// Where the notebook was opened last.
    @ObservationIgnored private weak var desk: Desk?
    /// Those whose answer is still coming. It goes on when the notebook is closed, and is there when it is opened again.
    @ObservationIgnored private static var going: [UUID: Chat] = [:]

    static func of(_ notebook: UUID) -> Chat { going[notebook] ?? Chat() }

    func open(_ notebook: UUID, on desk: Desk? = nil) {
        self.desk = desk
        guard self.notebook == nil else { return }
        self.notebook = notebook
        draft = Self.drafts[notebook] ?? ""
        let file = Disk.folder(notebook).appending(path: "chat.json")
        if let data = Disk.queue.sync(execute: { try? Data(contentsOf: file) }) { turns = (try? JSONDecoder().decode([Turn].self, from: data)) ?? [] }
    }

    /// The notebook was closed there. It may be open somewhere else already.
    func close(_ desk: Desk) { if self.desk === desk { made?.leave() } }

    func stop() { task?.cancel() }

    /// Forgets everything that was asked here.
    func clear() {
        stop()
        (turns, deeds) = ([], [])
        save()
    }

    func ask(_ turn: Turn, page: Task<Data, Never>?, sight: Sight? = nil, along: [String], shelf: Shelf? = nil, alone: Bool = false) {
        guard !busy else { return }
        // `alone`: what was asked before doesn't go along.
        let before = turns.suffix(alone ? 0 : 6).filter { !$0.answer.isEmpty || $0.did != nil }.flatMap { old -> [[String: Any]] in
            [["role": "user", "content": Self.content(old, page: nil)], ["role": "assistant", "content": old.answer.isEmpty ? "Done: " + (old.did ?? "") : old.answer]]
        }
        let model = Job.answers.model
        Tally.did("ask")
        Tally.did(model.here ? "local" : model.id.hasPrefix("claude") ? "key-claude" : model.id.contains("gemini") ? "key-gemini" : "key-other")
        turns.append(turn)
        (busy, deeds, goal, next, after) = (true, [], nil, nil, [])
        var shelf = shelf
        shelf?.sight = sight
        shelf?.did = { [weak self] in self?.did($0) }
        shelf?.goes = { [weak self] in self?.next = $0 }
        shelf?.ends = { [weak self] in self?.after.append($0) }
        if let notebook { Self.going[notebook] = self }
        let id = turn.id
        task = Task { [shelf] in
            do {
                let page = await page?.value
                try Task.checkCancellation()
                try await AI.answer(before + [["role": "user", "content": Self.content(turn, page: page, sight, shelf?.onPage ?? "")]], along: along, shelf: shelf, doing: { self.doing = $0 }) { self.take($0, for: id) }
            } catch {
                if !Task.isCancelled { change(id) { $0.trouble = error.localizedDescription } }
            }
            show(id)
            if Task.isCancelled { change(id) { if $0.answer.isEmpty { $0.trouble = String(localized: "Stopped.") } } }
            if notebook == nil {
                let did = deeds.filter { $0.back != nil }.flatMap { [$0.text] + $0.more } + (next == nil ? [] : [String("opened what was asked for")])
                if !did.isEmpty { change(id) { $0.did = did.joined(separator: "; ") } }
            }
            (busy, doing) = (false, nil)
            save()
            if let notebook, Self.going[notebook] === self { Self.going[notebook] = nil }
            guard next != nil || !after.isEmpty, !Task.isCancelled else { return }
            // A moment to read what it says about it.
            if turns.last?.answer.isEmpty == false || !deeds.isEmpty { try? await Task.sleep(for: .seconds(1.2)) }
            guard !Task.isCancelled, !busy else { return }
            if let next { goal = next }
            guard !after.isEmpty else { return }
            // It is left first, if the way leads somewhere else.
            if next != nil { try? await Task.sleep(for: .seconds(0.6)) }
            let last = after
            after = []
            for one in last { one() }
        }
    }

    private func did(_ deed: Deed) {
        var deed = deed
        if deed.names != nil, let last = deeds.firstIndex(where: { $0.names != nil }) { deed = deeds.remove(at: last).with(deed) }
        if let old = deed.instead, let at = deeds.firstIndex(where: { $0.id == old }) { deeds[at] = deed } else { deeds.append(deed) }
        // The notebook was closed in the meantime, or the card of the home screen: then it is said on the home screen.
        if notebook.map({ id in !Desk.opened.contains { $0.notebook == id } }) ?? (away() && deed.back != nil) { Home.shared.say(plain: deed.text, more: deed.more, undo: deed.back) }
    }

    func takeBack(_ deed: Deed) {
        deeds.removeAll { $0.id == deed.id }
        deed.back?()
        if notebook == nil, let last = turns.last { change(last.id) { $0.did = ($0.did ?? "") + "; then the user took it back" } }
    }

    /// The answer comes in many small pieces. Shown ten times a second they look the same, and cost far less.
    private func take(_ piece: String, for id: UUID) {
        rest += piece
        guard showing == nil else { return }
        showing = Task {
            try? await Task.sleep(for: .seconds(0.1))
            if !Task.isCancelled { show(id) }
        }
    }

    private func show(_ id: UUID) {
        showing?.cancel()
        let more = rest
        (showing, rest) = (nil, "")
        if !more.isEmpty { change(id) { $0.answer += more } }
    }

    /// It may have been cleared away in the meantime.
    private func change(_ id: UUID, _ change: (inout Turn) -> Void) {
        if let index = turns.lastIndex(where: { $0.id == id }) { change(&turns[index]) }
    }

    private func save() {
        guard let notebook, let data = try? JSONEncoder().encode(Array(turns.suffix(40))) else { return }
        Disk.queue.async {
            // While the answer came, it may have been deleted. A folder made anew would be in the way of the one in the bin.
            let folder = Disk.folder(notebook)
            if FileManager.default.fileExists(atPath: folder.path) { try? Disk.write(data, to: folder.appending(path: "chat.json")) }
        }
    }

    private static func content(_ turn: Turn, page: Data?, _ sight: Sight? = nil, _ laid: String = "") -> [[String: Any]] {
        var parts: [[String: Any]] = []
        // To point at a place it has to know how large the picture is.
        let size = sight.map { " (\($0.words) pixels)" } ?? ""
        func add(_ title: String, _ picture: Data?) {
            guard let picture else { return }
            parts.append(["type": "text", "text": title])
            parts.append(AI.picture(picture))
        }
        add(turn.part == nil ? "The page I'm on\(size):" : "The page I'm on, with what I circled in red\(size):", page)
        if !laid.isEmpty { parts.append(["type": "text", "text": laid]) }
        add("What I circled, from close by:", turn.part)
        add("My question, handwritten:", turn.hand)
        if !turn.text.isEmpty {
            parts.append(["type": "text", "text": "My question: " + turn.text])
        } else if turn.hand == nil {
            parts.append(["type": "text", "text": "Look at this. If it holds a request or a question, do what it asks. If not, tell me what matters in it."])
        }
        return parts
    }
}

struct Trouble: LocalizedError {
    let text: String
    /// What the server said, as a number.
    var status = 0
    var errorDescription: String? { text }

    /// In the language of the app.
    init(text: LocalizedStringResource) { self.init(said: String(localized: text)) }
    /// Words that come from elsewhere, or are in that language already.
    init(said text: String, status: Int = 0) { (self.text, self.status) = (text, status) }
}
