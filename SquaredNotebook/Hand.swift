import Foundation

/// One person's handwriting, learned from a page they have written for it: the letters as strokes, several forms of each.
/// No AI, and nothing of it leaves the device. Lengths are in heights of a small letter such as “a”, and the line that
/// the letters stand on is at 0.
struct Hand: Codable, Equatable {
    struct Dot: Codable, Equatable {
        var x: Double, y: Double
        /// How wide the line is there.
        var w: Double

        init(_ x: Double, _ y: Double, _ w: Double = 1) { (self.x, self.y, self.w) = (x, y, w) }
        init(from decoder: Decoder) throws {
            var all = try decoder.unkeyedContainer()
            (x, y, w) = (try all.decode(Double.self), try all.decode(Double.self), try all.decode(Double.self))
        }
        func encode(to encoder: Encoder) throws {
            var all = encoder.unkeyedContainer()
            for one in [x, y, w] { try all.encode((one * 1000).rounded() / 1000) }
        }
    }

    struct Form: Codable, Equatable {
        var ink: [[Dot]]
        /// Whether the pen came from the letter before without being lifted, and went on to the next one.
        var joinsLeft = false, joinsRight = false
        /// It was written by itself, and not within a word.
        var alone = false
        /// How far it is from the letter written by itself: a hasty “a” can look like a “c”.
        var odd = 0.0
    }

    var forms: [String: [Form]] = [:]
    /// How high a small letter is, in points, and how wide the line.
    var tall = 9.0, pen = 1.2
    /// The distance between words.
    var space = 1.6
    var right = false
}

/// What is to be written for it: a row of single letters with air between them, or a sentence.
struct Row: Codable {
    let text: String
    var single = false
    /// How wide the row was that the letters were written into, each below its example.
    var wide: Double?

    var letters: [String] { text.filter { $0 != " " }.map(String.init) }
}

// MARK: Writing

