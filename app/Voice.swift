import AVFoundation
import Observation
import Speech
import UIKit

/// A spoken question. Nobody has to say in which language: the recording is written down in
/// one language after the other until one fits, and if none clearly does, Claude puts
/// together from all of them what was said.
@MainActor @Observable
final class Voice {
    enum State { case off, listening, writing }
    var state = State.off
    /// How loud it was lately, from 0 to 1.
    var levels: [Double] = []
    private(set) var trouble: String?
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var meter: Task<Void, Never>?
    /// Apple writes down a minute at a time.
    private static let longest = 58.0

    func start() async {
        if CommandLine.arguments.contains("talk") { return }
        guard state == .off else { return }
        trouble = nil
        guard await AVAudioApplication.requestRecordPermission() else {
            trouble = String(localized: "Allow the microphone for Open Write in the Settings app, under Apps.")
            return
        }
        guard await Self.allowed() else {
            trouble = String(localized: "Allow speech recognition for Open Write in the Settings app, under Apps.")
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
            let file = URL.temporaryDirectory.appending(path: "question.caf")
            let recorder = try AVAudioRecorder(url: file, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ])
            recorder.isMeteringEnabled = true
            guard recorder.record(forDuration: Self.longest) else { throw Trouble(said: "") }
            self.recorder = recorder
        } catch {
            rest()
            let code = (error as NSError).code
            trouble = String(localized: "The microphone didn't start. Try again.") + (error is Trouble ? "" : " (\(code))")
            return
        }
        levels = []
        state = .listening
        meter = Task {
            while !Task.isCancelled, let recorder {
                recorder.updateMeters()
                levels = levels.suffix(119) + [min(max((Double(recorder.averagePower(forChannel: 0)) + 48) / 42, 0), 1)]
                try? await Task.sleep(for: .milliseconds(70))
            }
        }
    }

    func cancel() {
        recorder?.stop()
        rest()
        state = .off
    }

    /// Stops listening and returns what was said. `terms` are words that are likely to come up.
    func finish(_ terms: [String]) async -> String? {
        guard state == .listening, let recorder else { return nil }
        let long = recorder.currentTime
        recorder.stop()
        rest()
        state = .writing
        defer { state = .off }
        let file = recorder.url
        defer { try? FileManager.default.removeItem(at: file) }
        // It ends by itself after a minute, and then says that it took no time.
        guard long == 0 || long > 0.4 else { return nil }
        // A name that is empty or a whole sentence is no help, and may be refused.
        let terms = terms.filter { !$0.isEmpty && $0.count <= 40 }
        var heard: [(language: String, text: String, sure: Double)] = []
        var failed: Failure?, late = 0
        for (language, locale) in Self.languages {
            guard state == .writing else { return nil }
            do throws(Failure) {
                let (text, sure) = try await Self.listen(to: file, locale, terms)
                guard !text.isEmpty else { continue }
                if sure > 0.85 {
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
        guard state == .writing else { return nil }
        guard !heard.isEmpty else {
            trouble = failed?.said ?? String(localized: "I didn't catch that. Try again, or type it.")
            return nil
        }
        // The one that is surest, if nobody can choose.
        var said = heard.max { $0.sure < $1.sure }?.text ?? ""
        if heard.count > 1, let best = try? await Self.choose(heard.map { ($0.language, $0.text) }, terms) { said = best }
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
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated private static func allowed() async -> Bool {
        await withCheckedContinuation { done in SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) } }
    }

    // MARK: Writing it down

    /// The languages of this device and its keyboards, and the three of its owner.
    private static var languages: [(String, Locale)] {
        let last = UserDefaults.standard.string(forKey: "voice").map { [$0] } ?? []
        let wanted = last + Locale.preferredLanguages + UITextInputMode.activeInputModes.compactMap(\.primaryLanguage) + ["en", "ru", "he"]
        let known = SFSpeechRecognizer.supportedLocales()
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
        // What was understood so far counts, if the end doesn't come.
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        if plain { request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition } else { request.contextualStrings = Array(terms.prefix(100)) }
        final class Once: @unchecked Sendable {
            private let lock = NSLock()
            private var over = false
            private var text = ""
            func first() -> Bool { lock.withLock { defer { over = true }; return !over } }
            var so: String {
                get { lock.withLock { text } }
                set { lock.withLock { text = newValue } }
            }
        }
        let once = Once()
        let end: Result<(String, Double), Failure> = await withCheckedContinuation { done in
            let task = recognizer.recognitionTask(with: request) { result, error in
                if let result {
                    let text = result.bestTranscription.formattedString
                    if !text.isEmpty { once.so = text }
                    if result.isFinal {
                        let parts = result.bestTranscription.segments
                        let sure = parts.isEmpty ? 0 : parts.map { Double($0.confidence) }.reduce(0, +) / Double(parts.count)
                        if once.first() { done.resume(returning: .success((once.so, sure))) }
                        return
                    }
                }
                if let error, once.first() { done.resume(returning: once.so.isEmpty ? .failure(Failure(error)) : .success((once.so, 0))) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
                if once.first() {
                    task.cancel()
                    done.resume(returning: once.so.isEmpty ? .failure(.late) : .success((once.so, 0)))
                }
            }
        }
        // It has to stay until the answer is there.
        return try withExtendedLifetime(recognizer) { end }.get()
    }

    private static func choose(_ heard: [(language: String, text: String)], _ terms: [String]) async throws -> String {
        let names = Locale(identifier: "en")
        let list = heard.map { "\(names.localizedString(forLanguageCode: $0.language) ?? $0.language): \($0.text)" }.joined(separator: "\n")
        let answer = try await AI.say(Job.finding.model, """
        A student spoke a question about his handwritten notes. Speech recognisers for different languages each wrote down what they heard. He spoke one of these languages, perhaps with words of another mixed in, often English terms such as BFS. So one line is mostly right, and the others are nonsense that only sounds alike.
        Write down what he said, in the language he spoke, with the terms spelled properly. Use the other lines only where the right one has garbled a word of another language. Add nothing, answer nothing and explain nothing: reply with his words alone. If no line makes sense, reply with an empty pair of brackets: [].
        """ + (terms.isEmpty ? "" : "\nWords from his notes: " + terms.prefix(60).joined(separator: ", ")), [["type": "text", "text": list]], effort: "low", room: 2000)
        let said = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        return said == "[]" ? "" : said
    }
}
