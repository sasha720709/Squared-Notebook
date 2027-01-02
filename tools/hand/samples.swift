// Samples as somebody would write them, with made-up letters: every letter has its own shape, a little different each time,
// apart or joined, neat or messy. Says how long the app needs to learn them, what it found, and a number that is the same
// only if the learned hand is exactly the same.
import Foundation
typealias Dot = Hand.Dot
setvbuf(stdout, nil, _IONBF, 0)
struct Sample {
    let language: String, steps: [[Row]], trial: String
    var right: Bool { language == "he" }
    init(_ language: String, _ letters: [[String]], more: [String] = [], _ sentences: [String], _ trial: String) {
        (self.language, self.trial) = (language, trial)
        steps = (letters + [["0123456789", ".,?!:;()+-=/%'\""] + more]).map { $0.map { Row(text: $0, single: true) } } + [sentences.map { Row(text: $0) }]
    }
//SAMPLES
}
var dice = Hand.Dice(state: 7)
/// The shape of a letter in heights of a small letter, from the line upwards (y goes down).
func shape(_ letter: String, _ seed: Int) -> [[Dot]] {
    var own = Hand.Dice(state: UInt64(abs(letter.unicodeScalars.reduce(seed) { $0 &* 31 &+ Int($1.value) })) &+ 1)
    func roll() -> Double { own.next() }
    let one = Character(letter)
    if ".,'".contains(one) { return [[Dot(0, one == "'" ? -1.4 : 0, 0.1), Dot(0.02, one == "'" ? -1.2 : 0.1, 0.1)]] }
    let tall = one.isUppercase || one.isNumber || "bdfhkltбвдё?!()/%".contains(one) ? 1.9 : 1.0, low = "gjpqyуфрщц".contains(one) ? 0.8 : 0.0
    let wide = 0.5 + roll() * 0.7, pieces = roll() < 0.25 ? 2 : 1
    return (0..<pieces).map { piece in
        let count = 4 + Int(roll() * 4)
        var knots = (0..<count).map { k in (x: wide * (Double(k) / Double(count - 1) * 0.6 + roll() * 0.4), y: -tall + roll() * (tall + low)) }
        if piece == 0 { knots[1].y = 0; knots[2].y = -1 }
        var line: [Dot] = []
        for k in 0..<count - 1 {
            let a = knots[max(k - 1, 0)], b = knots[k], c = knots[k + 1], d = knots[min(k + 2, count - 1)]
            for s in 0..<12 { let t = Double(s) / 12, u = t * t, v = u * t
                let x = 0.5 * (2 * b.x + (c.x - a.x) * t + (2 * a.x - 5 * b.x + 4 * c.x - d.x) * u + (3 * b.x - a.x - 3 * c.x + d.x) * v)
                let y = 0.5 * (2 * b.y + (c.y - a.y) * t + (2 * a.y - 5 * b.y + 4 * c.y - d.y) * u + (3 * b.y - a.y - 3 * c.y + d.y) * v)
                line.append(Dot(x, y, 0.1)) }
        }
        return line
    }
}
func written(_ letter: String, _ seed: Int, _ messy: Double) -> [[Dot]] {
    let lean = dice.about(messy), big = 1 + dice.about(messy), tilt = dice.about(messy * 0.5)
    return shape(letter, seed).map { line in var (a, b) = (0.0, 0.0); return line.map { dot in a = a * 0.9 + dice.about(messy * 0.12); b = b * 0.9 + dice.about(messy * 0.12); return Dot((dot.x - dot.y * lean) * big + a, dot.y * big + dot.x * tilt + b, dot.w) } }
}
func wide(_ ink: [[Dot]]) -> (Double, Double) { let all = ink.flatMap { $0.map(\.x) }; return (all.min() ?? 0, all.max() ?? 0) }
func put(_ ink: [[Dot]], _ x: Double, _ y: Double, _ tall: Double) -> [[Dot]] { ink.map { $0.map { Dot(x + $0.x * tall, y + $0.y * tall, $0.w * tall) } } }
let only = CommandLine.arguments.dropFirst().first ?? "en"
for (messy, joined) in [(0.04, false), (0.04, true), (0.15, false), (0.15, true)] {
    for one in Sample.all where only == "all" || only.split(separator: ",").contains(Substring(one.language)) {
        let tall = 14.0
        var rows: [(row: Row, ink: [[Dot]])] = []
        for row in one.steps.flatMap({ $0 }) {
            var ink: [[Dot]] = []
            if row.single {
                let all = row.letters, cell = 700 / Double(all.count)
                for (k, letter) in all.enumerated() { let now = written(letter, 1, messy), (a, b) = wide(now); ink += put(now, (Double(k) + 0.5) * cell - (a + b) / 2 * tall, 50, tall) }
                if one.right { ink = ink.map { $0.map { Dot(700 - $0.x, $0.y, $0.w) } } }
                rows.append((Row(text: row.text, single: true, wide: 700), ink))
            } else {
                var at = 0.0
                for word in row.text.split(separator: " ") {
                    var long: [Dot] = []
                    for letter in word.map(String.init) {
                        let now = written(letter, 1, messy), (a, b) = wide(now), set = put(now, (at - a) * tall, 50, tall)
                        if joined, let first = set.first { long += first; ink += set.dropFirst() } else { ink += set }
                        at += b - a + (joined ? 0.25 : 0.12) + dice.about(messy * 0.3)
                    }
                    if !long.isEmpty { ink.append(long) }
                    at += 0.9
                }
                if one.right { ink = ink.map { $0.map { Dot(at * tall - $0.x, $0.y, $0.w) } } }
                rows.append((Row(text: row.text, wide: max(at * tall, 700)), ink))
            }
        }
        let begun = Date(), found = Learner.learn(rows, right: one.right), long = Date().timeIntervalSince(begun)
        let good = found.cuts.count
        print(one.language, joined ? "joined" : "parted", messy > 0.1 ? "messy" : "neat", String(format: "%.1f s", long), "unclear", found.unclear, "letters", found.hand.forms.count, "cuts", good, { let c = JSONEncoder(); c.outputFormatting = .sortedKeys; var sum = 5381; for byte in try! c.encode(found.hand) { sum = sum &* 33 &+ Int(byte) }; return sum }())
    }
}