extension Hand {
    /// Numbers that look like chance, and are the same every time for the same beginning.
    struct Dice {
        var state: UInt64
        mutating func next() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }
        mutating func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
        /// Mostly near 0, seldom further away than twice this.
        mutating func about(_ wide: Double) -> Double { (next() + next() + next() - 1.5) * 2 * wide }
    }

    /// Runs from left to right, and stands on 0.
    struct Written { var ink: [[Dot]]; var width: Double }

    static func isRight(_ text: some StringProtocol) -> Bool { text.unicodeScalars.first { $0.properties.isAlphabetic }.map { (0x590...0x8FF).contains($0.value) } ?? false }

    /// A sign that this person has written, in place of this one.
    private func known(_ letter: Character) -> String? {
        let one = String(letter)
        if forms[one] != nil { return one }
        let like: [Character: String] = ["–": "-", "—": "-", "−": "-", "‐": "-", "־": "-", "’": "'", "‘": "'", "´": "'", "׳": "'", "“": "\"", "”": "\"", "„": "\"", "«": "\"", "»": "\"", "״": "\"", "ё": "е", "Ё": "Е", "·": ".", "•": "-"]
        if let other = like[letter], forms[other] != nil { return other }
        let plain = one.folding(options: .diacriticInsensitive, locale: nil)
        if plain != one, forms[plain] != nil { return plain }
        return nil
    }

    /// The signs in it that this person hasn't written yet.
    func missing(_ text: String) -> [String] {
        var all: [String] = []
        for letter in text.replacingOccurrences(of: "…", with: "...") where !letter.isWhitespace && known(letter) == nil && !all.contains(String(letter)) { all.append(String(letter)) }
        return all
    }

    /// Writes this text, in lines of at most this width. What can't be written is left out: ask `missing` first.
    func write(_ text: String, within wide: Double = .infinity, seed: UInt64 = 1) -> [Written] {
        var dice = Dice(state: seed), last: [String: Int] = [:], lines: [Written] = []
        for part in text.replacingOccurrences(of: "…", with: "...").components(separatedBy: "\n") {
            let right = Self.isRight(part), words = part.split(separator: " ")
            // Words that run the other way, such as numbers in a Hebrew line, keep their order among themselves.
            var order: [(word: Substring, turned: Bool)] = [], other: [(Substring, Bool)] = []
            for word in words {
                let letters = word.contains { $0.isLetter }, turned = letters ? Self.isRight(word) != right : right && word.contains { $0.isNumber }
                if turned { other.insert((word, true), at: 0) } else { order += other + [(word, false)]; other = [] }
            }
            order += other
            var now = Written(ink: [], width: 0), climb = dice.about(0.004)
            func end() {
                if right { now.ink = now.ink.map { $0.map { Dot(now.width - $0.x, $0.y, $0.w) } } }
                lines.append(now)
                now = Written(ink: [], width: 0)
                climb = dice.about(0.004)
            }
            for (word, turned) in order {
                let one = self.word(turned ? Substring(String(word.reversed())) : word, over: right, turned: turned, &dice, &last)
                guard !one.ink.isEmpty else { continue }
                var gap = now.ink.isEmpty ? 0 : space * dice.between(0.85, 1.15)
                if gap > 0, now.width + gap + one.width > wide { end(); gap = 0 }
                let lift = dice.about(0.06), from = now.width + gap
                now.ink += one.ink.map { $0.map { Dot($0.x + from, $0.y + lift + ($0.x + from) * climb, $0.w) } }
                now.width = from + one.width
            }
            end()
        }
        return lines
    }

    /// One word. A line to the left is written as in a mirror, and turned over when it is whole.
    private func word(_ word: Substring, over: Bool, turned: Bool, _ dice: inout Dice, _ last: inout [String: Int]) -> Written {
        let brackets: [Character: Character] = ["(": ")", ")": "("]
        let text = word.compactMap { known(over && !turned ? brackets[$0] ?? $0 : $0) }
        var ink: [[Dot]] = [], before: [[Dot]] = [], end: Dot?, joined = false, size = 1 + dice.about(0.03)
        let all = text.map { (forms[$0] ?? []).map { over ? $0.mirrored : $0 } }, chosen = Self.chosen(text, all, &dice, &last)
        for (at, letter) in text.enumerated() {
            let form = all[at][chosen[at]], k = size * (1 + dice.about(0.025)), drop = dice.about(0.05)
            var new = Self.bent(form.ink, 0.03, &dice).map { $0.map { Dot($0.x * k, $0.y * k + drop, $0.w) } }
            var x = 0.0
            if let from = end, joined, form.joinsLeft, let to = new.joined().min(by: { $0.x < $1.x }), abs(from.y - to.y) < 0.5 {
                // It goes on exactly where the letter before ended.
                let up = from.y - to.y
                new = new.map { $0.map { Dot($0.x, $0.y + up * exp(-max($0.x - to.x, 0) / 0.5), $0.w) } }
                x = from.x - to.x
            } else if !before.isEmpty {
                x = Self.clear(before, new, dice.between(0.2, 0.34))
            } else {
                x = -(new.joined().map(\.x).min() ?? 0)
            }
            new = new.map { $0.map { Dot($0.x + x, $0.y, $0.w) } }
            if let from = end, joined, !form.joinsLeft, letter.first?.isLetter == true {
                // A short line leads over, if the next letter begins near by.
                let tips = new.flatMap { [$0.first, $0.last].compactMap { $0 } }.filter { $0.y > -1.4 && $0.y < 0.2 }
                if let to = tips.min(by: { $0.x + abs($0.y - from.y) * 0.3 < $1.x + abs($1.y - from.y) * 0.3 }), to.x > from.x, to.x - from.x < 0.9 {
                    let low = Dot((from.x + to.x) / 2, max(from.y, to.y) + 0.08, (from.w + to.w) / 2)
                    ink.append((0...8).map { step in
                        let t = Double(step) / 8, a = (1 - t) * (1 - t), b = 2 * t * (1 - t), c = t * t
                        return Dot(a * from.x + b * low.x + c * to.x, a * from.y + b * low.y + c * to.y, a * from.w + b * low.w + c * to.w)
                    })
                }
            }
            // How hard the pen was pressed differs much in a sample. Here it only differs a little.
            let all2 = new.joined(), middle = all2.reduce(0) { $0 + $1.w } / Double(max(all2.count, 1)), usual = pen / tall
            new = new.map { $0.map { Dot($0.x, $0.y, usual * pow($0.w / max(middle, 0.001), 0.7) * pow(middle / max(usual, 0.001), 0.35)) } }
            ink += new
            before = new
            end = new.joined().max { $0.x < $1.x }
            joined = form.joinsRight
        }
        size = ink.joined().map(\.x).min() ?? 0
        return Written(ink: ink.map { $0.map { Dot($0.x - size, $0.y, $0.w) } }, width: (ink.joined().map(\.x).max() ?? 0) - size)
    }

    /// For every letter the form that fits best between its neighbours, and not the same one twice.
    private static func chosen(_ text: [String], _ all: [[Form]], _ dice: inout Dice, _ last: inout [String: Int]) -> [Int] {
        var costs: [[Double]] = [], from: [[Int]] = []
        func letter(_ at: Int) -> Bool { text.indices.contains(at) && text[at].first?.isLetter == true }
        for at in text.indices {
            var now: [Double] = [], back: [Int] = []
            let plain = all[at].filter { !$0.alone }.map(\.odd).min() ?? 0
            for (i, form) in all[at].enumerated() {
                var cost = dice.next() * 1.2 + (last[text[at]] == i ? 1.3 : 0) + (form.alone && all[at].count > 2 && text[at].first?.isLowercase == true ? 0.5 : 0) + (form.alone ? 0 : (form.odd - plain) * 7)
                if form.joinsRight, !letter(at + 1) { cost += 3 }
                var best = (at == 0 || !letter(at - 1) ? (form.joinsLeft ? 3 : 0) : Double.infinity, 0)
                if at > 0 {
                    for (k, one) in all[at - 1].enumerated() {
                        let meet = !letter(at - 1) || !letter(at) ? (form.joinsLeft ? 3 : 0) : Self.meet(one, form)
                        let whole = costs[at - 1][k] + meet + (text[at] == text[at - 1] && i == k && all[at].count > 1 ? 2 : 0)
                        if whole < best.0 || k == 0 { best = (whole, k) }
                    }
                }
                now.append(cost + best.0)
                back.append(best.1)
            }
            costs.append(now)
            from.append(back)
        }
        guard let end = costs.last, var at = end.indices.min(by: { end[$0] < end[$1] }) else { return [] }
        var way = [at]
        for k in stride(from: text.count - 1, to: 0, by: -1) {
            at = from[k][at]
            way.insert(at, at: 0)
        }
        for (letter, at) in zip(text, way) { last[letter] = at }
        return way
    }

    /// How badly two forms go together, side by side.
    private static func meet(_ a: Form, _ b: Form) -> Double {
        switch (a.joinsRight, b.joinsLeft) {
        case (true, true): min(max(abs(a.last.y - b.first.y) - 0.1, 0) * 3.5 - 0.8, 4)
        case (false, false): 0
        case (true, false): 0.7
        case (false, true): 2.2
        }
    }

    /// Nobody writes the same letter twice.
    private static func bent(_ ink: [[Dot]], _ much: Double, _ dice: inout Dice) -> [[Dot]] {
        let a = dice.between(0, 6.28), b = dice.between(0, 6.28), c = dice.between(0, 6.28), d = dice.between(0, 6.28)
        return ink.map { $0.map { Dot($0.x + much * (sin($0.y / 0.62 + a) + sin($0.x / 0.73 + b)), $0.y + much * (sin($0.x / 0.62 + c) + sin($0.y / 0.73 + d)), $0.w) } }
    }

    /// Where the next letter stands, so that its ink keeps this distance from the last one's at every height.
    private static func clear(_ a: [[Dot]], _ b: [[Dot]], _ gap: Double) -> Double {
        let a = a.joined(), b = b.joined()
        var best = -Double.infinity
        for step in -20...14 {
            let y = Double(step) * 0.2
            guard let far = a.lazy.filter({ abs($0.y - y) < 0.36 }).map(\.x).max(), let near = b.lazy.filter({ abs($0.y - y) < 0.36 }).map(\.x).min() else { continue }
            best = max(best, far - near)
        }
        // Never wholly under or over the letter before.
        return max(best + gap, (a.map(\.x).max() ?? 0) - (b.map(\.x).min() ?? 0) - 0.5)
    }
}

