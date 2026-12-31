import AudioToolbox
import SwiftUI
import UserNotifications

/// The timer in the bar: it counts down, or up like a stopwatch. There is one for the whole app, and it goes on while
/// another notebook is open or the app is closed.
@MainActor @Observable
final class Countdown: NSObject {
    static let shared = Countdown()

    struct Run: Codable, Equatable {
        /// How many seconds it counts down. A stopwatch has none.
        var whole: Double?
        /// Since when it runs. A paused one doesn't.
        var began: Date?
        /// What had passed before.
        var before = 0.0

        func passed(_ now: Date) -> Double { before + max(began.map { now.timeIntervalSince($0) } ?? 0, 0) }
        func shown(_ now: Date) -> Double { whole.map { max($0 - passed(now), 0) } ?? passed(now) }
        func over(_ now: Date) -> Bool { whole.map { passed(now) >= $0 } ?? false }
        /// A countdown says what is left with the second that has begun, so that it starts with the whole time.
        func text(_ now: Date) -> String {
            // A hair before a full second it is that second.
            let all = Int(whole == nil ? (shown(now) + 0.05).rounded(.down) : (shown(now) - 0.05).rounded(.up)), minutes = all / 60, seconds = String(format: "%02d", all % 60)
            return minutes < 60 ? "\(minutes):\(seconds)" : "\(minutes / 60):\(String(format: "%02d", minutes % 60)):\(seconds)"
        }
    }

    private(set) var run: Run? { didSet { UserDefaults.standard.set(run.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.key) } }
    /// The time is up, and nobody has looked yet.
    private(set) var rings = false
    @ObservationIgnored private var end: Task<Void, Never>?
    private static let key = "timer", note = "timer"
    static let minutesKey = "timer.minutes"

    private override init() {
        super.init()
        let kept = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Run.self, from: $0) }
        // One that ended while the app was closed has been heard of.
        run = kept?.over(.now) == true ? nil : kept
        if run != nil { wait() }
    }

    /// One that was running when the app was closed also says its end while no notebook is open.
    static func wake() { if UserDefaults.standard.data(forKey: key) != nil { _ = shared } }

    /// Without minutes it is a stopwatch.
    func start(minutes: Int?) {
        Steps.log("timer")
        rings = false
        run = Run(whole: minutes.map { Double($0) * 60 }, began: .now)
        wait()
    }

    func pause() {
        guard let old = run, old.began != nil else { return }
        run = Run(whole: old.whole, before: old.passed(.now))
        rest()
    }

    func goOn() {
        guard run != nil, run?.began == nil else { return }
        run?.began = .now
        wait()
    }

    func stop() {
        (run, rings) = (nil, false)
        rest()
    }

    private func rest() {
        end?.cancel()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.note])
    }

    /// Waits for its end. The system does the same, for when the app isn't on the screen.
    private func wait() {
        rest()
        guard let run, run.began != nil, run.whole != nil else { return }
        let left = run.shown(.now)
        end = Task { [weak self] in
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled, let self, self.run == run else { return }
            // After the app was left for a while, the system has said it.
            let late = run.passed(.now) - (run.whole ?? 0) > 3
            withAnimation(.snappy) { self.rings = true }
            if !late, await !Self.allowed(ask: false) { AudioServicesPlayAlertSound(1005) }
        }
        Task { [weak self] in
            guard await Self.allowed(ask: true), let self, self.run == run, run.shown(.now) > 0.5 else { return }
            let center = UNUserNotificationCenter.current(), content = UNMutableNotificationContent()
            center.delegate = self
            (content.title, content.sound) = (String(localized: "Time is up"), .default)
            try? await center.add(UNNotificationRequest(identifier: Self.note, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: run.shown(.now), repeats: false)))
            // It may have been stopped just then.
            if self.run != run { center.removePendingNotificationRequests(withIdentifiers: [Self.note]) }
        }
    }

    /// Asked for with the first timer, when it is clear what for.
    private static func allowed(ask: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        return ask ? (try? await center.requestAuthorization(options: [.alert, .sound])) == true : await center.notificationSettings().authorizationStatus == .authorized
    }
}

extension Countdown: UNUserNotificationCenterDelegate {
    /// Also while the app is on the screen.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}

struct TimerButton: View {
    let size: Double
    @State private var open = false

    var body: some View {
        let timer = Countdown.shared
        Button { if timer.rings { timer.stop() } else { open = true } } label: {
            if let run = timer.run {
                // It looks once a second, right when the second is over.
                TimelineView(.periodic(from: (run.began ?? .now) - run.before, by: 1)) { now in
                    BarSign(item: .timer, size: size, text: timer.rings ? "0:00" : run.text(run.began == nil ? .now : now.date), on: run.began != nil, lit: open || timer.rings)
                }
            } else { BarSign(item: .timer, size: size, lit: open) }
        }
        .buttonStyle(Springy(depth: 0.82, lift: 1)).accessibilityLabel(BarItem.timer.name)
        .sensoryFeedback(.success, trigger: timer.rings) { _, new in new }
        .popover(isPresented: $open) { TimerChoices { open = false }.presentationCompactAdaptation(.popover) }
        .onChange(of: timer.rings) { if timer.rings { open = false } }
    }
}

private struct TimerChoices: View {
    let done: () -> Void
    @AppStorage(Countdown.minutesKey) private var minutes = 25

    var body: some View {
        let timer = Countdown.shared
        VStack(spacing: 14) {
            if let run = timer.run {
                TimelineView(.periodic(from: (run.began ?? .now) - run.before, by: 1)) { now in
                    Text(run.text(run.began == nil ? .now : now.date)).font(.system(size: 44, weight: .semibold, design: .rounded)).monospacedDigit()
                }
                HStack(spacing: 10) {
                    Button { timer.stop(); done() } label: { Text("Stop").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                    Button { if run.began == nil { timer.goOn() } else { timer.pause() } } label: { (run.began == nil ? Text("Go on") : Text("Pause")).frame(maxWidth: .infinity).modifier(OnAccent()) }.buttonStyle(.borderedProminent)
                }
            } else {
                Picker("Minutes", selection: $minutes) { ForEach(1...180, id: \.self) { Text("\($0) min").tag($0) } }
                    .pickerStyle(.wheel).labelsHidden().frame(height: 130)
                HStack(spacing: 10) {
                    Button { timer.start(minutes: nil); done() } label: { Text("Stopwatch").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                    Button { timer.start(minutes: minutes); done() } label: { Text("Start").frame(maxWidth: .infinity).modifier(OnAccent()) }.buttonStyle(.borderedProminent)
                }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .controlSize(.large)
        .padding(18)
        .frame(width: 280)
        .asRead()
    }
}
