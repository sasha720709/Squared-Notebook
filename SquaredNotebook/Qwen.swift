import CryptoKit
import MLX
import MLXLMCommon
import MLXVLM
import Observation
import os
import SwiftUI
import Tokenizers

/// Runs Qwen on this device: nothing leaves it, and nothing is paid.
actor Qwen {
    static let shared = Qwen()

    /// What the rest of the app is doing. A question goes before reading pages, and writing before both.
    struct Around {
        var active = true
        var open = false
        var asked = 0
        var charging = false
        /// It calculates, and what ends that.
        var working = false
        var stop: (@Sendable () -> Void)?
    }
    static let around = OSAllocatedUnfairLock(initialState: Around())
    /// Work that nobody waits for.
    @TaskLocal static var behind = false

    private var model: ModelContainer?
    private var busy = false
    private var line: [CheckedContinuation<Void, Never>] = []
    private var rest: Task<Void, Never>?

    /// One at a time: two would need twice the memory.
    private func take() async throws -> ModelContainer {
        rest?.cancel()
        if busy { await withCheckedContinuation { line.append($0) } } else { busy = true }
        do {
            if let model { return model }
            guard os_proc_available_memory() > (LocalAI.large ? 2_300_000_000 : 1_100_000_000) else { throw Trouble(text: "There isn't enough free memory for Qwen right now. Close other apps and try again.") }
            Memory.cacheLimit = (LocalAI.large ? 64 : 24) * 1024 * 1024
            let new = try await VLMModelFactory.shared.loadContainer(from: LocalAI.folder, using: Words())
            model = new
            return new
        } catch {
            give()
            throw error
        }
    }

    private func give() {
        if line.isEmpty { busy = false } else { line.removeFirst().resume() }
        Memory.clearCache()
        rest?.cancel()
        // Its memory is given back when nothing more is asked for a while.
        rest = Task {
            try? await Task.sleep(for: .seconds(45))
            if !Task.isCancelled { self.leave() }
        }
    }

    private func leave() {
        guard !busy else { return }
        model = nil
        Memory.clearCache()
    }

    /// Messages come in Claude's form, as everywhere in the app.
    static func run(_ system: [[String: Any]], _ messages: [[String: Any]], room: Int, _ piece: (String) async -> Void) async throws -> AI.Reply {
        let behind = behind
        if !behind { around.withLock { $0.asked += 1 } }
        defer { if !behind { around.withLock { $0.asked -= 1 } } }
        // It can't keep as much in mind as the large ones.
        var all: [MLXLMCommon.Chat.Message] = [.system(String(system.compactMap { $0["text"] as? String }.joined(separator: "\n\n").prefix(24_000)))]
        for message in messages {
            let parts = message["content"] as? [[String: Any]] ?? [["type": "text", "text": message["content"] as? String ?? ""]]
            let text = parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
            let images = parts.compactMap { part -> UserInput.Image? in
                guard let data = ((part["source"] as? [String: Any])?["data"] as? String).flatMap({ Data(base64Encoded: $0) }), let image = CIImage(data: data) else { return nil }
                return .ciImage(image)
            }
            all.append(message["role"] as? String == "assistant" ? .assistant(text) : .user(text, images: images))
        }
        guard all.reduce(0, { $0 + $1.images.count }) <= 4 else { throw Trouble(text: "That is too much at once for Qwen on this device. Take fewer pages, or choose another AI for this in Settings, under AI.") }
        let model = try await shared.take()
        do {
            try wait(behind)
            let session = ChatSession(model, generateParameters: GenerateParameters(maxTokens: min(room, behind ? 1500 : 3000), temperature: 0.2, topP: 0.9, repetitionPenalty: 1.05, repetitionContextSize: 64),
                                      processing: .init(maxPixels: LocalAI.large ? 1_500_000 : 800_000), additionalContext: ["enable_thinking": false])
            let (pieces, feed) = AsyncThrowingStream<String, Error>.makeStream()
            around.withLock { $0.working = true }
            let work = Task.detached {
                var trouble: Error?
                do { for try await text in session.streamResponse(to: all) { feed.yield(text) } } catch { trouble = error }
                await session.synchronize()
                around.withLock { ($0.working, $0.stop) = (false, nil) }
                feed.finish(throwing: trouble)
            }
            around.withLock { if $0.working { $0.stop = { work.cancel() } } }
            var trouble: Error?
            do {
                for try await text in pieces {
                    try Task.checkCancellation()
                    try wait(behind)
                    await piece(text)
                }
                if work.isCancelled { throw Self.away }
            } catch { trouble = error }
            work.cancel()
            await work.value
            if let trouble { throw trouble }
            await shared.give()
        } catch {
            await shared.give()
            throw error
        }
        return AI.Reply()
    }

    private static let away = Trouble(text: "Qwen works only while the app is open. Ask again.")

    /// Stops what has to stop now. Without the app in front, the system doesn't let it calculate.
    private static func wait(_ behind: Bool) throws {
        let now = around.withLock { $0 }
        guard now.active else { throw away }
        if behind, now.open || now.asked > 0 { throw Trouble(said: "Later.") }
    }

    /// The words of the model as numbers, and back.
    private struct Words: TokenizerLoader {
        func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer { Bridge(inner: try await AutoTokenizer.from(modelFolder: directory)) }
    }

    private struct Bridge: MLXLMCommon.Tokenizer {
        let inner: any Tokenizers.Tokenizer
        func encode(text: String, addSpecialTokens: Bool) -> [Int] { inner.encode(text: text, addSpecialTokens: addSpecialTokens) }
        func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String { inner.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens) }
        func convertTokenToId(_ token: String) -> Int? { inner.convertTokenToId(token) }
        func convertIdToToken(_ id: Int) -> String? { inner.convertIdToToken(id) }
        var bosToken: String? { inner.bosToken }
        var eosToken: String? { inner.eosToken }
        var unknownToken: String? { inner.unknownToken }
        func applyChatTemplate(messages: [[String: any Sendable]], tools: [[String: any Sendable]]?, additionalContext: [String: any Sendable]?) throws -> [Int] {
            try inner.applyChatTemplate(messages: messages, tools: tools, additionalContext: additionalContext)
        }
    }
}