private extension Hand.Form {
    var mirrored: Hand.Form {
        let wide = ink.joined().map(\.x).max() ?? 0
        return Hand.Form(ink: ink.map { $0.map { Hand.Dot(wide - $0.x, $0.y, $0.w) } }, joinsLeft: joinsRight, joinsRight: joinsLeft, alone: alone, odd: odd)
    }

    var first: Hand.Dot { ink.joined().min { $0.x < $1.x } ?? Hand.Dot(0, 0) }
    var last: Hand.Dot { ink.joined().max { $0.x < $1.x } ?? Hand.Dot(0, 0) }
    /// The line to the next letter, and the one from the last, at most this long: both together would be too much.
    var trimmed: Hand.Form {
        var form = self
        if joinsRight { form.ink = Self.trimmed(form.ink, 0.28) }
        if joinsLeft { form = form.mirrored; form.ink = Self.trimmed(form.ink, 0.18); form = form.mirrored }
        let left = form.first.x
        form.ink = form.ink.map { $0.map { Hand.Dot($0.x - left, $0.y, $0.w) } }
        return form
    }

    private static func trimmed(_ ink: [[Hand.Dot]], _ much: Double) -> [[Hand.Dot]] {
        let far = ink.joined().map(\.x).max() ?? 0
        guard let at = ink.firstIndex(where: { max($0.first?.x ?? 0, $0.last?.x ?? 0) >= far - 0.02 && $0.count > 3 }) else { return ink }
        let back = (ink[at].first?.x ?? 0) > (ink[at].last?.x ?? 0)
        var line = back ? Array(ink[at].reversed()) : ink[at], k = line.count - 1
        // Back to where it last turned, up or down.
        var high = line[k].y, low = high
        while k > 0, line[k - 1].x < line[k].x + 0.01, min(line[k - 1].y - high, low - line[k - 1].y) < 0.12 {
            k -= 1
            (high, low) = (min(high, line[k].y), max(low, line[k].y))
            if line[k].y - high > 0.06, low - line[k].y > 0.06 { break }
        }
        // What of the letter is there without that line.
        let rest = ink.indices.filter { $0 != at }.flatMap { ink[$0] } + line[...k], edge = (rest.map(\.x).max() ?? 0) + much
        while line.count > max(k + 2, 3), let end = line.last, end.x > edge { line.removeLast() }
        var all = ink
        all[at] = back ? line.reversed() : line
        return all
    }
}

