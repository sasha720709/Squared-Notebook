import SwiftUI

/// Counts how the app is used, for https://stats.open-write.app (the folder `stats`): how many people open it, whether
/// they come back, and which features they use. What is sent has no name and no number of a person, a device or an
/// installation, and nothing that was written, asked or called. The server only adds it to sums.
///
/// Because nobody has a number, this device remembers what only it can know: when it began, and what it has said
/// already today, this week and this month. A feature is said once a day, however often it is used.
@MainActor
enum Tally {
    static let key = "tally"
    /// How it is told before anything is counted.
    static let words = LocalizedStringResource("Open Write counts which features are used, without your name or an ID, and never what you write. You can switch it off in Settings.")
    /// Nothing is counted before the user has read that it is: on the welcome screen, in the news or in a question.
    private static let toldKey = "tally.told"
    static var told: Bool { UserDefaults.standard.bool(forKey: toldKey) }
    private static var on: Bool { told && UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    /// What is said about one day. The names are those that `stats/src/index.js` knows.
    private struct Word: Codable {
        var v = 1
        let day: String
        /// How many days ago it began. Nil for those who were here before anything was counted.
        var age: Int?
        var test: Bool?
        var open: Bool?, week: Bool?, month: Bool?, stay: Bool?
        var device: String?, version: String?, system: String?, language: String?
        var use: Set<String> = [], `try`: Set<String> = [], steps: Set<String> = []
        var empty: Bool { open == nil && use.isEmpty && steps.isEmpty }
    }

    private struct Memory: Codable {
        /// The first day, unless somebody was here before.
        var born: Date?
        /// The last day it was opened, and on how many it was.
        var last: Date?
        var days = 0
        /// The last week of its life in which it was opened.
        var week: Int?
        var used: Set<String> = [], tried: Set<String> = [], steps: Set<String> = []
        /// Not sent yet.
        var words: [Word] = []
    }

    private static var memory = UserDefaults.standard.data(forKey: "tally.memory").flatMap { try? JSONDecoder().decode(Memory.self, from: $0) } ?? Memory() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(memory), forKey: "tally.memory") }
    }
    /// Until then it is the same day.
    private static var midnight = Date.distantPast
    private static var sending = false

    private static let calendar: Calendar = { var one = Calendar(identifier: .iso8601); one.timeZone = .current; return one }()
    private static func name(_ day: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", locale: Locale(identifier: "en_US_POSIX"), parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    private static func age(_ day: Date) -> Int? { memory.born.flatMap { calendar.dateComponents([.day], from: $0, to: day).day }.map { max($0, 0) } }

    /// The user has read it. `new` if they have just begun.
    static func tell(new: Bool = false) {
        guard !told else { return }
        if new { memory.born = calendar.startOfDay(for: .now) }
        UserDefaults.standard.set(true, forKey: toldKey)
        opened()
    }

    static func turn(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: key)
        // What was waiting isn't sent any more either.
        if on { opened() } else { memory.words = [] }
    }

    /// The app is on the screen.
    static func opened() {
        guard on else { return }
        today()
        send()
    }

    /// It was left: a little time to say what was used.
    static func left() {
        guard on, !memory.words.isEmpty else { return }
        var rest = UIBackgroundTaskIdentifier.invalid
        let end = { UIApplication.shared.endBackgroundTask(rest); rest = .invalid }
        rest = UIApplication.shared.beginBackgroundTask { end() }
        send { if rest != .invalid { end() } }
    }

    /// Something was used. This is called with every stroke, so it is over at once when it was said already today.
    static func did(_ what: String) {
        guard on else { return }
        if Date.now >= midnight { today() }
        guard !memory.used.contains(what) else { return }
        add {
            $0.use.insert(what)
            if !memory.tried.contains(what) { $0.try.insert(what) }
            if made.contains(what), !memory.steps.contains("made") { $0.steps.insert("made") }
        }
        memory.used.insert(what)
        memory.tried.insert(what)
        if made.contains(what) { memory.steps.insert("made") }
    }

    /// With these somebody has begun to do something of their own.
    private static let made: Set = ["write", "highlight", "ask", "talk", "pdf", "photo", "scan", "paste", "type", "canvas", "goodnotes"]

    /// The first time on a day.
    private static func today() {
        let day = calendar.startOfDay(for: .now)
        midnight = calendar.date(byAdding: .day, value: 1, to: day) ?? .distantFuture
        // The clock may have been set back.
        if let last = memory.last, day <= last { return }
        let last = memory.last, age = age(day)
        memory.used = []
        memory.days += 1
        let life = age.map { $0 / 7 }, days = memory.days
        add {
            $0.open = true
            if last.map({ calendar.isDate($0, equalTo: day, toGranularity: .weekOfYear) }) != true { $0.week = true }
            if last.map({ calendar.isDate($0, equalTo: day, toGranularity: .month) }) != true { $0.month = true }
            if let life, life != memory.week { $0.stay = true }
            $0.device = Phone.here ? "iphone" : "ipad"
            $0.version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            $0.system = UIDevice.current.systemVersion.split(separator: ".").first.map(String.init)
            $0.language = Bundle.main.preferredLocalizations.first?.split(separator: "-").first.map(String.init)
            if days == 2 { $0.steps.insert("two") }
            if days == 5 { $0.steps.insert("five") }
        }
        (memory.last, memory.week) = (day, life)
        let place = Keeping.shared.now
        if place != .device { did(place.rawValue) }
        if Remote.shared.linked { did("claude") }
    }

    /// Into what is said about today. What is on its way already isn't changed any more.
    private static func add(_ change: (inout Word) -> Void) {
        let day = calendar.startOfDay(for: .now), name = name(day)
        if !sending, let last = memory.words.indices.last, memory.words[last].day == name {
            // A copy is changed: `change` looks into the memory as well, and Swift closes an app that reads what is just being changed.
            var word = memory.words[last]
            change(&word)
            memory.words[last] = word
            return
        }
        var word = Word(day: name, age: age(day), test: tests ? true : nil)
        change(&word)
        memory.words = (memory.words + [word]).suffix(40)
    }

    /// A TestFlight build, whose numbers are kept apart.
    private static let tests = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"

    private static func send(then: @escaping () -> Void = {}) {
        #if targetEnvironment(simulator)
        // The tests on Macs are nobody.
        memory.words = []
        then()
        #else
        guard !sending, !memory.words.isEmpty else { return then() }
        sending = true
        Task {
            defer { sending = false; then() }
            for word in memory.words {
                guard on, !word.empty, let body = try? JSONEncoder().encode(word) else { drop(); continue }
                var request = URLRequest(url: URL(string: "https://stats.open-write.app/count")!, timeoutInterval: 20)
                (request.httpMethod, request.httpBody) = ("POST", body)
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                // Without a connection it waits for the next time. What isn't wanted there is thrown away.
                guard let (_, answer) = try? await URLSession.own.data(for: request), let code = (answer as? HTTPURLResponse)?.statusCode, code < 500, code != 429, code != 404 else { return }
                drop()
            }
        }
        #endif
    }

    private static func drop() { if !memory.words.isEmpty { memory.words.removeFirst() } }
}

/// The switch in the settings.
struct TallySection: View {
    @AppStorage(Tally.key) private var on = true
    var body: some View {
        Section {
            Toggle(isOn: Binding { on } set: { on = $0; Tally.turn($0) }) { Label("Count what is used", systemImage: "chart.bar") }
        } footer: { Text("Which features you use, how often you come back, your version and language. Never your name, an ID or anything you write. It shows us what to improve.") }
    }
}

/// Tells those on an iPhone who were here before anything was counted. On an iPad it is in the news.
struct TellingTally: ViewModifier {
    @State private var open = false
    func body(content: Content) -> some View {
        content
            .task(id: First.shared.open) {
                guard Phone.here, !First.shared.open, !Tally.told else { return }
                try? await Task.sleep(for: .seconds(1.5))
                if !Task.isCancelled, !Tally.told { open = true }
            }
            .alert("Open Write counts which features are used", isPresented: $open) {
                Button("OK") { Tally.tell() }
                Button("Switch off") { Tally.turn(false); Tally.tell() }
            } message: { Text("Without your name or an ID, and never what you write. You can change it in Settings.") }
    }
}
