import UIKit

/// What is counted goes nowhere in the checks: this answers instead of the server, and says what day it is (ways.py).
extension Tally {
    static var shift = 0.0
    static var clock: Date { Date(timeIntervalSinceNow: shift) }
    /// What has arrived. Without a code there is no connection.
    static var got: [[String: Any]] = [], code: Int?, slow = 0.0

    static func answer(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let code = code
        if slow > 0 { try? await Task.sleep(for: .seconds(slow)) }
        guard let code else { throw URLError(.notConnectedToInternet) }
        if code == 200, let body = request.httpBody, let word = try? JSONSerialization.jsonObject(with: body) as? [String: Any] { got.append(word) }
        return (Data(), HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!)
    }
}

private struct TallyDice: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 {
        s = s &+ 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func up(_ count: Int) -> Int { Int.random(in: 0..<count, using: &self) }
}

extension Try {
    /// "tally": eight made-up people use the app for 80 days each, with a connection that comes and goes. What arrives is
    /// compared with what they did. A simulator keeps nothing of this, so only here it runs as on an iPad.
    func tally() async {
        let defaults = UserDefaults.standard, things = ["write", "highlight", "ask", "talk", "pdf", "photo", "shape", "laser", "ruler", "circle", "tabs", "search", "look", "export", "share", "paste", "scan"]
        let own: Set = ["icloud", "drive", "cloud"], made: Set = ["write", "highlight", "ask", "talk", "pdf", "photo", "scan", "paste"]
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        func name(_ date: Date) -> String {
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
        }
        func rest(_ most: Double = 3) async {
            let end = CACurrentMediaTime() + most
            while Tally.sending, CACurrentMediaTime() < end { await wait(0.005) }
        }
        var wrong = 0
        func see(_ right: Bool, _ text: String) {
            guard !right else { return }
            wrong += 1
            if wrong < 20 { check(false, text) }
        }
        var arrived = 0
        for person in 0..<8 {
            var dice = TallyDice(s: UInt64(person) &* 7919 &+ 13)
            for key in ["tally", "tally.told", "tally.memory"] { defaults.removeObject(forKey: key) }
            (Tally.memory, Tally.midnight, Tally.got, Tally.code, Tally.slow, Tally.shift) = (.init(), .distantPast, [], 200, 0, 0)
            Tally.did("write")
            Tally.opened()
            see(Tally.memory.words.isEmpty && Tally.memory.used.isEmpty && Tally.got.isEmpty, "person \(person): counted before it was told")

            let new = person % 2 == 0, born = calendar.startOfDay(for: Tally.clock)
            Tally.tell(new: new)
            var opened: [String: Date] = [name(born): born], used: [String: Set<String>] = [:], most = 0
            for day in 0..<80 {
                if day > 0, dice.up(4) == 0 { continue }
                Tally.shift = Double(day) * 86_400
                let today = name(Tally.clock)
                for _ in 0...dice.up(2) {
                    // Only forty of what is said are kept, so the connection comes back in time.
                    Tally.code = Tally.memory.words.count > 15 ? 200 : [200, 200, nil, 503, 429][dice.up(5)]
                    Tally.slow = Tally.code == 200 ? [0, 0, 0.02][dice.up(3)] : 0
                    Tally.opened()
                    if Tally.code != 200 { await rest() }
                    opened[today] = calendar.startOfDay(for: Tally.clock)
                    for _ in 0..<dice.up(9) {
                        let what = things[dice.up(things.count)]
                        Tally.did(what)
                        used[today, default: []].insert(what)
                        if dice.up(3) == 0 { await wait(0.008) }
                    }
                    if dice.up(2) == 0 { Tally.left() }
                    await rest()
                    most = max(most, Tally.memory.words.count)
                }
            }
            see(most < 40, "person \(person): \(most) were waiting, so some are lost and the rest says nothing")
            (Tally.code, Tally.slow) = (200, 0)
            Tally.opened()
            await rest()
            Tally.opened()
            await rest()
            see(Tally.memory.words.isEmpty, "person \(person): \(Tally.memory.words.count) are still waiting")

            // Where the notebooks are kept is counted once a day by the app itself.
            var got = Tally.got
            for (day, _) in opened {
                let kept = got.filter { $0["day"] as? String == day }.flatMap { $0["use"] as? [String] ?? [] }.filter { own.contains($0) }
                see(Set(kept).count == kept.count, "person \(person), \(day): counted twice: \(kept)")
            }
            for at in got.indices {
                for key in ["use", "try"] { if let all = got[at][key] as? [String] { got[at][key] = all.filter { !own.contains($0) } } }
            }
            arrived += got.count
            func sum(_ what: String, _ day: String? = nil) -> Int { got.filter { (day == nil || $0["day"] as? String == day) && $0[what] as? Bool == true }.count }
            func list(_ what: String, _ day: String? = nil) -> [String] { got.filter { day == nil || $0["day"] as? String == day }.flatMap { $0[what] as? [String] ?? [] }.sorted() }
            see(Set(got.compactMap { $0["day"] as? String }) == Set(opened.keys), "person \(person): \(Set(got.compactMap { $0["day"] as? String }).count) days arrived of \(opened.count)")
            for (day, date) in opened {
                see(sum("open", day) == 1, "person \(person), \(day): opened \(sum("open", day)) times")
                see(list("use", day) == (used[day] ?? []).sorted(), "person \(person), \(day): \(list("use", day)) instead of \((used[day] ?? []).sorted())")
                let age = calendar.dateComponents([.day], from: born, to: date).day
                see(got.filter { $0["day"] as? String == day }.allSatisfy { $0["age"] as? Int == (new ? age : nil) }, "person \(person), \(day): a wrong age")
            }
            let all = used.values.reduce(into: Set<String>()) { $0.formUnion($1) }
            see(list("try") == all.sorted(), "person \(person): tried for the first time \(list("try")) instead of \(all.sorted())")
            see(list("steps") == (["five", "two"] + (all.isDisjoint(with: made) ? [] : ["made"])).sorted(), "person \(person): the steps \(list("steps"))")
            let weeks = Set(opened.values.map { calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: $0) }).count, months = Set(opened.values.map { calendar.dateComponents([.year, .month], from: $0) }).count
            see(sum("week") == weeks && sum("month") == months, "person \(person): \(sum("week")) weeks and \(sum("month")) months instead of \(weeks) and \(months)")
            let life = Set(opened.values.map { calendar.dateComponents([.day], from: born, to: $0).day! / 7 }).count
            see(sum("stay") == (new ? life : 0), "person \(person): \(sum("stay")) weeks of life instead of \(life)")
        }