/// Finds the letters in such a page.
enum Learner {
    typealias Ink = [[Hand.Dot]]

    struct Box {
        var left = Double.infinity, top = Double.infinity, right = -Double.infinity, bottom = -Double.infinity
        init() {}
        init(_ ink: Ink) { for line in ink { for dot in line { add(dot) } } }
        mutating func add(_ dot: Hand.Dot) { (left, top, right, bottom) = (min(left, dot.x), min(top, dot.y), max(right, dot.x), max(bottom, dot.y)) }
        var width: Double { max(right - left, 0) }
        var height: Double { max(bottom - top, 0) }
        var middle: Double { (left + right) / 2 }
    }

    /// Where a row stands: the lower and upper edge of its small letters, and how much it climbs.
    struct Level { var base: Double, tall: Double, climb: Double }

    // MARK: Single letters

    /// One after the other, parted at the widest gaps. Nothing if two of them touch.
    static func parted(_ ink: Ink, into count: Int) -> [Ink]? {
        let all = ink.filter { !$0.isEmpty }.map { (Box([$0]), $0) }.sorted { $0.0.left < $1.0.left }
        guard count > 0, all.count >= count else { return nil }
        var ends: [(gap: Double, before: Int)] = [], far = all[0].0.right
        for at in all.indices.dropFirst() {
            ends.append((all[at].0.left - far, at))
            far = max(far, all[at].0.right)
        }
        let cuts = ends.sorted { $0.gap > $1.gap }.prefix(count - 1)
        guard cuts.allSatisfy({ $0.gap > 0 }) else { return nil }
        let at = [0] + cuts.map(\.before).sorted() + [all.count]
        return zip(at, at.dropFirst()).map { a, b in all[a..<b].map(\.1) }
    }

    /// Each letter below its example. Who wrote without looking at the examples has left air between them, or writes it again.
    private static func celled(_ ink: Ink, _ row: Row) -> [Ink]? {
        let count = row.letters.count, free = parted(ink, into: count)
        guard let wide = row.wide, wide > 0, count > 0 else { return free }
        func cell(_ one: Ink) -> Int { min(max(Int(Box(one).middle / wide * Double(count)), 0), count - 1) }
        if let free, free.enumerated().allSatisfy({ cell($1) == $0 }) { return free }
        var cells = [Ink](repeating: [], count: count)
        for line in ink where !line.isEmpty { cells[cell([line])].append(line) }
        return cells.allSatisfy { !$0.isEmpty } ? cells : free
    }

    // MARK: Where the line is

    static func median(_ all: [Double]) -> Double { all.isEmpty ? 0 : all.sorted()[all.count / 2] }

    /// From where the ink turns: most letters turn at the line and at the height of an “a”.
    static func level(_ ink: Ink) -> Level? {
        let box = Box(ink)
        guard box.height > 0 else { return nil }
        var lows: [(x: Double, y: Double)] = [], highs: [(x: Double, y: Double)] = [], rows = [Double](repeating: 0, count: 60)
        // Lines that are drawn with the ruler have hardly any height: they would have millions of places.
        let fine = ink.map { even($0, max(box.height / 60, box.width / 8000)) }
        for line in fine where line.count > 2 {
            for (at, dot) in line.enumerated() {
                rows[min(Int((dot.y - box.top) / box.height * 60), 59)] += 1
                let near = line[max(at - 3, 0)...min(at + 3, line.count - 1)]
                if near.allSatisfy({ $0.y <= dot.y }) { lows.append((dot.x, dot.y)) }
                if near.allSatisfy({ $0.y >= dot.y }) { highs.append((dot.x, dot.y)) }
            }
        }
        guard lows.count > 1, highs.count > 1 else { return Level(base: box.bottom, tall: box.height, climb: 0) }
        // The band with most of the ink, as a first guess.
        let soft = rows.indices.map { at in (max(at - 2, 0)...min(at + 2, 59)).reduce(0) { $0 + rows[$1] } / 5 }, most = soft.max() ?? 1, peak = soft.firstIndex(of: most) ?? 0
        var a = peak, b = peak
        while a > 0, soft[a - 1] > most * 0.4 { a -= 1 }
        while b < 59, soft[b + 1] > most * 0.4 { b += 1 }
        var base = box.top + Double(b + 1) * box.height / 60, top = box.top + Double(a) * box.height / 60, climb = 0.0
        for _ in 0..<3 {
            let tall = max(base - top, box.height * 0.12), on = lows.filter { abs($0.y - climb * $0.x - base) < tall * 0.45 }
            if on.count > 7 {
                // The climb of most pairs that are far from each other. On a level line every place is such a turn: a few will do.
                let some = on.count > 240 ? stride(from: 0, to: on.count, by: on.count / 120).map { on[$0] } : on
                var ways: [Double] = []
                for one in some { for other in some where other.x - one.x > box.width * 0.3 { ways.append((other.y - one.y) / (other.x - one.x)) } }
                if !ways.isEmpty { climb = min(max(median(ways), -0.15), 0.15) }
            }
            base = median(lows.filter { abs($0.y - climb * $0.x - base) < tall * 0.5 }.map { $0.y - climb * $0.x }.nonempty ?? [base])
            top = median(highs.filter { abs($0.y - climb * $0.x - top) < tall * 0.45 }.map { $0.y - climb * $0.x }.nonempty ?? [top])
        }
        return Level(base: base, tall: max(base - top, box.height * 0.1), climb: climb)
    }

