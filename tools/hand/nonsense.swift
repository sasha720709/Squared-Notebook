import Foundation
typealias Dot = Hand.Dot
setvbuf(stdout, nil, _IONBF, 0)
let words = CommandLine.arguments.dropFirst()
var dice = Hand.Dice(state: UInt64(words.first ?? "1")!)
func pick(_ count: Int) -> Int { min(Int(dice.next() * Double(count)), count - 1) }
let general = try! JSONDecoder().decode(Learner.General.self, from: Data(contentsOf: URL(fileURLWithPath: "Letters.json")))

/// What stands where the AI takes something for a line: no letters at all.
func scribble(_ how: Int, _ count: Int, _ wide: Double) -> [[Dot]] {
    let cell = wide / Double(max(count, 1))
    func at(_ k: Int) -> Double { (Double(k) + 0.5) * cell }
    switch how {
    case 0: return (0..<count).map { k in [Dot(at(k), 40, 1)] }
    case 1: return (0..<count).map { k in [Dot](repeating: Dot(at(k), 40, 1), count: 4) }
    case 2: return (0..<count).map { k in (0..<20).map { Dot(at(k) - cell * 0.3 + cell * 0.6 * Double($0) / 19, 40, 1) } }
    case 3: return (0..<count).map { k in (0..<20).map { Dot(at(k) - cell * 0.3 + cell * 0.6 * Double($0) / 19, 40 + dice.about(0.0001), 1) } }
    case 4: return (0..<count).map { k in (0..<30).map { _ in Dot(at(k) + dice.about(cell * 0.3), 42 + dice.about(20), 1) } }
    case 5: return [(0..<400).map { Dot(wide * Double($0) / 399, 42 + 30 * sin(Double($0) / 3), 1) }]
    case 6: return [(0..<200).map { Dot(wide * Double($0) / 199, 42, 1) }]
    case 7: return []
    case 8: return (0..<count * 5).map { _ in let x = dice.next() * wide, y = dice.next() * 84; return (0..<(1 + pick(40))).map { _ in Dot(x + dice.about(6), y + dice.about(6), 1) } }
    case 9: return (0..<count).map { k in (0..<20).map { Dot(at(k), 2 + 80 * Double($0) / 19, 1) } }
    case 10: return (0..<count).map { k in (0..<20).map { Dot(at(k) + cell * 0.25 * cos(Double($0) / 3), 40 + 6 * sin(Double($0) / 3), 1) } }
    case 11: return (0..<count).map { k in (0..<20).map { Dot(at(k) + cell * 0.25 * cos(Double($0) / 3), 40 + 0.05 * sin(Double($0) / 3), 1) } }
    default: return (0..<count).flatMap { k in [(0..<20).map { Dot(at(k) + cell * 0.2 * cos(Double($0) / 3), 40 + 6 * sin(Double($0) / 3), 1) }, [Dot(at(k), 20, 1)]] }
    }
}

let texts = ["The quick brown fox jumps over a lazy dog", "We meet at the station before the lesson", "2 + 2 =", "17 - 9 = 8", "3.14159", "f(x) = x^2 + 3x - 5", "ניפגש בתחנה לפני השיעור", "ביום 15 בינואר ניפגש ב-8:30",
             "Завтра сдаём работу по алгоритмам", "", " ", "…", "—", "=", "?", "1", "a", "I", "i.", "(a)", "∑∫√≤≥", "😀 🎉", "é è ü ñ ç", "A\u{301}\u{302}\u{303}", "\u{202E}abc\u{202C}", "אבג abc 123 דהו", "x\ty\u{00A0}z",
             "supercalifragilisticexpialidocious antidisestablishmentarianism", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "مرحبا كيف الحال", "漢字かな", "T(n) = 2T(n/2) + O(n log n)", "- - - - -", "......", "l1I|!"]

/// Somebody who does write, in one of the styles, each time a little different, and perhaps not what the AI reads there.
func written(_ text: String, _ style: Int, _ tall: Double, _ messy: Double) -> [[Dot]] {
    var hand = Hand()
    (hand.tall, hand.pen, hand.styles) = (tall, tall * 0.14, [style])
    let lines = hand.filled(text, general).write(text, seed: UInt64(pick(1 << 30)))
    return lines.flatMap(\.ink).map { $0.map { Dot($0.x * tall + 80 + dice.about(messy), $0.y * tall + 100 + dice.about(messy), $0.w * tall) } }
}

