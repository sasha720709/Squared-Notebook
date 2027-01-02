import AVFoundation
import Observation
import Speech
import UIKit

/// A spoken question. Nobody has to say in which language: the recording is written down in
/// one language after the other until one fits, and if none clearly does, Claude puts
/// together from all of them what was said. The language spoken last is written down while
/// somebody still speaks, so that it is there soon after the last word.
@MainActor @Observable
final class Voice {
    enum State { case off, listening, writing }
    var state = State.off
    /// How loud it was lately, from 0 to 1.
    var levels: [Double] = []
    private(set) var trouble: String?
    /// The one that has listened last.
    private weak static var last: Voice?
    @ObservationIgnored private var recording: Recording?
    @ObservationIgnored private var early: (language: String, hearing: Hearing)?
    /// Goes up with every start and every cancel: a start that was called off on its way must not begin to listen.
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var starting = false
    @ObservationIgnored private var meter: Task<Void, Never>?
    /// Apple writes down a minute at a time.
    nonisolated private static let longest = 58.0
    /// Shorter than that and without a sound, somebody only rested the finger on the button.
    private static let brief = 1.2

    /// `terms` are words that are likely to come up.
    func start(_ terms: [String] = []) async {

        if CommandLine.arguments.contains("talk") {
            guard CommandLine.arguments.contains("touch") else { return }
            try? await Task.sleep(for: .milliseconds(120))
            (state, levels) = (.listening, [0.4, 0.6, 0.5])
            return
        }
        guard state == .off else { return }
        // There is one microphone for all.
        if let other = Self.last, other !== self, other.state == .listening { other.cancel() }
        Self.last = self
        turn += 1
        let mine = turn
        // One that was called off a moment ago has to let go of the microphone first.
        while starting { try? await Task.sleep(for: .milliseconds(20)) }
        guard mine == turn, state == .off else { return }
        (trouble, starting) = (nil, true)
        defer { starting = false }
        guard await AVAudioApplication.requestRecordPermission() else {
            trouble = String(localized: "Allow the microphone for Open Write in the Settings app, under Apps.")
            return
        }
        guard await Self.allowed() else {
            trouble = String(localized: "Allow speech recognition for Open Write in the Settings app, under Apps.")
            return
        }
        _ = await Studio.system { Self.known.count }
        guard mine == turn else { return }
        let first = Self.languages.first, live = first.flatMap { Self.live($0.1, Self.useful(terms)) }
        do {
            let recording = try await Recording.begin(live?.request, longest: Self.longest)
            guard mine == turn else {
                recording.end()
                live?.hearing.cancel()
                rest()
                return
            }
            self.recording = recording
        } catch {
            live?.hearing.cancel()
            rest()
            guard mine == turn else { return }
            let code = (error as NSError).code
            trouble = String(localized: "The microphone didn't start. Try again.") + (error is Trouble ? "" : " (\(code))")
            return
        }
        early = if let first, let live { (first.0, live.hearing) } else { nil }
        levels = []
        state = .listening
        meter = Task {
            while !Task.isCancelled, let recording {
                levels = levels.suffix(119) + [min(max((recording.loud + 48) / 42, 0), 1)]
                try? await Task.sleep(for: .milliseconds(70))
            }
        }
    }

    func cancel() {
        turn += 1
        recording?.end()
        early?.hearing.cancel()
        early = nil
        if let file = recording?.url { try? FileManager.default.removeItem(at: file) }
        if recording != nil { rest() }
        state = .off
    }