    /// Points at even distances along the line.
    static func even(_ line: [Hand.Dot], _ step: Double) -> [Hand.Dot] {
        guard var last = line.first else { return [] }
        var all = [last], rest = step
        for dot in line.dropFirst() {
            var long = hypot(dot.x - last.x, dot.y - last.y)
            while long >= rest, long > 0, long.isFinite {
                let part = rest / long
                last = Hand.Dot(last.x + (dot.x - last.x) * part, last.y + (dot.y - last.y) * part, last.w + (dot.w - last.w) * part)
                all.append(last)
                (long, rest) = (long - rest, step)
            }
            (rest, last) = (rest - long, dot)
        }
        if let end = line.last, let far = all.last, hypot(end.x - far.x, end.y - far.y) > step * 0.3 || all.count == 1 { all.append(end) }
        return all
    }

    /// In heights of a small letter, from the line.
    static func placed(_ ink: Ink, _ level: Level) -> Ink {
        ink.map { $0.map { Hand.Dot($0.x / level.tall, ($0.y - level.climb * $0.x - level.base) / level.tall, $0.w / level.tall) } }
    }

    // MARK: Letters within a word

    /// How a letter looks, to be laid over a piece of a word: for every place how far the nearest ink is.
    final class Look {
        static let cell = 0.06, far = 0.55, step = 0.09
        let dots: [Hand.Dot], box: Box
        private let away: [Float], wide: Int, high: Int, left: Double, top: Double

        init?(_ ink: Ink) {
            dots = ink.flatMap { Learner.even($0, Look.step) }
            box = Box([dots])
            // No letter is so long: that is a scribble.
            guard !dots.isEmpty, dots.count < 300 else { return nil }
            (left, top) = (box.left - Look.far, box.top - Look.far)
            wide = Int((box.width + 2 * Look.far) / Look.cell) + 2
            high = Int((box.height + 2 * Look.far) / Look.cell) + 2
            guard wide * high < 60_000 else { return nil }
            var all = [Float](repeating: Float(Look.far), count: wide * high)
            let reach = Int(Look.far / Look.cell) + 1
            for dot in dots {
                let x = Int((dot.x - left) / Look.cell), y = Int((dot.y - top) / Look.cell)
                for b in max(y - reach, 0)...min(y + reach, high - 1) {
                    for a in max(x - reach, 0)...min(x + reach, wide - 1) {
                        let long = Float(hypot(Double(a) * Look.cell + left - dot.x, Double(b) * Look.cell + top - dot.y))
                        if long < all[b * wide + a] { all[b * wide + a] = long }
                    }
                }
            }
            away = all
        }

        /// How far these places are from its ink, all together. It stops once that is more than `most`.
        func away(_ dots: [Hand.Dot], _ by: Double, _ most: Double) -> Double {
            away.withUnsafeBufferPointer { away in
                dots.withUnsafeBufferPointer { dots in
                    var sum = 0.0
                    for dot in dots {
                        let x = (dot.x + by - left) / Look.cell, y = (dot.y - top) / Look.cell
                        if x < 0 || y < 0 || x + 0.5 >= Double(wide) || y + 0.5 >= Double(high) { sum += Look.far } else { sum += Double(away[Int(y + 0.5) * wide + Int(x + 0.5)]) }
                        if sum >= most { break }
                    }
                    return sum
                }
            }
        }
    }

    /// Scribbles instead of letters can be parted in endless ways. This is about ten times what the sample of an ordinary
    /// hand needs, counted by work and not by the clock: an older iPad may take its time.
    final class Patience: @unchecked Sendable {
        private let lock = NSLock()
        private var left = 12_000_000_000

        /// Whether there is any left after this much work. Only the thread that began knows that somebody has cancelled it.
        func still(_ work: Int = 0) -> Bool {
            lock.withLock {
                left = Task.isCancelled ? 0 : left - work
                return left > 0
            }
        }
    }

    struct Cut: Codable { var letter: String; var ink: Ink; var left: Bool; var right: Bool; var off: Double }

