import Foundation
typealias Dot = Hand.Dot
setvbuf(stdout, nil, _IONBF, 0)
var dice = Hand.Dice(state: UInt64(CommandLine.arguments.dropFirst().first ?? "1")!)
func pick(_ count: Int) -> Int { min(Int(dice.next() * Double(count)), count - 1) }
/// What somebody writes who doesn't do what is asked.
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
let singles = [["abcdefghijklm", "nopqrstuvwxyz", "ABCDEFGHIJKLM", "NOPQRSTUVWXYZ", "0123456789", ".,?!:;()+-=/%'\""], ["אבגדהוזחטיכ", "למנסעפצקרשת", "ךםןףץ", "אבגדהוזחטיכ", "למנסעפצקרשת", "ךםןףץ", "0123456789"]]
let sentences = [["The quick brown fox jumps over a lazy dog", "I write my notes by hand every morning", "We meet at the station before the lesson"], ["כתבתי את הסיכום ביד הבוקר", "ניפגש בתחנה לפני השיעור"]]
var slowest = 0.0, unclear = 0, fine = 0
let end = Date(timeIntervalSinceNow: Double(CommandLine.arguments.dropFirst(2).first ?? "40")!)
var round = 0
while Date() < end {
    round += 1
    let right = pick(2) == 1, all = right ? 1 : 0, same = pick(13), mixed = pick(3) == 0
    var rows: [(row: Row, ink: [[Dot]])] = [], how: [Int] = []
    for text in singles[all] { let k = mixed ? pick(13) : same; how.append(k); rows.append((Row(text: text, single: true, wide: 700), scribble(k, text.count, 700))) }
    for text in sentences[all] { let k = mixed ? pick(13) : same; how.append(k); rows.append((Row(text: text, wide: 700), scribble(k, text.split(separator: " ").count, 700))) }
    let begun = Date()
    print("\(round): \(right ? "he" : "en") \(how)", terminator: "")
    let found = Learner.learn(rows, right: right)
    var long = Date().timeIntervalSince(begun)
    if found.unclear.isEmpty {
        fine += 1
        for text in ["This is how I write.", "ככה נראה כתב היד שלי.", "1 + 1 = 2"] {
            let lines = found.hand.write(text, within: 40, seed: 3)
            if lines.contains(where: { $0.ink.contains { $0.contains { !$0.x.isFinite || !$0.y.isFinite || !$0.w.isFinite } } || !$0.width.isFinite }) { print(" NOT A NUMBER in \(text)", terminator: "") }
        }
        if (try? JSONEncoder().encode(found.hand)) == nil { print(" CAN'T BE KEPT", terminator: "") }
    } else { unclear += 1 }
    long = Date().timeIntervalSince(begun)
    print(" \(Int(long * 1000)) ms, unclear \(found.unclear.count)")
    slowest = max(slowest, long)
}
print("\(round) rounds, \(fine) understood, \(unclear) not, the slowest \(Int(slowest * 1000)) ms")