    /// Stops listening and returns what was said. `terms` are words that are likely to come up.
    func finish(_ terms: [String]) async -> String? {

        if CommandLine.arguments.contains("talk") { defer { state = .off }; return state == .listening ? "Where is Optics?" : nil }
        guard state == .listening, let recording else { return nil }
        let long = recording.end(), quiet = recording.quiet, early = self.early, mine = turn
        self.early = nil
        rest()
        state = .writing
        // Called off meanwhile, it may be listening again by now: then this one has nothing to say any more.
        defer { if mine == turn { state = .off } }
        defer { early?.hearing.cancel() }
        let file = recording.url
        defer { try? FileManager.default.removeItem(at: file) }
        guard long > 0.4 else {
            // It was on, and nothing came from it.
            if long == 0 { trouble = String(localized: "The microphone didn't start. Try again.") }
            return nil
        }
        if quiet, long < Self.brief { return nil }
        let terms = Self.useful(terms)
        var heard: [(language: String, text: String, sure: Double)] = []
        var failed: Failure?, late = 0
        for (language, locale) in Self.languages {
            guard mine == turn else { return nil }
            do throws(Failure) {
                var said: (String, Double)?
                // It was listening all the while. If that went wrong, the recording is still there.
                let live = early?.language == language
                if live, let early {
                    let end = await early.hearing.end(within: 5)
                    if case .failure(.silence) = end, quiet { continue }
                    said = try? end.get()
                    // Something could be heard, so it is worth a second try with the recording.
                    if said?.0.isEmpty == true { said = nil }
                }
                if said == nil { said = try await Self.listen(to: file, locale, terms) }
                guard let (text, sure) = said, !text.isEmpty else { continue }
                // People mostly go on in the language they spoke last.
                if sure > (live ? 0.7 : 0.85) {
                    heard = [(language, text, sure)]
                    break
                }
                heard.append((language, text, sure))
            } catch {
                if error != .silence { failed = error }
                if error == .late { late += 1 }
                // The next language would fail in the same way, and take as long.
                if error == .off || late == 2 { break }
            }
        }
        guard mine == turn else { return nil }
        guard !heard.isEmpty else {
            // After a moment in which nobody has said a word, there is nothing to complain about.
            if failed != nil || long >= Self.brief { trouble = failed?.said ?? String(localized: "I didn't catch that. Try again, or type it.") }
            return nil
        }
        // The one that is surest, if nobody can choose.
        var said = heard.max { $0.sure < $1.sure }?.text ?? ""
        if heard.count > 1, let best = try? await Self.choose(heard.map { ($0.language, $0.text) }, terms) { said = best }
        guard mine == turn else { return nil }
        guard !said.isEmpty else {
            trouble = String(localized: "I didn't catch that. Try again, or type it.")
            return nil
        }
        // The language of this one is tried first the next time.
        UserDefaults.standard.set(Self.language(of: said), forKey: "voice")
        return said
    }

    private func rest() {
        meter?.cancel()
        recording = nil
        Recording.rest()
    }