    /// Parts one word, whose letters are known, where the pieces look most like these letters.
    static func letters(_ word: Ink, _ text: [String], _ looks: [String: [Look]], _ patience: Patience = Patience()) -> [Cut]? {
        // In the order of writing. Dots and bars that come later belong to what is below them.
        var main: [(dot: Hand.Dot, line: Int)] = [], late: [[Hand.Dot]] = [], far = -Double.infinity, count = 0
        for line in word {
            let fine = even(line, Look.step), box = Box([fine])
            if !main.isEmpty, box.middle < far - 0.25, box.height < 1.3, box.width < 1.6 { late.append(fine); continue }
            main += fine.map { ($0, count) }
            count += 1
            far = max(far, box.right)
        }
        let n = main.count, m = text.count
        // A letter has about fifty of these dots. What has far more isn't this word.
        guard m > 0, n > 0, n < 200 * (m + 1) else { return nil }
        // Where it may be parted, and how unlikely that is: between strokes, or where the pen goes on to the right.
        var places: [(at: Int, cost: Double)] = [(0, 0)]
        for at in 1..<max(n, 1) where at < n {
            if main[at].line != main[at - 1].line { places.append((at, 0)); continue }
            let a = main[max(at - 2, 0)].dot, b = main[min(at + 2, n - 1)].dot, long = max(hypot(b.x - a.x, b.y - a.y), 0.01), way = (b.x - a.x) / long
            let high = max(-main[at].dot.y - 0.75, 0) + max(main[at].dot.y - 0.25, 0)
            if at % 2 == 0, way > -0.2 { places.append((at, 0.35 + (1 - way) * 0.5 + high * 0.6)) }
        }
        places.append((n, 0))
        let lates = late.map { ($0, Box([$0])) }
        let count2 = places.count, none = Double.infinity
        var best = [[Double]](repeating: [Double](repeating: none, count: count2), count: m + 1), from = [[Int]](repeating: [Int](repeating: 0, count: count2), count: m + 1)
        best[0][0] = 0
        guard count2 > m else { return nil }
        var work = 0
        for k in 1...m {
            guard let known = looks[text[k - 1]], !known.isEmpty else { return nil }
            let widest = known.map(\.box.width).max() ?? 1, longest = known.map(\.dots.count).max() ?? 20, all = known.reduce(0) { $0 + $1.dots.count }
            for i in k..<count2 where count2 - 1 - i >= m - k && (k < m || i == count2 - 1) {
                guard patience.still(work) else { return nil }
                work = 0
                var box = Box(), j = i - 1, filled = places[i].at
                while j >= k - 1 {
                    while filled > places[j].at { filled -= 1; box.add(main[filled].dot) }
                    let size = places[i].at - places[j].at
                    if size > longest * 3 + 24 || box.width > widest * 2.2 + 1.3 { break }
                    if best[k - 1][j] < none, size > 1 {
                        var dots = main[places[j].at..<places[i].at].map(\.dot)
                        for (line, over) in lates where over.middle > box.left - 0.15 && over.middle < box.right + 0.15 { dots += line }
                        let limit = best[k][i] - best[k - 1][j] - places[i].cost
                        if limit > 0 {
                            work += (dots.count / 8 + 1) * all
                            let piece = Piece(dots), off = known.reduce(limit) { min($0, unlike(piece, $1, $0)) }
                            if off < limit { (best[k][i], from[k][i]) = (best[k - 1][j] + places[i].cost + off, j) }
                        }
                    }
                    j -= 1
                }
            }
        }
        guard best[m][count2 - 1] < none else { return nil }
        var at = [count2 - 1]
        for k in stride(from: m, to: 0, by: -1) { at.insert(from[k][at[0]], at: 0) }
        var cuts: [Cut] = []
        for k in 0..<m {
            let (a, b) = (places[at[k]].at, places[at[k + 1]].at)
            var ink: Ink = [], now = -1
            for one in main[a..<b] {
                if one.line != now { ink.append([]); now = one.line }
                ink[ink.count - 1].append(one.dot)
            }
            // A joined line goes up to the very point where the next letter begins.
            if b < n, main[b].line == main[b - 1].line { ink[ink.count - 1].append(main[b].dot) }
            cuts.append(Cut(letter: text[k], ink: ink, left: a > 0 && main[a].line == main[a - 1].line, right: b < n && main[b].line == main[b - 1].line, off: 0))
        }
        let boxes = cuts.map { Box($0.ink) }
        for (line, over) in lates {
            // To the nearest one, and rather to a letter that has something above or across.
            func way(_ k: Int) -> Double { max(boxes[k].left - over.middle, over.middle - boxes[k].right, 0) + abs(boxes[k].middle - over.middle) * 0.3 - (marked.contains(cuts[k].letter) && (over.width < 0.8 || !dotted.contains(cuts[k].letter)) ? 0.5 : 0) }
            if let k = cuts.indices.min(by: { way($0) < way($1) }) { cuts[k].ink.append(line) }
        }
        for k in cuts.indices {
            let dots = cuts[k].ink.flatMap { $0 }, piece = Piece(dots)
            cuts[k].off = (looks[cuts[k].letter] ?? []).reduce(1e9) { min($0, unlike(piece, $1, 1e9)) } / Double(max(dots.count, 1))
        }
        return cuts
    }

