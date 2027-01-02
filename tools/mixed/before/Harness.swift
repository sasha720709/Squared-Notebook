@testable import Apple; import Foundation; import Observation

// What try/icloud.swift needs around it, without a window. Used in the container only.
func say(_ text: String) { print("Z W " + text); fflush(stdout) }
nonisolated(unsafe) var wrong = 0
func check(_ right: Bool, _ what: @autoclosure () -> String) { if !right { wrong += 1; say("WRONG " + what()) } }

@MainActor final class Try {
    func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    /// What the program is asked to do.
    func run() async {
        for old in ["/tmp/sky", "/tmp/sky-versions", "/tmp/devices"] { try? FileManager.default.removeItem(atPath: old) }
        Lazy.begin()
        if CommandLine.arguments.contains("many") {
            let first = CommandLine.arguments.compactMap { UInt64($0) }.first ?? 1, start = Date.now, long = CommandLine.arguments.compactMap { $0.hasPrefix("for=") ? Double($0.dropFirst(4)) : nil }.first ?? 45
            var seed = first
            while start.timeIntervalSinceNow > -long { _ = await storm(seed, .storm); seed += 1 }
            say("hunt: \(seed - first) storms from \(first) on, \(wrong) things wrong")
        } else { await icloud() }
        Lazy.tell()
        say("main thread: held up for \(Lazy.longest) ms at most while iCloud was asked")
    }
}

/// The settings of a device. On Linux there is no domain of a program that could be changed as a whole.
enum Pocket {
    nonisolated(unsafe) static var keys: Set<String> = []
    static func all() -> [String: Any] {
        var all: [String: Any] = [:]
        for (key, value) in UserDefaults.standard.dictionaryRepresentation() where !(key.hasPrefix("NS") || key.hasPrefix("Apple") || key.hasPrefix("com.apple")) { all[key] = value }
        return all
    }
    static func fill(_ new: [String: Any]) {
        for key in all().keys { UserDefaults.standard.removeObject(forKey: key) }
        for (key, value) in new { UserDefaults.standard.set(value, forKey: key) }
    }
}

/// With "lazy", what came from another device is at first only a name: whoever wants it asks for it, and then it takes a
/// moment. What is read before it is here counts, and so does every question that was put on the main thread.
enum Lazy {
    nonisolated(unsafe) static let on = CommandLine.arguments.contains("lazy")
    nonisolated(unsafe) static let lock = NSLock()
    /// For each device, by its folder: which files are only a name, and since when somebody has asked for them.
    nonisolated(unsafe) static var away: [String: [String: Date?]] = [:]
    nonisolated(unsafe) static var asked = 0, again = 0, came = 0, early = 0, forgot = 0, onMain = 0, longest = 0
    static func begin() {
        DispatchQueue.main.setSpecific(key: sign, value: true)
        Brought.ask = { url in
            let start = Date()
            usleep(useconds_t(Int.random(in: 0...900)))
            lock.withLock {
                asked += 1
                if Thread.isMainThread || here() { onMain += 1; longest = max(longest, Int(Date().timeIntervalSince(start) * 1000)) }
                let place = url.deletingLastPathComponent().path, name = url.lastPathComponent
                guard let entry = away[place]?[name] else { return }
                if entry != nil { again += 1 } else { away[place]?[name] = .some(.now) }
            }
        }
        Brought.forget = { url in
            lock.withLock {
                forgot += 1
                guard on else { return }
                away[url.deletingLastPathComponent().path, default: [:]][url.lastPathComponent] = .some(nil)
            }
        }
    }
    /// The main queue runs on any thread here.
    static let sign = DispatchSpecificKey<Bool>()
    static func here() -> Bool { DispatchQueue.getSpecific(key: sign) == true }
    /// What was asked for has come by now, or some of it.
    static func arrive(_ place: String, all: Bool) {
        lock.withLock { for (name, since) in away[place] ?? [:] where since != nil && (all || Bool.random()) { away[place]?[name] = nil; came += 1 } }
    }
    static func isHere(_ url: URL) -> Bool { !on || lock.withLock { away[url.deletingLastPathComponent().path]?[url.lastPathComponent] == nil } }
    static func new(_ url: URL) { if on { lock.withLock { away[url.deletingLastPathComponent().path, default: [:]][url.lastPathComponent] = .some(nil) } } }
    static func mine(_ url: URL) { if on { lock.withLock { away[url.deletingLastPathComponent().path]?[url.lastPathComponent] = nil } } }
    static func read(_ url: URL) { if on, !isHere(url), FileManager.default.fileExists(atPath: url.path) { lock.withLock { early += 1 } } }
    static func left(_ place: String) -> Int { lock.withLock { away[place]?.count ?? 0 } }
    static func waits(_ place: String) -> Bool { lock.withLock { away[place]?.values.contains { $0 != nil } ?? false } }
    static func tell() { say("iCloud was asked \(asked) times for a file, \(again) of them again, \(came) came, \(early) were read before they were here, \(forgot) copies were given back; \(onMain) questions on the main thread") }
}

/// A PDF behind the first page of a notebook. Nobody looks into it here, but it has to be there, whole, on every device.
enum Behind {
    @MainActor static func lay(_ gadget: Gadget, _ id: UUID) {
        let data = Data((0..<3000).map { _ in UInt8.random(in: 0...255) }), name = Papers.name(data)
        try! Disk.write(data, to: Papers.file(id, name))
        gadget.store.update(id) { book in book.prints = [book.pages[0].uuidString: Print(file: name, page: 0, tall: 1.4)] }
    }
    /// What is missing or damaged on this device.
    @MainActor static func wrong(_ gadget: Gadget) -> [String] {
        gadget.store.notebooks.flatMap { book in
            (book.papers.isEmpty ? ["\(book.name) has lost its PDF"] : []) + book.papers.compactMap { paper in
                guard let data = try? Data(contentsOf: Papers.file(book.id, paper)) else { return "the PDF of \(book.name) is missing" }
                return Papers.name(data) == paper ? nil : "the PDF of \(book.name) is damaged"
            }
        }
    }
}

// Recording isn't tried here.
let AVFormatIDKey = "a", AVSampleRateKey = "b", AVNumberOfChannelsKey = "c", AVLinearPCMBitDepthKey = "d", AVLinearPCMIsFloatKey = "e", AVLinearPCMIsBigEndianKey = "f", kAudioFormatLinearPCM = 0
final class AVAudioRecorder: NSObject { init(url: URL, settings: [String: Any]) throws {}; var isMeteringEnabled = false; var isRecording = false; func prepareToRecord() -> Bool { false }; @discardableResult func record() -> Bool { false }; @discardableResult func record(forDuration: TimeInterval) -> Bool { false }; func stop() {}; func updateMeters() {}; func averagePower(forChannel: Int) -> Float { 0 }; @discardableResult func deleteRecording() -> Bool { false }; var currentTime: TimeInterval { 0 }; var url: URL { URL(fileURLWithPath: "/") } }