/// What the AI does in the app. For each, the user can choose the model that does it.
enum Job: String, CaseIterable, Identifiable {
    case reading, naming, finding, answers, organizing, typing
    var id: String { rawValue }

    var title: String { String(localized: label) }
    private var label: LocalizedStringResource {
        switch self {
        case .reading: "Reading pages"
        case .naming: "Naming quick notes"
        case .finding: "Finding things"
        case .answers: "Answering questions"
        case .organizing: "Organizing"
        case .typing: "Typing pages in LaTeX"
        }
    }

    /// How well Qwen does it.
    var fit: String {
        guard LocalAI.large else {
            return switch self {
            case .reading: String(localized: "Weak. It misreads much handwriting, above all in Hebrew.")
            case .naming: String(localized: "Fair.")
            case .finding: String(localized: "Fair in a small library.")
            case .answers: String(localized: "Weak. Fine for short questions about words, often wrong in maths.")
            case .organizing, .typing: String(localized: "Not good enough.")
            }
        }
        return switch self {
        case .reading: String(localized: "Good for clear handwriting. Hebrew in cursive may go wrong.")
        case .naming: String(localized: "Good.")
        case .finding: String(localized: "Good in a small library.")
        case .answers: String(localized: "Basic. It can be wrong in maths and sound sure.")
        case .organizing: String(localized: "Weak. Look at what it has changed; you can undo it.")
        case .typing: String(localized: "Weak. Expect mistakes in formulas.")
        }
    }

    /// Holds the model that was chosen for this job alone. Older builds, and the answers still, keep here whether
    /// it is done on this device.
    var key: String { "job." + rawValue }
    /// Holds the model for all jobs but the answers. Without one, each job takes what suits it.
    static let rest = "job.rest"

    /// The model that was chosen for this job alone, if it can work right now.
    var own: String? {
        guard self != .answers else { return nil }
        let kept = UserDefaults.standard.object(forKey: key)
        return Self.able(kept as? String ?? (kept as? Bool == true ? Model.qwen.id : nil))
    }

    static func able(_ id: String?) -> String? {
        guard let id, !id.isEmpty else { return nil }
        return Provider(rawValue: Helper.of(id).rawValue).map { Key.saved($0) != nil } ?? LocalAI.ready ? id : nil
    }

    /// What the user has chosen for it, alone or with the others.
    private var picked: String? { self == .answers ? nil : own ?? Self.able(UserDefaults.standard.string(forKey: Self.rest)) }

    /// Done on this device.
    var local: Bool {
        guard LocalAI.ready else { return false }
        if let picked { return picked == Model.qwen.id }
        return Key.saved == nil || (UserDefaults.standard.object(forKey: key) as? Bool ?? (self == .reading && LocalAI.large || self == .naming))
    }

    /// The model for this job alone. Nothing means the one for everything else.
    func choose(_ model: String) {
        if model.isEmpty { UserDefaults.standard.removeObject(forKey: key) } else { UserDefaults.standard.set(model, forKey: key) }
    }