    /// Letters with a dot, a bar or a second stroke that is often written later.
    static let marked = Set("ijtxfzTAEFHJIäöüéèêëïîôûàâçñáíóúìòùёйАТЕЁЙНÄÖÜÉÈבשקה".map(String.init)), barred = Set("tfzTFEZтТ".map(String.init)), dotted = Set("ijäöüёйïë".map(String.init))

    /// A piece of a word, its places eight at a time: it is laid over hundreds of letters.
    private struct Piece {
        let dots: [Hand.Dot], box: Box
        private(set) var xs: [SIMD8<Float>] = [], ys: [SIMD8<Float>] = []

        init(_ dots: [Hand.Dot]) {
            (self.dots, box) = (dots, Box([dots]))
            for at in stride(from: 0, to: dots.count, by: 8) {
                var x = SIMD8<Float>(repeating: 1000), y = x
                for k in 0..<min(8, dots.count - at) { (x[k], y[k]) = (Float(dots[at + k].x), Float(dots[at + k].y)) }
                xs.append(x)
                ys.append(y)
            }
        }
    }

    /// How much of both doesn't lie on the other, at the best of a few places beside each other.
    private static func unlike(_ piece: Piece, _ look: Look, _ limit: Double) -> Double {
        let box = piece.box, slack = abs(box.width - look.box.width) / 2
        var best = limit
        let shifts = slack > 0.12 ? [0, -slack, slack] : [0, -0.1, 0.1]
        for shift in shifts {
            let by = look.box.middle - box.middle + shift
            var sum = look.away(piece.dots, by, best)
            guard sum < best else { continue }
            for one in look.dots {
                var near = SIMD8<Float>(repeating: Float(Look.far * Look.far))
                let left = Float(one.x - by), top = Float(one.y)
                for k in piece.xs.indices {
                    let x = piece.xs[k] - left, y = piece.ys[k] - top
                    near = pointwiseMin(near, x * x + y * y)
                }
                sum += Double(near.min().squareRoot())
                if sum >= best { break }
            }
            if sum < best { best = sum }
        }
        return best
    }

    // MARK: All of it

    struct Found {
        var hand = Hand()
        /// Rows in which the letters couldn't be told from each other.
        var unclear: [Int] = []
        var cuts: [(row: Int, cut: Cut)] = []
    }

    /// Nobody writes smaller than this, in points. Dots and dashes instead of letters have no height, and measured by it
    /// everything would become endlessly large.
    private static let least = 3.0