        // Switched off and on again while something is on its way, a clock that is set back, and months without a connection.
        (Tally.code, Tally.slow) = (200, 0.1)
        Tally.shift += 86_400
        Tally.opened()
        Tally.did("write")
        Tally.turn(false)
        let before = Tally.got.count
        Tally.did("highlight")
        see(Tally.memory.words.isEmpty, "switched off, something is still waiting")
        await rest()
        Tally.turn(true)
        Tally.did("photo")
        Tally.did("pdf")
        await rest()
        Tally.opened()
        await rest()
        see(!Tally.got.dropFirst(before).contains { ($0["use"] as? [String] ?? []).contains("highlight") }, "what was done while it was switched off has arrived")
        see(Tally.got.contains { ($0["use"] as? [String] ?? []).contains("pdf") && $0["day"] as? String == name(Tally.clock) }, "switched on again, nothing is counted")
        Tally.shift -= 3 * 86_400
        Tally.opened()
        for what in things { Tally.did(what) }
        Tally.slow = 0
        await rest()
        Tally.code = nil
        for day in 1...60 {
            Tally.shift += 86_400
            Tally.opened()
            for what in things.prefix(1 + day % 5) { Tally.did(what) }
            await rest()
        }
        see((30...40).contains(Tally.memory.words.count), "\(Tally.memory.words.count) are kept without a connection")
        Tally.code = 200
        Tally.opened()
        await rest()
        see(Tally.memory.words.isEmpty, "\(Tally.memory.words.count) are still waiting with a connection")
        for key in ["tally", "tally.told", "tally.memory"] { defaults.removeObject(forKey: key) }
        say("tally: \(arrived) words arrived, \(wrong) things wrong")
    }
}