    @MainActor func set(local: Bool) {
        UserDefaults.standard.set(local, forKey: key)
        AppSign.follow()
    }

    var ready: Bool { LocalAI.ready || Key.saved != nil }
    var name: String { ready ? helper.name : "AI" }
    var helper: Helper { picked.map(Helper.of) ?? (local ? .qwen : Provider.current.helper) }
    /// The picture of its sign.
    var sign: String { helper.sign }
    var model: Model {
        if local { return .qwen }
        if let picked {
            let all = Model.all(Provider(rawValue: Helper.of(picked).rawValue) ?? .claude)
            return all.first { $0.id == picked } ?? all[0]
        }
        return switch self {
        case .reading, .naming, .finding: .small
        case .answers, .organizing: .chosen
        case .typing: .best
        }
    }
}

/// Those who can work for the app: whoever there is a key for, and the one on this device.
enum Helper: String, CaseIterable, Identifiable {
    case claude, gemini, deepseek, kimi, qwen
    var id: String { rawValue }
    var name: String { Provider(rawValue: rawValue)?.name ?? "Qwen" }
    /// The picture of its sign.
    /// The App Store's version is built without the companies' signs, which need their permission. It has the app's own,
    /// and so have DeepSeek and Kimi everywhere.
    var sign: String { Self.signs ? ["claude": "Mark", "gemini": "Gemini", "qwen": "Qwen"][rawValue] ?? "Own" : "Own" }
    private static let signs = UIImage(named: "Mark") != nil

    /// Whose model it is.
    static func of(_ model: String) -> Helper { model == Model.qwen.id ? .qwen : model.hasPrefix("claude") ? .claude : model.hasPrefix("deepseek") ? .deepseek : model.hasPrefix("kimi") ? .kimi : .gemini }

    static var able: [Helper] {
        allCases.filter { one in Provider(rawValue: one.rawValue).map { Key.saved($0) != nil } ?? LocalAI.ready }
    }

    /// The one that answers. Any other also becomes the one that does whatever isn't done on this device.
    @MainActor static var answers: Helper {
        get { Job.answers.helper }
        set {
            if newValue != .qwen { UserDefaults.standard.set(newValue.rawValue, forKey: "provider") }
            Job.answers.set(local: newValue == .qwen)
        }
    }

    @MainActor static func answer(with model: String) {
        let one = of(model)
        if let provider = Provider(rawValue: one.rawValue) { UserDefaults.standard.set(model, forKey: provider.chosen) }
        answers = one
    }
}

/// Lets a view follow who does a job, which can change in the settings at any time.
@propertyWrapper struct Doer: DynamicProperty {
    private let job: Job
    @AppStorage("provider") private var provider = ""
    @AppStorage("keys") private var keys = 0
    @AppStorage("qwen.ready") private var here = false
    @AppStorage("model") private var claude = ""
    @AppStorage("gemini.model") private var gemini = ""
    @AppStorage("deepseek.model") private var deepseek = ""
    @AppStorage("kimi.model") private var kimi = ""
    @AppStorage(Job.rest) private var rest = ""
    @AppStorage private var local: Bool?
    @AppStorage private var own: String?

    init(_ job: Job) {
        self.job = job
        _local = AppStorage(job.key)
        _own = AppStorage(job.key)
    }

    var wrappedValue: Job {
        // Read, so that the view is drawn again when one of them changes.
        _ = (provider, keys, here, claude, gemini, deepseek, kimi, rest, local, own)
        return job
    }
}