var slowest = 0.0, learned = 0, letters = 0, slow = ""
let end = Date(timeIntervalSinceNow: Double(words.dropFirst().first ?? "40")!)
var round = 0, kept = Hand()
func bad(_ hand: Hand) -> Bool { !hand.tall.isFinite || !hand.pen.isFinite || !hand.space.isFinite || hand.forms.values.contains { $0.isEmpty || $0.contains { $0.ink.contains { $0.contains { !$0.x.isFinite || !$0.y.isFinite || !$0.w.isFinite } } } } }
while Date() < end {
    round += 1
    if pick(6) == 0 { kept = Hand() }
    let count = 1 + pick(pick(4) == 0 ? 20 : 4), style = pick(14), tall = [9.0, 9, 9, 4, 25, 0.5, 120][pick(7)], messy = [0, 0.2, 0.6, 3][pick(4)], nonsense = pick(4) == 0
    var lines: [Learner.Line] = [], how: [String] = []
    for at in 0..<count {
        let text = texts[pick(texts.count)], wrong = pick(8) == 0 ? texts[pick(texts.count)] : text
        let ink = nonsense || pick(8) == 0 ? scribble(pick(13), max(text.count, 1), 700) : written(text, style, tall, messy)
        how.append("\(text.prefix(12))\(wrong == text ? "" : " read as \(wrong.prefix(12))")")
        lines.append(Learner.Line(text: wrong, ink: ink, began: Double(pick(3) == 0 ? pick(5) : round * 100 + at)))
    }
    let begun = Date()
    print("\(round): \(count) lines, style \(style), \(tall) high, messy \(messy), \(nonsense ? "nonsense, " : "")\(how)", terminator: "")
    let found = Learner.learn(lines, general, kept)
    let long = Date().timeIntervalSince(begun)
    if bad(found.hand) { print(" NOT A NUMBER", terminator: "") }
    learned += found.hand.forms.isEmpty ? 0 : 1
    letters = max(letters, found.hand.forms.count)
    for text in texts {
        let all = found.hand.filled(text, general).write(text, within: [5, 40, .infinity][pick(3)], seed: UInt64(round))
        if all.contains(where: { $0.ink.contains { $0.contains { !$0.x.isFinite || !$0.y.isFinite || !$0.w.isFinite } } || !$0.width.isFinite }) { print(" NOT A NUMBER in “\(text)”", terminator: "") }
        if all.contains(where: { $0.width < 0 || $0.width > 100_000 }) { print(" NOT A NUMBER so wide: “\(text)”", terminator: "") }
    }
    do {
        let data = try JSONEncoder().encode(found.hand), back = try JSONDecoder().decode(Hand.self, from: data)
        if back.forms.count != found.hand.forms.count { print(" CAN'T BE KEPT: other letters", terminator: "") }
        if data.count > 2_000_000 { print(" CAN'T BE KEPT: \(data.count) bytes", terminator: "") }
        kept = back
    } catch { print(" CAN'T BE KEPT: \(error)", terminator: "") }
    print(" \(Int(long * 1000)) ms, \(found.hand.forms.count) letters")
    if long > slowest { (slowest, slow) = (long, "\(count) lines, \(how.joined(separator: ", ").prefix(200))") }
}
// A line that is read once more, grown by a word, is learned anew and not once more.
for (style, text) in [(0, "We meet at the station before the lesson"), (8, "Завтра сдаём работу по алгоритмам"), (12, "ניפגש בתחנה לפני השיעור")] {
    let all = written(text, style, 9, 0.05)
    var hand = Hand()
    for _ in 0..<3 { hand = Learner.learn([Learner.Line(text: text, ink: all, began: 5)], general, hand).hand }
    for (letter, forms) in hand.forms where forms.count > text.filter({ String($0) == letter }).count { print("CAN'T BE: “\(letter)” \(forms.count) times from “\(text)”") }
}
print("\(round) rounds, in \(learned) of them a hand is known, at most \(letters) letters, the slowest \(Int(slowest * 1000)) ms: \(slow)")