    nonisolated private static func allowed() async -> Bool {
        await withCheckedContinuation { done in SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) } }
    }

    // MARK: Writing it down

    /// A name that is empty or a whole sentence is no help, and may be refused.
    private static func useful(_ terms: [String]) -> [String] { terms.filter { !$0.isEmpty && $0.count <= 40 } }

    /// What Apple can write down. The system is asked once, as it takes a moment.
    nonisolated private static let known = SFSpeechRecognizer.supportedLocales()

    /// The languages of this device and its keyboards, and the three of its owner.
    private static var languages: [(String, Locale)] {
        let last = UserDefaults.standard.string(forKey: "voice").map { [$0] } ?? []
        let wanted = last + Locale.preferredLanguages + UITextInputMode.activeInputModes.compactMap(\.primaryLanguage) + ["en", "ru", "he"]
        let usual = ["en": "en-US", "ru": "ru-RU", "he": "he-IL"]
        var all: [(String, Locale)] = []
        for name in wanted {
            guard let language = Locale(identifier: name).language.languageCode?.identifier, !all.contains(where: { $0.0 == language }) else { continue }
            let locales = known.filter { $0.language.languageCode?.identifier == language }
            if let locale = locales.first(where: { $0.identifier(.bcp47) == usual[language] }) ?? locales.min(by: { $0.identifier < $1.identifier }) { all.append((language, locale)) }
        }
        return Array(all.prefix(4))
    }

    private static func language(of text: String) -> String {
        func count(_ range: ClosedRange<UInt32>) -> Int { text.unicodeScalars.filter { range.contains($0.value) }.count }
        let hebrew = count(0x5D0...0x5EA), russian = count(0x400...0x4FF), latin = count(0x41...0x7A)
        return hebrew > max(russian, latin / 2) ? "he" : russian > latin / 2 ? "ru" : "en"
    }

    /// Why nothing was written down.
    private enum Failure: Error, Equatable {
        /// Nothing was said that this language knows.
        case silence
        /// Dictation is switched off in the settings of the device, and Apple's recognition with it.
        case off
        /// No answer in time.
        case late
        case other(String)

        init(_ error: any Error) {
            let error = error as NSError
            switch (error.domain, error.code) {
            case ("kAFAssistantErrorDomain", 1110): self = .silence
            case ("kLSRErrorDomain", 201): self = .off
            default: self = .other("\(error.domain) \(error.code)")
            }
        }

        var said: String {
            switch self {
            case .silence: String(localized: "I didn't catch that. Try again, or type it.")
            case .off: String(localized: "Switch on Dictation in the Settings app, under General, Keyboard. Without it nothing can be written down.")
            case .late: String(localized: "Apple's speech recognition doesn't answer. Check the connection and try again.")
            case .other(let code): String(localized: "Apple's speech recognition doesn't answer. Check the connection and try again.") + " (\(code))"
            }
        }
    }

    /// If it fails, once more in the plainest way: without the names, and on the device where that is possible.
    private static func listen(to file: URL, _ locale: Locale, _ terms: [String]) async throws(Failure) -> (String, Double) {
        do throws(Failure) { return try await write(file, locale, terms, plain: false) } catch {
            guard case .other = error else { throw error }
            return try await write(file, locale, terms, plain: true)
        }
    }

    /// One language at a time: a second one would stop the first.
    private static func write(_ file: URL, _ locale: Locale, _ terms: [String], plain: Bool) async throws(Failure) -> (String, Double) {
        guard let recognizer = SFSpeechRecognizer(locale: locale) else { throw .silence }
        guard recognizer.isAvailable || recognizer.supportsOnDeviceRecognition else { throw .other("\(locale.identifier) unavailable") }
        let request = SFSpeechURLRecognitionRequest(url: file)
        prepare(request, terms, plain: plain, recognizer)
        return try await Hearing(recognizer, request).end(within: 12).get()
    }

    private static func prepare(_ request: SFSpeechRecognitionRequest, _ terms: [String], plain: Bool, _ recognizer: SFSpeechRecognizer) {
        // What was understood so far counts, if the end doesn't come.
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        if plain { request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition } else { request.contextualStrings = Array(terms.prefix(100)) }
    }

    /// Written down while it is said. Nil if that language can't be asked now.
    private static func live(_ locale: Locale, _ terms: [String]) -> (request: SFSpeechAudioBufferRecognitionRequest, hearing: Hearing)? {
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else { return nil }
        let request = SFSpeechAudioBufferRecognitionRequest()
        prepare(request, terms, plain: false, recognizer)
        return (request, Hearing(recognizer, request))
    }

    /// One recognition on its way.
    nonisolated private final class Hearing: @unchecked Sendable {
        private let lock = NSLock()
        private var text = "", over: Result<(String, Double), Failure>?, waits: CheckedContinuation<Result<(String, Double), Failure>, Never>?
        private var task: SFSpeechRecognitionTask?
        /// It has to stay until the answer is there.
        private let recognizer: SFSpeechRecognizer

        init(_ recognizer: SFSpeechRecognizer, _ request: SFSpeechRecognitionRequest) {
            self.recognizer = recognizer
            task = recognizer.recognitionTask(with: request) { [self] result, error in
                if let result {
                    let text = result.bestTranscription.formattedString
                    if !text.isEmpty { lock.withLock { self.text = text } }
                    if result.isFinal {
                        let parts = result.bestTranscription.segments
                        return done(nil, parts.isEmpty ? 0 : parts.map { Double($0.confidence) }.reduce(0, +) / Double(parts.count))
                    }
                }
                if let error { done(Failure(error)) }
            }
        }

        /// What was understood so far counts more than why it ended.
        private func done(_ failure: Failure?, _ sure: Double = 0) {
            let (waiting, end) = lock.withLock {
                let end = over ?? (text.isEmpty && failure != nil ? .failure(failure!) : .success((text, sure)))
                defer { (over, waits) = (end, nil) }
                return (waits, end)
            }
            waiting?.resume(returning: end)
        }

        func end(within seconds: Double) async -> Result<(String, Double), Failure> {
            await withCheckedContinuation { waiting in
                let end = lock.withLock {
                    if over == nil { waits = waiting }
                    return over
                }
                if let end { return waiting.resume(returning: end) }
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [self] in
                    guard lock.withLock({ over == nil }) else { return }
                    done(.late)
                    task?.cancel()
                }
            }
        }

        func cancel() { task?.cancel() }
    }

    /// The microphone: into a file, and to the one who writes it down meanwhile.
    nonisolated private final class Recording: @unchecked Sendable {
        let url = URL.temporaryDirectory.appending(path: "question-\(UUID().uuidString).caf")
        private let lock = NSLock()
        private var engine: AVAudioEngine?, file: AVAudioFile?, live: SFSpeechAudioBufferRecognitionRequest?, long = 0.0, power = -160.0, most = -160.0
        /// How loud it is now, in decibels.
        var loud: Double { lock.withLock { power } }
        /// Nothing in it was as loud as somebody who speaks to the device.
        var quiet: Bool { lock.withLock { most < -45 } }

        /// The microphone is woken and let go here, one after the other. Not on the main thread: both take a moment, with
        /// headphones more than that, and everything would stand still.
        private static let line = DispatchQueue(label: "microphone", qos: .userInitiated)

        static func begin(_ live: SFSpeechAudioBufferRecognitionRequest?, longest: Double) async throws -> Recording {
            try await withCheckedThrowingContinuation { done in line.async { done.resume(with: Result { try Self.begun(live, longest) }) } }
        }

        private static func begun(_ live: SFSpeechAudioBufferRecognitionRequest?, _ longest: Double) throws -> Recording {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            // Or nobody would feel that it listens now.
            try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try session.setActive(true)
            let one = Recording(), engine = AVAudioEngine(), input = engine.inputNode, format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw Trouble(said: "") }
            (one.engine, one.file, one.live) = (engine, try AVAudioFile(forWriting: one.url, settings: format.settings), live)
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak one] buffer, _ in one?.take(buffer, longest) }
            engine.prepare()
            do { try engine.start() } catch {
                input.removeTap(onBus: 0)
                throw error
            }
            return one
        }

        private func take(_ buffer: AVAudioPCMBuffer, _ longest: Double) {
            lock.withLock {
                guard let file, long < longest else { return }
                long += Double(buffer.frameLength) / buffer.format.sampleRate
                try? file.write(from: buffer)
                live?.append(buffer)
                guard let wave = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
                let sum = (0..<Int(buffer.frameLength)).reduce(0.0) { $0 + Double(wave[$1] * wave[$1]) }
                power = 10 * log10(max(sum / Double(buffer.frameLength), 1e-16))
                // Waking up, the microphone may crackle.
                if long > 0.15 { most = max(most, power) }
            }
        }

        /// How many seconds were said.
        @discardableResult func end() -> Double {
            let (long, engine) = lock.withLock {
                live?.endAudio()
                defer { (self.engine, file, live) = (nil, nil, nil) }
                return (self.long, self.engine)
            }
            Self.line.async {
                engine?.inputNode.removeTap(onBus: 0)
                engine?.stop()
            }
            return long
        }

        static func rest() { line.async { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) } }
    }

    private static func choose(_ heard: [(language: String, text: String)], _ terms: [String]) async throws -> String {
        let names = Locale(identifier: "en")
        let list = heard.map { "\(names.localizedString(forLanguageCode: $0.language) ?? $0.language): \($0.text)" }.joined(separator: "\n")
        let answer = try await AI.say(Job.finding.model, """
        A student said something while working on his handwritten notes: a question about them, or words that are to be written there. Speech recognisers for different languages each wrote down what they heard. He spoke one of these languages, perhaps with words of another mixed in, often English terms such as BFS. So one line is mostly right, and the others are nonsense that only sounds alike.
        Write down what he said, in the language he spoke, with the terms spelled properly. Use the other lines only where the right one has garbled a word of another language. Add nothing, answer nothing, explain nothing, and make no question of what is none: reply with his words alone. If no line makes sense, reply with an empty pair of brackets: [].
        """ + (terms.isEmpty ? "" : "\nWords from his notes: " + terms.prefix(60).joined(separator: ", ")), [["type": "text", "text": list]], effort: "low", room: 2000)
        let said = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        return said == "[]" ? "" : said
    }
}