/// Brings Qwen onto this device and takes it away again.
@MainActor @Observable
final class LocalAI {
    static let shared = LocalAI()
    nonisolated static let folder = URL.applicationSupportDirectory.appending(path: "Qwen")
    /// Devices with 4 GB of memory can only hold the small one.
    nonisolated static let large = ProcessInfo.processInfo.physicalMemory > 5_500_000_000
    nonisolated private static let place = large ? "mlx-community/Qwen3.5-2B-MLX-4bit" : "mlx-community/Qwen3.5-0.8B-MLX-4bit"
    nonisolated static let name = large ? "Qwen3.5 2B" : "Qwen3.5 0.8B"
    nonisolated static let gigabytes = large ? 1.7 : 0.6
    static var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }
    nonisolated private static let mark = "qwen.ready"
    nonisolated static var ready: Bool { UserDefaults.standard.bool(forKey: mark) }
    /// With less memory the system would close the app.
    nonisolated static let fits = ProcessInfo.processInfo.physicalMemory > 3_400_000_000 && MTLCreateSystemDefaultDevice()?.supportsFamily(.apple7) == true

    enum State: Equatable { case away, coming(Double), checking, here }
    private(set) var state: State = LocalAI.ready ? .here : .away
    var trouble: String?
    @ObservationIgnored private var work: Task<Void, Never>?

    private struct Whole: Decodable { let sha: String }
    private struct File: Decodable {
        struct Large: Decodable { let oid: String }
        let path: String
        let size: Int64
        let lfs: Large?
    }

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { _ in
            Qwen.around.withLock { $0.active = false }
        }
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in
            // The system closes an app that goes on calculating with the graphics chip behind others: it has to be over.
            let stop = Qwen.around.withLock { $0.stop }, end = Date.now + 2.5
            stop?()
            while Qwen.around.withLock({ $0.working }), Date.now < end { Thread.sleep(forTimeInterval: 0.02) }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in Qwen.around.withLock { $0.active = true } }
        UIDevice.current.isBatteryMonitoringEnabled = true
        charge()
        center.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { LocalAI.shared.charge() } }
    }

    private func charge() {
        let on = [.charging, .full].contains(UIDevice.current.batteryState)
        Qwen.around.withLock { $0.charging = on }
    }

    /// Whether pages may be read now. Many of them only while the device is charging.
    nonisolated static func quiet(_ pages: Int) -> Bool {
        let now = Qwen.around.withLock { $0 }, info = ProcessInfo.processInfo
        guard now.active, !now.open, now.asked == 0, !info.isLowPowerModeEnabled, info.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else { return false }
        return pages <= 20 || now.charging
    }

    func get() {
        guard work == nil else { return }
        trouble = nil
        state = .coming(0)
        UIApplication.shared.isIdleTimerDisabled = true
        work = Task {
            do {
                try await fetch()
                UserDefaults.standard.set(true, forKey: Self.mark)
                state = .here
                AppSign.follow()
            } catch {
                state = .away
                if !Task.isCancelled { trouble = (error as? Trouble)?.text ?? String(localized: "The download stopped. Try again: it goes on where it was.") }
            }
            UIApplication.shared.isIdleTimerDisabled = false
            work = nil
        }
    }

    func stop() { work?.cancel() }

    func remove() {
        UserDefaults.standard.set(false, forKey: Self.mark)
        try? FileManager.default.removeItem(at: Self.folder)
        state = .away
        AppSign.follow()
    }

    private func fetch() async throws {
        var folder = Self.folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        let whole: Whole = try await ask("https://huggingface.co/api/models/\(Self.place)")
        let list: [File] = try await ask("https://huggingface.co/api/models/\(Self.place)/tree/\(whole.sha)")
        let files = list.filter { file in !file.path.contains("/") && [".json", ".safetensors", ".jinja", ".txt"].contains { file.path.hasSuffix($0) } }
        guard files.contains(where: { $0.path.hasSuffix(".safetensors") }) else { throw Trouble(text: "Qwen isn't where it should be. Try again later.") }
        let total = files.reduce(0) { $0 + $1.size }
        if let free = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage, free < total + 1_000_000_000 {
            throw Trouble(text: "There isn't enough free storage. Qwen needs about \(Self.large ? 3 : 2) GB.")
        }
        var done: Int64 = 0
        for file in files {
            let here = folder.appending(path: file.path), size = (try? FileManager.default.attributesOfItem(atPath: here.path))?[.size] as? Int64
            if size != file.size {
                let before = done
                let new = try await load(URL(string: "https://huggingface.co/\(Self.place)/resolve/\(whole.sha)/\(file.path)")!) { self.state = .coming(Double(before + $0) / Double(max(total, 1))) }
                if let sum = file.lfs?.oid {
                    state = .checking
                    guard await Task.detached(operation: { Self.sum(new) }).value == sum else {
                        try? FileManager.default.removeItem(at: new)
                        throw Trouble(text: "The download was damaged. Try again.")
                    }
                }
                try? FileManager.default.removeItem(at: here)
                try FileManager.default.moveItem(at: new, to: here)
            }
            done += file.size
            state = .coming(Double(done) / Double(max(total, 1)))
        }
    }

    private func ask<Answer: Decodable>(_ address: String) async throws -> Answer {
        let (data, reply) = try await URLSession.shared.data(from: URL(string: address)!)
        guard (reply as? HTTPURLResponse)?.statusCode == 200 else { throw Trouble(text: "The place Qwen comes from doesn't answer. Try again later.") }
        return try JSONDecoder().decode(Answer.self, from: data)
    }

    /// What came of a large file before the connection was lost.
    @ObservationIgnored private var part: (URL, Data)?

    /// Brings one file. When the connection is lost, it goes on from there.
    private func load(_ from: URL, _ far: @escaping (Int64) -> Void) async throws -> URL {
        for turn in 0..<6 {
            let watch = Watch(), rest = part?.0 == from ? part?.1 : nil
            part = nil
            let task = Task { () throws -> URL in
                let (file, reply) = if let rest { try await URLSession.shared.download(resumeFrom: rest, delegate: watch) } else { try await URLSession.shared.download(from: from, delegate: watch) }
                guard [200, 206].contains((reply as? HTTPURLResponse)?.statusCode ?? 0) else { throw Trouble(text: "The place Qwen comes from doesn't answer. Try again later.") }
                // The system takes its own file away.
                let mine = URL.temporaryDirectory.appending(path: UUID().uuidString)
                try FileManager.default.moveItem(at: file, to: mine)
                return mine
            }
            let ticking = Task { while !Task.isCancelled { far(watch.received); try? await Task.sleep(for: .seconds(0.3)) } }
            defer { ticking.cancel() }
            do {
                return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            } catch let error as URLError {
                if let data = error.downloadTaskResumeData { part = (from, data) }
                try Task.checkCancellation()
                if turn == 5 { throw error }
                try await Task.sleep(for: .seconds(Double(turn) * 2 + 1))
            }
        }
        throw URLError(.networkConnectionLost)
    }

    private final class Watch: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let task = OSAllocatedUnfairLock<URLSessionTask?>(uncheckedState: nil)
        var received: Int64 { task.withLockUnchecked { $0?.countOfBytesReceived ?? 0 } }
        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) { self.task.withLockUnchecked { $0 = task } }
    }

    nonisolated private static func sum(_ file: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return "" }
        defer { try? handle.close() }
        var hash = SHA256()
        while autoreleasepool(invoking: {
            guard let data = try? handle.read(upToCount: 8_000_000), !data.isEmpty else { return false }
            hash.update(data: data)
            return true
        }) {}
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Qwen in the settings: what it can do, the download, and who does what.
struct LocalSettings: View {
    @Environment(Reading.self) private var reading
    @State private var local = LocalAI.shared
    @State private var removing = false

