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
        /// The line it comes from, by the time that was begun. A line that has grown is learned anew.
        var line: Double?
    }

    var forms: [String: [Form]] = [:]
    /// How high a small letter is, in points, and how wide the line.
    var tall = 9.0, pen = 1.2
    /// The distance between words.
    var space = 1.6
    var right = false
    /// Those of the styles in `Learner.General` that are most like it, the nearest first.
    var styles: [Int]?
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

    /// With letters as people write in general, for those of this text that nobody has seen from this person yet.
    func filled(_ text: String, _ general: Learner.General) -> Hand {
        var hand = self
        for letter in missing(text) {
            // In the style that this hand is nearest to; any other is still better than a gap.
            let inks = general.inks(letter)
            guard let one = (styles ?? []).lazy.compactMap({ style in inks.first { $0.style == style } }).first ?? inks.first else { continue }
            hand.forms[letter] = [Form(ink: one.ink.map { Learner.even($0, 0.06).map { Dot($0.x, $0.y, pen / tall) } })]
        }
        return hand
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
        return Hand.Form(ink: ink.map { $0.map { Hand.Dot(wide - $0.x, $0.y, $0.w) } }, joinsLeft: joinsRight, joinsRight: joinsLeft, alone: alone, odd: odd, line: line)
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
        mutating func add(_ box: Box) { (left, top, right, bottom) = (min(left, box.left), min(top, box.top), max(right, box.right), max(bottom, box.bottom)) }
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

    // MARK: Where the line is

    static func median(_ all: [Double]) -> Double { all.isEmpty ? 0 : all.sorted()[all.count / 2] }

    /// By the ink alone. A line that climbs has some of it in every row of its box, so it is laid level first.
    static func level(_ ink: Ink) -> Level? {
        let climb = climb(ink)
        guard var level = turns(flat(ink, climb)) else { return nil }
        level.climb += climb
        return level
    }

    private static func flat(_ ink: Ink, _ climb: Double) -> Ink { climb == 0 ? ink : ink.map { $0.map { Hand.Dot($0.x, $0.y - climb * $0.x, $0.w) } } }

    /// Roughly: so that the ink lies in the fewest rows. A short line has to show it more clearly.
    private static func climb(_ ink: Ink) -> Double {
        let box = Box(ink), step = box.height / 60, spare = box.width * 0.15
        guard box.width > 0, box.width.isFinite, box.height.isFinite, box.height * 300 > box.width else { return 0 }
        let all = ink.flatMap { even($0, max(step, box.width / 2000)) }, dots = all.count > 1500 ? stride(from: 0, to: all.count, by: all.count / 750).map { all[$0] } : all
        func close(_ climb: Double) -> Double {
            var rows = [Double](repeating: 0, count: 62 + Int(spare / step))
            for dot in dots { rows[min(max(Int((dot.y - climb * (dot.x - box.middle) - box.top + spare / 2) / step), 0), rows.count - 1)] += 1 }
            return rows.reduce(0) { $0 + $1 * $1 }
        }
        var climb = 0.0, best = close(0) * (1 + 0.3 * box.height / box.width)
        for at in 1...30 {
            for one in [-0.005 * Double(at), 0.005 * Double(at)] {
                let much = close(one)
                if much > best { (climb, best) = (one, much) }
            }
        }
        return climb
    }

    /// From where the ink turns: most letters turn at the line and at the height of an “a”.
    private static func turns(_ ink: Ink) -> Level? {
        let box = Box(ink)
        guard box.height > 0 else { return nil }
        var lows: [(x: Double, y: Double)] = [], highs: [(x: Double, y: Double)] = [], rows = [Double](repeating: 0, count: 60)
        // Lines that are drawn with the ruler have hardly any height: they would have millions of places.
        let fine = ink.map { even($0, max(box.height / 60, box.width / 8000)) }
        // A minus or a dot says nothing about the height of letters: every place of it is a turn.
        let high = ink.map { Box([$0]).height > box.height * 0.25 }, some = high.contains(true)
        for (number, line) in fine.enumerated() where line.count > 2 && (high[number] || !some) {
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

    /// Only what has some height: no dots, no dashes, and nothing that is drawn below the line.
    private static func upright(_ ink: Ink) -> Box {
        let all = Box(ink), high = ink.filter { Box([$0]).height > all.height * 0.25 }
        return high.isEmpty ? all : Box(high)
    }

    /// Where the top and the lower end of these letters are, as this hand writes them.
    private static func reach(_ word: [String], _ hand: Hand) -> (top: Double, bottom: Double, width: Double)? {
        var top = Double.infinity, bottom = -Double.infinity, width = -0.15
        for letter in word {
            let boxes = (hand.forms[letter] ?? []).map { Box($0.ink) }
            guard !boxes.isEmpty else { return nil }
            top = min(top, median(boxes.map(\.top)))
            bottom = max(bottom, median(boxes.map(\.bottom)))
            width += median(boxes.map(\.width)) + 0.15
        }
        return top < bottom ? (top, bottom, width) : nil
    }

    /// A short line turns too seldom to be measured by that. But it is known what each of its parts says, and so how high it
    /// reaches and where it ends: this is the line, its climb and the height that fit most of them.
    private static func fitted(_ parts: [Ink], _ texts: [[String]], _ hand: Hand, _ usual: Double?) -> (level: Level, off: Double)? {
        var places: [(x: Double, y: Double, by: Double, sure: Double)] = [], wide: [(Double, Double)] = []
        for (part, text) in zip(parts, texts) {
            guard let reach = reach(text, hand) else { continue }
            // A sign such as = or - may stand higher or lower.
            let box = Box(part), sure = reach.bottom - reach.top > 0.9 && text.contains { $0.first.map { $0.isLetter || $0.isNumber } == true } ? 1.0 : 0.3
            places += [(box.middle, box.top, reach.top, sure), (box.middle, box.bottom, reach.bottom, sure)]
            wide.append((box.width, reach.width))
        }
        guard places.contains(where: { $0.sure > 0.5 }) || places.count == 2 * parts.count, let high = places.map(\.by).min(), let low = places.map(\.by).max(), low - high > 0.2 else { return nil }
        let top = places.map(\.y).min() ?? 0, bottom = places.map(\.y).max() ?? 0, middle = places.map(\.x).reduce(0, +) / Double(places.count)
        guard bottom > top else { return nil }
        var tall = (bottom - top) / (low - high), base = bottom - low * tall, climb = 0.0
        if let usual { tall = min(max(tall, usual * 0.6), usual * 1.6); base = (top + bottom) / 2 - (low + high) / 2 * tall }
        func off(_ one: (x: Double, y: Double, by: Double, sure: Double)) -> Double { (one.y - base - climb * (one.x - middle) - tall * one.by) / (0.15 * tall) }
        for _ in 0..<8 {
            // Three unknowns. What fits badly has less to say the next time.
            var a = [[0.0, 0, 0], [0, 1 / (0.04 * 0.04), 0], [0, 0, 0]], b = [0.0, 0, 0]
            if let usual { a[2][2] += 1 / (0.04 * usual * usual); b[2] += 1 / (0.04 * usual) }
            for one in places {
                let way = off(one), much = one.sure / (1 + way * way) / (0.0225 * tall * tall), row = [1, one.x - middle, one.by]
                for i in 0..<3 {
                    for j in 0..<3 { a[i][j] += much * row[i] * row[j] }
                    b[i] += much * row[i] * one.y
                }
            }
            let whole = det(a)
            guard abs(whole) > 1e-12 else { break }
            func with(_ i: Int) -> Double { var c = a; for k in 0..<3 { c[k][i] = b[k] }; return det(c) / whole }
            let (one, two, three) = (with(0), with(1), with(2))
            guard one.isFinite, two.isFinite, three.isFinite, three > 0 else { break }
            (base, climb, tall) = (one, min(max(two, -0.15), 0.15), three)
        }
        let sure = places.map(\.sure).reduce(0, +), rest = places.map { $0.sure * log(1 + off($0) * off($0)) }.reduce(0, +) / sure
        // Parts that are far too wide or narrow for what they say are others than these.
        let widths = wide.map { min(abs(log(max($0.0, 0.1) / max($0.1 * tall, 0.1))), 2) }.reduce(0, +) / Double(max(wide.count, 1))
        return (Level(base: base - climb * middle, tall: tall, climb: climb), rest + widths)
    }

    private static func det(_ a: [[Double]]) -> Double {
        let one = a[1][1] * a[2][2] - a[1][2] * a[2][1], two = a[1][0] * a[2][2] - a[1][2] * a[2][0], three = a[1][0] * a[2][1] - a[1][1] * a[2][0]
        return a[0][0] * one - a[0][1] * two + a[0][2] * three
    }

    /// Which ink says which of these signs, in a line that stands there: from the left on, so that each part is about as wide
    /// and as high as what it says. The gaps that were read count for little, as they are often others than those on the paper.
    /// Signs that touch stay together.
    private static func shared(_ lines: [(box: Box, ink: [Hand.Dot])], _ signs: [(letter: String, ends: Bool)], _ hand: Hand, _ level: Level) -> (texts: [[String]], parts: [Ink], off: Double)? {
        let n = lines.count, m = signs.count, looks = signs.map { reach([$0.letter], hand) }, tall = level.tall
        // The least that the first signs cost with the first lines, and where the last part of that began.
        var least = [[Double]](repeating: [Double](repeating: .infinity, count: n + 1), count: m + 1), from = [[(Int, Int)]](repeating: [(Int, Int)](repeating: (0, 0), count: n + 1), count: m + 1)
        least[0][0] = 0
        func far(_ off: Double) -> Double { log(1 + off * off) }
        for i in 0..<m {
            for a in 0..<n where least[i][a] < .infinity {
                var box = lines[a].box
                for b in a..<min(a + 6, n) {
                    box.add(lines[b].box)
                    var top = Double.infinity, bottom = -Double.infinity, width = -0.15, unknown = false
                    let line = level.base + level.climb * box.middle, gap = b + 1 < n ? (lines[b + 1].box.left - box.right) / tall : 0
                    for j in i..<min(i + 14, m) {
                        if let look = looks[j] { (top, bottom, width) = (min(top, look.top), max(bottom, look.bottom), width + look.width + 0.15) } else { (width, unknown) = (width + 0.9, true) }
                        // Every further sign in the same part says less about where it is.
                        var cost = least[i][a] + 4 * Double(j - i) + far((box.width / tall - width) / (0.15 + 0.25 * width))
                        cost += unknown ? 1 : far((box.top - line - top * tall) / (0.2 * tall)) + far((box.bottom - line - bottom * tall) / (0.2 * tall))
                        if b + 1 < n, signs[j].ends ? gap < 0.25 : gap > 1 { cost += 0.3 }
                        if cost < least[j + 1][b + 1] { (least[j + 1][b + 1], from[j + 1][b + 1]) = (cost, (i, a)) }
                    }
                }
            }
        }
        guard least[m][n] < .infinity else { return nil }
        var texts: [[String]] = [], parts: [Ink] = [], at = (m, n)
        while at.0 > 0 {
            let start = from[at.0][at.1]
            texts.insert(signs[start.0..<at.0].map(\.letter), at: 0)
            parts.insert(lines[start.1..<at.1].map(\.ink), at: 0)
            at = start
        }
        return (texts, parts, least[m][n] / Double(m))
    }

    /// A short line, such as a sum or a few words: where it stands, and which ink says what. Nothing for longer ones, which are
    /// measured otherwise.
    private static func short(_ ink: Ink, _ text: String, _ general: General, _ hand: Hand, _ usual: Double?) -> (level: Level, texts: [[String]], parts: [Ink])? {
        guard text.filter(\.isLetter).count < 14, !text.unicodeScalars.contains(where: { (0x590...0x8FF).contains($0.value) }) else { return nil }
        let usual = usual ?? (hand.forms.count > 5 ? hand.tall : nil), hand = hand.filled(text, general)
        let lines = ink.filter { !$0.isEmpty }.map { (box: Box([$0]), ink: $0) }.sorted { $0.box.middle < $1.box.middle }
        let signs = text.split(whereSeparator: \.isWhitespace).flatMap { word in word.enumerated().map { (letter: String($0.element), ends: $0.offset == word.count - 1) } }
        guard let all = reach(signs.map(\.letter).filter { reach([$0], hand) != nil }, hand), lines.count < 80, signs.count < 60 else { return nil }
        var best: (level: Level, texts: [[String]], parts: [Ink])?, least = Double.infinity
        for climb in [0, -0.03, 0.03, -0.06, 0.06] {
            // At first the whole box says how high it is, if it climbs like this.
            let box = Box(flat(ink, climb)), high = box.height / max(all.bottom - all.top, 0.3), tall = usual.map { min(max(high, $0 * 0.6), $0 * 1.6) } ?? high
            guard tall > 0 else { continue }
            var level = Level(base: (box.top + box.bottom) / 2 - (all.top + all.bottom) / 2 * tall, tall: tall, climb: climb)
            for _ in 0..<3 {
                guard let one = shared(lines, signs, hand, level), let now = fitted(one.parts, one.texts, hand, usual) else { break }
                if one.off < least { (best, least) = ((now.level, one.texts, one.parts), one.off) }
                level = now.level
            }
        }
        return best
    }

    /// The same by what the line says: one of digits alone is higher than one of small letters, and it isn't to be taken for them.
    /// `usual` is how high this person's small letters are in other lines.
    static func level(_ ink: Ink, _ text: String, _ general: General, _ hand: Hand, _ usual: Double? = nil) -> Level? {
        if let one = short(ink, text, general, hand, usual) { return one.level }
        let usual = usual ?? (hand.forms.count > 5 ? hand.tall : nil), hand = hand.filled(text, general)
        var climb = climb(ink)
        if !text.contains(where: \.isLetter) {
            // Too few turns to go by: the digits themselves, each as high as this person, or people in general, write it.
            let digits = text.filter(\.isNumber).compactMap { hand.forms[String($0)]?.first }.map { Box($0.ink) }
            // Two or three of them say little about how the line climbs.
            climb *= min(Double(digits.count) / 6, 1)
            let boxes = flat(ink, climb).map { Box([$0]) }, most = boxes.map(\.height).max() ?? 0, high = boxes.filter { $0.height > most * 0.5 }
            guard most > 0, !high.isEmpty, !digits.isEmpty else { return nil }
            let tall = median(high.map(\.height)) / max(median(digits.map(\.height)), 0.5)
            return Level(base: median(high.map(\.bottom)) - median(digits.map(\.bottom)) * tall, tall: tall, climb: climb)
        }
        let ink = flat(ink, climb)
        guard var level = turns(ink) else { return nil }
        if let line = hand.write(text).first {
            let box = upright(ink), same = upright(line.ink), short = text.filter(\.isLetter).count < 14
            let own = turns(line.ink).flatMap { $0.tall > 0.4 && $0.tall < 3 ? $0 : nil }
            if let own {
                level.tall /= own.tall
                // Measured where it begins, which is at the right for Hebrew: what the app writes climbs a little too.
                level.base -= (own.base + own.climb * (Hand.isRight(text) ? line.width : 0)) * level.tall
            }
            // A longer line is measured to a hair by its turns. A word has too few of them: there the height of the whole box,
            // and how high this person writes elsewhere, have a say too.
            if same.height > 0.3, box.height > 0 {
                let whole = box.height / same.height, far = own == nil ? .infinity : abs(log(level.tall / whole))
                if short || far > 0.7 {
                    let tall = own == nil ? whole : usual.map { median([level.tall, whole, $0]) } ?? (far > 0.3 ? whole : level.tall)
                    level = Level(base: box.bottom - same.bottom * tall, tall: tall, climb: 0)
                }
            }
        }
        level.climb += climb
        return level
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
        let lates = late.map { ($0, Box([$0])) }, known = text.map { looks[$0] ?? [] }
        guard places.count > m, known.allSatisfy({ !$0.isEmpty }) else { return nil }
        let widths = known.map { $0.map(\.box.width) }, usual = widths.map(median), widest = widths.map { $0.max() ?? 1 }
        let longest = known.map { $0.map(\.dots.count).max() ?? 20 }, all = known.map { $0.reduce(0) { $0 + $1.dots.count } }
        // From 0 to 1: where each letter would end if all were as wide as usual, where each place is, and how far these two
        // may be apart. The third letter of ten isn't looked for at the end of the word.
        var ends = [0.0], along = [0.0], reach = -Double.infinity
        for wide in usual { ends.append(ends[ends.count - 1] + wide + 0.15) }
        ends = ends.map { $0 / ends[m] }
        let whole = Box([main.map(\.dot)]), loose = 0.12 + 1.6 / Double(m)
        for one in main { reach = max(reach, one.dot.x); along.append((reach - whole.left) / max(whole.width, 0.01)) }

        /// The likeliest way to part it at these places: how many dots lie before the end of each letter. Near an earlier way, if there is one.
        func parted(_ places: [(at: Int, cost: Double)], _ near: [Int]? = nil) -> [Int]? {
            let count = places.count, none = Double.infinity
            guard count > m else { return nil }
            var best = [[Double]](repeating: [Double](repeating: none, count: count), count: m + 1), from = [[Int]](repeating: [Int](repeating: 0, count: count), count: m + 1)
            best[0][0] = 0
            var work = 0
            for i in 1..<count {
                guard patience.still(work) else { return nil }
                work = 0
                // The letters that may end here, and the pieces that do.
                let here = (1...m).filter { k in
                    guard i >= k, count - 1 - i >= m - k, k < m || i == count - 1 else { return false }
                    return near.map { abs($0[k] - places[i].at) < 7 } ?? (k == m || abs(along[places[i].at] - ends[k]) < loose)
                }
                guard let first = here.first, let last = here.last else { continue }
                let most = longest[(first - 1)..<last].max() ?? 20, broad = widest[(first - 1)..<last].max() ?? 1
                var box = Box(), j = i - 1, filled = places[i].at, starts: [(at: Int, size: Int, piece: Piece)] = []
                while j >= first - 1 {
                    while filled > places[j].at { filled -= 1; box.add(main[filled].dot) }
                    let size = places[i].at - places[j].at
                    if size > most * 3 + 24 || box.width > broad * 2.2 + 1.3 { break }
                    if size > 1, here.contains(where: { best[$0 - 1][j] < none }) {
                        var dots = main[places[j].at..<places[i].at].map(\.dot)
                        for (line, over) in lates where over.middle > box.left - 0.15 && over.middle < box.right + 0.15 { dots += line }
                        starts.append((j, size, Piece(dots, box)))
                    }
                    j -= 1
                }
                for k in here {
                    // Those as wide as this letter usually is come first: then most of the others are given up at once.
                    for one in starts.sorted(by: { abs($0.piece.main.width - usual[k - 1]) < abs($1.piece.main.width - usual[k - 1]) }) {
                        let limit = best[k][i] - best[k - 1][one.at] - places[i].cost
                        guard limit > 0, one.size <= longest[k - 1] * 3 + 24, one.piece.main.width <= widest[k - 1] * 2.2 + 1.3 else { continue }
                        work += (one.piece.dots.count / 8 + 1) * all[k - 1]
                        let off = known[k - 1].reduce(limit) { min($0, unlike(one.piece, $1, $0)) }
                        if off < limit { (best[k][i], from[k][i]) = (best[k - 1][one.at] + places[i].cost + off, one.at) }
                    }
                }
            }
            guard best[m][count - 1] < none else { return nil }
            var at = [count - 1]
            for k in stride(from: m, to: 0, by: -1) { at.insert(from[k][at[0]], at: 0) }
            return at.map { places[$0].at }
        }
        // First at every other place, which takes a quarter of the time, and then exactly.
        let rough = places.filter { $0.at % 4 == 0 || $0.cost == 0 }
        guard let first = rough.count > m ? parted(rough) ?? parted(places) : parted(places), let at = parted(places, first) else { return nil }
        var cuts: [Cut] = []
        for k in 0..<m {
            let (a, b) = (at[k], at[k + 1])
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
        let dots: [Hand.Dot], box: Box, main: Box
        private(set) var xs: [SIMD8<Float>] = [], ys: [SIMD8<Float>] = []

        init(_ dots: [Hand.Dot], _ main: Box? = nil) {
            (self.dots, box) = (dots, Box([dots]))
            self.main = main ?? box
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

    /// A line of a notebook, in points, and what it says.
    struct Line {
        var text: String
        var ink: Ink
        /// When it was begun.
        var began = 0.0
    }

    /// How people write in general, in a few styles: the first letters are found with it.
    /// `Letters.json` holds the middle lines of letters from open fonts (SIL Open Font License): Caveat, Patrick Hand, Kalam,
    /// Handlee, Nothing You Could Do, Reenie Beanie, Indie Flower, Cedarville Cursive, Marck Script, Bad Script, Neucha,
    /// Gveret Levin and Playpen Sans Hebrew.
    struct General: Codable {
        struct Letter: Codable { let style: Int; let lines: [[Int]] }
        let letters: [String: [Letter]]

        func inks(_ letter: String) -> [(style: Int, ink: Ink)] {
            (letters[letter] ?? []).map { one in (one.style, one.lines.map { line in stride(from: 0, to: line.count - 1, by: 2).map { Hand.Dot(Double(line[$0]) / 50, Double(line[$0 + 1]) / 50, 0.14) } }) }
        }
    }

    private struct Word { var line: Int, began: Double, text: [String], ink: Ink }

    /// Nobody writes smaller than this, in points. Dots and dashes instead of letters have no height, and measured by it
    /// everything would become endlessly large.
    private static let least = 3.0
    /// So many forms of a letter are kept, the newest first: nobody writes alike on every day.
    static let most = 8

    /// What these lines teach, added to what is known of this hand. The newest line comes last.
    static func learn(_ lines: [Line], _ general: General, _ hand: Hand = Hand()) -> (hand: Hand, cuts: [(line: Int, cut: Cut)]) {
        var hand = hand, cuts: [(line: Int, cut: Cut)] = [], high: [Double] = [], pens: [Double] = [], gaps: [Double] = []
        let patience = Patience(), again = Set(lines.map(\.began))
        hand.forms = hand.forms.compactMapValues { $0.filter { $0.line.map { !again.contains($0) } ?? true }.nonempty }
        // How high this person writes, by all of these lines: a single word says little about that.
        let talls = lines.compactMap { line in level(line.ink, line.text, general, hand).map { (tall: $0.tall, long: line.text.filter(\.isLetter).count > 13) } }, long = talls.filter(\.long)
        let usual = long.count > 1 ? median(long.map(\.tall)) : talls.count > 3 ? median(talls.map(\.tall)) : nil
        for right in [false, true] {
            // Hebrew is turned over, so that it also runs to the right while the letters are looked for.
            func turned(_ ink: Ink) -> Ink { right ? ink.map { $0.map { Hand.Dot(-$0.x, $0.y, $0.w) } } : ink }
            var words: [Word] = []
            for (at, line) in lines.enumerated() where Hand.isRight(line.text) == right {
                // In a sum the gaps are often read otherwise than they were written. Words teach more as a whole.
                let ink = turned(line.ink), sum = line.text.contains { $0.isNumber || "=+*/<>·×".contains($0) } ? short(ink, line.text, general, hand, usual) : nil, texts = sum?.texts.map { (letters: $0, turned: false) } ?? ordered(line.text, right)
                guard !texts.isEmpty, let level = sum?.level ?? level(ink, line.text, general, hand, usual), level.tall > least, let parts = sum?.parts ?? parted(ink, into: texts.count) else { continue }
                high.append(level.tall)
                pens += ink.flatMap { $0.map(\.w) }
                let boxes = parts.map { Box($0) }
                gaps += zip(boxes, boxes.dropFirst()).map { ($1.left - $0.right) / level.tall }
                // A very long one, such as an address, teaches no more and would take many seconds.
                for (text, part) in zip(texts, parts) where text.letters.count <= 20 {
                    let placed = placed(part, level)
                    words.append(Word(line: at, began: line.began, text: text.letters, ink: text.turned ? placed.sorted { Box([$0]).left < Box([$1]).left } : inOrder(placed, ink, level)))
                }
            }
            words = telling(words, hand)
            guard !words.isEmpty else { continue }
            let found = letters(words, general, hand, right, patience)
            for (letter, form) in found.forms { hand.forms[letter] = Array((form + (hand.forms[letter] ?? [])).prefix(most)) }
            cuts += found.cuts
            hand.right = right
            if !right, !found.styles.isEmpty { hand.styles = found.styles }
        }
        if !high.isEmpty { (hand.tall, hand.pen) = (median(high), median(pens)) }
        if gaps.count > 2 { hand.space = min(max(median(gaps), 0.8), 3) }
        return (hand, cuts)
    }

    /// Of many words only those that still teach something, from the newest on and short ones first: every letter about six
    /// times, and not what was written in the last minutes anyway. Twenty lines would take half a minute otherwise.
    private static func telling(_ words: [Word], _ hand: Hand) -> [Word] {
        guard let now = words.map(\.began).max() else { return [] }
        var seen = hand.forms.mapValues { $0.filter { $0.line.map { abs(now - $0) < 600 } ?? false }.count }, taken: Set<Int> = []
        for short in [true, false] {
            for at in words.indices.reversed() where (words[at].text.count < 9) == short && words[at].text.contains(where: { seen[$0, default: 0] < 6 }) {
                for letter in words[at].text { seen[letter, default: 0] += 1 }
                taken.insert(at)
            }
        }
        return taken.sorted().map { words[$0] }
    }

    /// The words as they stand on the paper, from where the line begins. In a Hebrew line numbers run the other way.
    private static func ordered(_ text: String, _ right: Bool) -> [(letters: [String], turned: Bool)] {
        var all: [(letters: [String], turned: Bool)] = [], other: [(letters: [String], turned: Bool)] = []
        for word in text.split(whereSeparator: \.isWhitespace) {
            let turned = right && !Hand.isRight(word) && word.contains { $0.isLetter || $0.isNumber }
            if turned { other.insert((word.reversed().map(String.init), true), at: 0) } else { all += other + [(word.map(String.init), false)]; other = [] }
        }
        return all + other
    }

    private static func letters(_ words: [Word], _ general: General, _ hand: Hand, _ right: Bool, _ patience: Patience) -> (forms: [String: [Hand.Form]], cuts: [(line: Int, cut: Cut)], styles: [Int]) {
        func turned(_ ink: Ink) -> Ink {
            guard right else { return ink }
            let wide = Box(ink).right
            return ink.map { $0.map { Hand.Dot(wide - $0.x, $0.y, $0.w) } }
        }
        let wanted = Set(words.flatMap(\.text))
        var common: [String: [(style: Int, look: Look)]] = [:], own: [String: [Look]] = [:]
        for letter in wanted {
            common[letter] = general.inks(letter).compactMap { one in Look(turned(one.ink)).map { (one.style, $0) } }
            own[letter] = (hand.forms[letter] ?? []).compactMap { Look(turned($0.ink)) }
        }
        func part(_ words: [Word], _ looks: [String: [Look]]) -> [[Cut]] {
            var parts = [[Cut]](repeating: [], count: words.count)
            // No word needs another one, so all of the processor can work at them.
            parts.withUnsafeMutableBufferPointer { parts in
                DispatchQueue.concurrentPerform(iterations: words.count) { parts[$0] = letters(words[$0].ink, words[$0].text, looks, patience) ?? [] }
            }
            return parts
        }
        // Which of the styles are like this hand: a few words tell it.
        let known = right ? [] : hand.styles ?? []
        let trial = !known.isEmpty ? [] : part(Array(words.filter { (3...8).contains($0.text.count) }.suffix(6)), common.mapValues { $0.map(\.look) }).flatMap { $0 }
        var far: [Int: [Double]] = [:]
        for cut in trial {
            let dots = cut.ink.flatMap { $0 }, piece = Piece(dots)
            for (style, look) in common[cut.letter] ?? [] { far[style, default: []].append(min(unlike(piece, look, 1e9) / Double(max(dots.count, 1)), 1)) }
        }
        let order = far.filter { $0.value.count * 2 > trial.count }.mapValues(median).sorted { $0.value < $1.value }.map(\.key).prefix(4) + known.prefix(4)
        let near = common.mapValues { all in all.filter { order.contains($0.style) }.nonempty.map { Array($0) } ?? Array(all.prefix(3)) }.mapValues { $0.map(\.look) }
        var looks = near.merging(own) { $0 + $1 }, parts: [[Cut]] = [], words = words
        for round in 0..<3 {
            parts = part(words, looks)
            // Now it is known what stands on the line, and each of them is moved to where it does in general. Compared only
            // with what this hand wrote before, the letters would wander up or down, a little with every line.
            for line in Set(words.map(\.line)) {
                let here = words.indices.filter { words[$0].line == line }
                let off = here.flatMap { parts[$0] }.filter { !low.contains($0.letter) && $0.letter.first.map { $0.isLetter || $0.isNumber } == true }.map { cut in Box(cut.ink).bottom - median((near[cut.letter] ?? []).map(\.box.bottom)) }
                guard off.count > 2 else { continue }
                let down = min(max(median(off), -0.5), 0.5)
                for at in here {
                    words[at].ink = words[at].ink.map { $0.map { Hand.Dot($0.x, $0.y - down, $0.w) } }
                    parts[at] = parts[at].map { cut in var cut = cut; cut.ink = cut.ink.map { $0.map { Hand.Dot($0.x, $0.y - down, $0.w) } }; return cut }
                }
            }
            guard patience.still(), round < 2 else { break }
            // Next time it also knows how this hand writes them.
            let good = kept(parts, own, near)
            looks = near.merging(own) { $0 + $1 }
            for (letter, ways) in good { looks[letter, default: []] += ways.prefix(4).compactMap { Look($0.cut.ink) } }
        }
        guard patience.still() else { return ([:], [], []) }
        var forms: [String: [Hand.Form]] = [:]
        for (letter, ways) in kept(parts, own, near) where !ways.isEmpty {
            let best = ways[0].off, heights = ways.map { Box($0.cut.ink).height } + (near[letter] ?? []).map(\.box.height)
            // All with the same measure, as not every word was written equally large.
            let wanted = small.contains(letter) ? 1 : median(heights), plain = letter.first?.isLetter == true
            forms[letter] = ways.filter { $0.off < max(best * 1.5, 0.2) }.prefix(most).map { one in
                var one = one
                let high = Box(one.cut.ink).height, k = plain && high > 0.1 ? min(max(pow(wanted / high, 0.8), 0.6), 1.3) : 1
                one.cut.ink = one.cut.ink.map { $0.map { Hand.Dot($0.x * k, $0.y * k, $0.w) } }
                // Where the pen only touched the paper.
                if plain, !marked.contains(letter) || letter == "x", let whole = one.cut.ink.filter({ Box([$0]).width + Box([$0]).height > 0.3 }).nonempty { one.cut.ink = whole }
                let left = Box(one.cut.ink).left
                let form = Hand.Form(ink: one.cut.ink.map { $0.map { Hand.Dot($0.x - left, $0.y, $0.w) } }, joinsLeft: one.cut.left, joinsRight: one.cut.right, odd: one.off, line: words[one.word].began)
                // The bar of a “t” isn't such a line.
                let whole = barred.contains(letter) ? form : form.trimmed
                return right ? Hand.Form(ink: turned(whole.ink), joinsLeft: whole.joinsRight, joinsRight: whole.joinsLeft, odd: whole.odd, line: whole.line) : whole
            }
        }
        return (forms, zip(words, parts).flatMap { word, parts in parts.map { (word.line, $0) } }, Array(order))
    }

    /// Of every letter those cuts that are most like the others of it, the best first. Words that fit badly are left out:
    /// they were misread, or parted in the wrong place.
    private static func kept(_ parts: [[Cut]], _ own: [String: [Look]], _ near: [String: [Look]]) -> [String: [(cut: Cut, off: Double, word: Int)]] {
        let worth = parts.map { $0.isEmpty ? 1 : $0.reduce(0) { $0 + $1.off } / Double($0.count) }, usual = median(worth.filter { $0 < 1 })
        var all: [String: [(cut: Cut, word: Int)]] = [:]
        for (at, cuts) in parts.enumerated() where worth[at] < min(usual * 1.4, 0.5) {
            for cut in cuts where cut.off < min(usual * 1.7, 0.6) { all[cut.letter, default: []].append((cut, at)) }
        }
        return all.reduce(into: [:]) { done, one in
            let pieces = one.value.map { Piece($0.cut.ink.flatMap { $0 }) }, looks = one.value.map { Look($0.cut.ink) }
            done[one.key] = one.value.indices.map { at in
                let count = Double(max(pieces[at].dots.count, 1))
                let others = ((own[one.key] ?? []) + looks.indices.filter { $0 != at }.compactMap { looks[$0] }).map { unlike(pieces[at], $0, 1e9) / count }.sorted()
                let model = (near[one.key] ?? []).map { unlike(pieces[at], $0, 1e9) / count }.min() ?? 0.4
                // The nearest others, and the more there are, the less counts how people write in general.
                let some = others.prefix(3), mine = some.reduce(0, +) / Double(max(some.count, 1))
                let trust = min(Double(others.count) / 4, 0.8)
                return (one.value[at].cut, mine * trust + model * (1 - trust), one.value[at].word)
            }.filter { $0.1 < 0.5 }.sorted { $0.1 < $1.1 }
        }
    }

    /// Parting sorted the strokes by where they are. Here they are again as they were written.
    private static func inOrder(_ part: Ink, _ whole: Ink, _ level: Level) -> Ink {
        let order = placed(whole, level)
        return part.sorted { a, b in (order.firstIndex { $0 == a } ?? 0) < (order.firstIndex { $0 == b } ?? 0) }
    }

    /// Letters that reach below the line, or signs that don't stand on it; and letters that are as high as an “a”.
    static let low = Set("gjpqyfQ,;ЩЦДщцдруфзçןףץךקJ-+=–·'\"".map(String.init)), small = Set("acemnorsuvwxzагеиклмнопстхчшъьэюяı".map(String.init))
}

private extension Array {
    var nonempty: Self? { isEmpty ? nil : self }
}