    static func learn(_ rows: [(row: Row, ink: Ink)], right: Bool = false) -> Found {
        var found = Found()
        found.hand.right = right
        // Hebrew is turned over, so that it also runs to the right while the letters are looked for.
        let rows = right ? rows.map { one in (one.row, one.ink.map { $0.map { Hand.Dot((one.row.wide ?? 0) - $0.x, $0.y, $0.w) } }) } : rows.map { ($0.row, $0.ink) }
        var single: [(letter: String, ink: Ink)] = [], levels: [Double] = []
        for (at, one) in rows.enumerated() where one.0.single {
            guard let parts = celled(one.1, one.0), let level = level(one.1) else { found.unclear.append(at); continue }
            let small = zip(one.0.letters, parts).filter { Self.small.contains($0.0) }.map { Box($0.1).height }
            if small.count > 2 { levels += small } else if right, one.0.text.contains(where: { $0.isLetter }) { levels.append(level.tall) }
            let base = stands(one.0.letters, parts) ?? level.base
            single += zip(one.0.letters, parts).map { letter, part in
                // Each of them stands on the line by itself, if it doesn't reach below it.
                let low = Box(part).bottom, near = abs(low - base) < level.tall * 0.7 && !Self.low.contains(letter)
                return (letter, placed(part, Level(base: near ? low : base, tall: 1, climb: 0)))
            }
        }
        let alone = max(median(levels), least)
        // The sentences: how high the small letters are there is the measure for all.
        var words: [(row: Int, text: [String], ink: Ink)] = [], gaps: [Double] = [], talls: [Double] = [], pens: [Double] = []
        for (at, one) in rows.enumerated() where !one.0.single {
            let texts = one.0.text.split(separator: " ").map { $0.map(String.init) }
            guard let level = level(one.1), level.tall > least, let parts = parted(one.1, into: texts.count) else { found.unclear.append(at); continue }
            talls.append(level.tall)
            pens += one.1.flatMap { $0.map(\.w) }
            let boxes = parts.map { Box($0) }
            gaps += zip(boxes, boxes.dropFirst()).map { ($1.left - $0.right) / level.tall }
            for (text, part) in zip(texts, parts) { words.append((at, text, inOrder(placed(part, level), one.1, level))) }
        }
        found.hand.tall = talls.isEmpty ? alone : median(talls)
        found.hand.pen = median(pens.nonempty ?? single.flatMap { $0.ink.flatMap { $0.map(\.w) } })
        if !gaps.isEmpty { found.hand.space = min(max(median(gaps), 0.8), 3) }
        // Letters by themselves come out larger than in a sentence. Here they get the same measure.
        var looks: [String: [Look]] = [:], forms: [String: [Hand.Form]] = [:]
        for (letter, ink) in single {
            let high = Box(ink).height / alone, k = (Self.small.contains(letter) && high > 0 ? (1 + 0.6 * (1 / high - 1)) : 1) / alone
            let ink = ink.map { $0.map { Hand.Dot($0.x * k, $0.y * k, $0.w / found.hand.tall) } }, left = Box(ink).left
            let form = ink.map { $0.map { Hand.Dot($0.x - left, $0.y, $0.w) } }
            if let look = Look(form) { looks[letter, default: []].append(look) }
            forms[letter, default: []].append(Hand.Form(ink: form, alone: true))
        }
        let alones = looks
        let patience = Patience()
        // The second time it also knows how the letters look within words.
        var cuts: [(row: Int, cut: Cut)] = []
        for round in 0..<2 {
            let known = looks
            var parts = [[Cut]](repeating: [], count: words.count)
            // No word needs another one, so all of the processor can work at them.
            parts.withUnsafeMutableBufferPointer { parts in
                DispatchQueue.concurrentPerform(iterations: words.count) { parts[$0] = letters(words[$0].ink, words[$0].text, known, patience) ?? [] }
            }
            cuts = zip(words, parts).flatMap { word, parts in parts.map { (word.row, $0) } }
            guard patience.still() else {
                found.unclear = rows.indices.filter { !rows[$0].0.single }
                return found
            }
            guard round == 0 else { break }
            let usual = median(cuts.map(\.cut.off))
            for (_, cut) in cuts where cut.off < usual { if let look = Look(cut.ink) { looks[cut.letter, default: []].append(look) } }
        }
        let usual = median(cuts.map(\.cut.off))
        for (_, cut) in cuts where cut.off < min(usual * 1.7, 0.6) {
            // The same measure for all, as not every row was written equally large.
            let high = Box(cut.ink).height, wanted = small.contains(cut.letter) ? 1 : forms[cut.letter]?.first { $0.alone }.map { Box($0.ink).height }
            let k = high > 0.1 && cut.letter.first?.isLetter == true ? min(max(pow((wanted ?? high) / high, 0.8), 0.6), 1.3) : 1
            let ink = cut.ink.map { $0.map { Hand.Dot($0.x * k, $0.y * k, $0.w) } }, dots = ink.flatMap { $0 }, piece = Piece(dots)
            let odd = (alones[cut.letter] ?? []).reduce(1e9) { min($0, unlike(piece, $1, 1e9)) } / Double(max(dots.count, 1))
            // Hebrew letters stand apart, and the rows have enough of each.
            if right, forms[cut.letter]?.isEmpty == false { continue }
            let form = Hand.Form(ink: ink, joinsLeft: cut.left, joinsRight: cut.right, odd: odd < 9 ? odd : 0)
            // The bar of a “t” isn't such a line.
            forms[cut.letter, default: []].append(barred.contains(cut.letter) ? form : form.trimmed)
        }
        found.cuts = cuts
        if right {
            forms = forms.mapValues { $0.map { form in
                let wide = Box(form.ink).right
                return Hand.Form(ink: form.ink.map { $0.map { Hand.Dot(wide - $0.x, $0.y, $0.w) } }, joinsLeft: form.joinsRight, joinsRight: form.joinsLeft, alone: form.alone, odd: form.odd)
            } }
        }
        found.hand.forms = forms
        return found
    }

    /// Parting sorted the strokes by where they are. Here they are again as they were written.
    private static func inOrder(_ part: Ink, _ whole: Ink, _ level: Level) -> Ink {
        let order = placed(whole, level)
        return part.sorted { a, b in (order.firstIndex { $0 == a } ?? 0) < (order.firstIndex { $0 == b } ?? 0) }
    }

    /// Letters that reach below the line, or signs that don't stand on it; and letters that are as high as an “a”.
    static let low = Set("gjpqyfQ,;ЩЦДщцдруфзçןףץךקJ-+=–·'\"".map(String.init)), small = Set("acemnorsuvwxzагеиклмнопстхчшъьэюяı".map(String.init))

    /// Where single letters stand, by those of them that don't reach below the line.
    private static func stands(_ letters: [String], _ parts: [Ink]) -> Double? {
        return zip(letters, parts).filter { !low.contains($0.0) }.map { Box($0.1).bottom }.nonempty.map(median)
    }
}

private extension Array {
    var nonempty: Self? { isEmpty ? nil : self }
}