    private var device: String { LocalAI.device }

    var body: some View {
        Form {
            Section {
                switch local.state {
                case .away:
                    Button("Download Qwen, \(LocalAI.gigabytes.formatted()) GB") { local.get() }.disabled(!LocalAI.fits)
                case .coming(let part):
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressView(value: min(part, 1))
                        Text("\(Int(part * 100)) %").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Button("Stop", role: .destructive) { local.stop() }
                case .checking:
                    HStack(spacing: 12) { ProgressView(); Text("Checking the download") }
                case .here:
                    LabeledContent("Qwen") { Text("On this \(device)") }
                    Button("Delete it from this \(device)", role: .destructive) { removing = true }
                }
                if let trouble = local.trouble { Text(trouble).foregroundStyle(.red) }
            } footer: {
                Text(!LocalAI.fits ? String(localized: "This \(device) doesn't have enough memory for it.")
                    : String(localized: "A small AI that works on your \(device) itself: free, without a key, and also offline. Your pages don't leave the \(device). Keep the app open while it downloads.")
                    + (LocalAI.large ? "" : "\n\n" + String(localized: "This \(device) has 4 GB of memory, so it gets the smaller Qwen. It makes more mistakes than the one for newer devices, above all with handwriting and in Hebrew.")))
            }
            Section {
                ForEach(Job.allCases) { job in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(job.title)
                        Text(job.fit).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("What it is good and bad at") } footer: {
                Text((Key.saved == nil ? String(localized: "Claude and Gemini do all of this better. You can add a key for one of them at any time, and then choose who does what.") : String(localized: "\(Provider.current.name) does all of this better, and costs money. Who does what is chosen under AI."))
                    + " " + String(localized: "To save the battery, Qwen reads pages only when no notebook is open, and more than 20 at once only while the \(device) is charging.") + "\n\n" + String(localized: "\(LocalAI.name) by Alibaba Cloud, under the Apache 2.0 licence."))
            }
        }
        .navigationTitle("AI on this \(device)").navigationBarTitleDisplayMode(.inline)
        .alert("Delete Qwen?", isPresented: $removing) {
            Button("Delete", role: .destructive) { local.remove() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("What it has read stays. You can download it again.") }
        .onChange(of: local.state) { if local.state == .here { Task { await reading.read() } } }
    }
}
