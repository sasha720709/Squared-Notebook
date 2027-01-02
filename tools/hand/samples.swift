// How well the app finds the letters of somebody it has never seen, and how long that takes. Each of the general styles is
// taken away once and then is the hand of somebody who leans and writes narrower or wider than it: so it is known how each
// letter was really written. "off" is how far the learned letters are from that, "bad" are those where something else was taken.
//   bash tools/docked.sh bash tools/hand/samples.sh <worktree of the app> [en|ru|he|all] [climb] [short] [wander]
// "climb": each line climbs or falls a little, as on paper without lines. "short": two words in a line, as in a list.
// "wander": sixty lines one after the other. The letters must stay on the line and as large as they were.
import Foundation
typealias Dot = Hand.Dot
setvbuf(stdout, nil, _IONBF, 0)
let general = try! JSONDecoder().decode(Learner.General.self, from: Data(contentsOf: URL(fileURLWithPath: "Letters.json")))
var dice = Hand.Dice(state: 7)
let only = CommandLine.arguments.dropFirst().first ?? "all", wanders = CommandLine.arguments.contains("wander")
let climbs = CommandLine.arguments.contains("climb"), short = CommandLine.arguments.contains("short")
/// Somebody whose hand nobody knows: like one of the styles, but leaning and as wide as they like. The learner doesn't get that style.
struct Writer {
    let style: Int, lean: Double, wide: Double, messy: Double
    var rest: Learner.General { Learner.General(letters: general.letters.mapValues { $0.filter { $0.style != style } }) }
    func truth(_ letter: String) -> [[Dot]] {
        let all = general.inks(letter)
        return (all.first { $0.style == style } ?? all[0]).ink.map { $0.map { Dot(($0.x - $0.y * lean) * wide, $0.y, $0.w) } }
    }
    func line(_ text: String, _ seed: UInt64, _ began: Double) -> Learner.Line {
        var hand = Hand()
        (hand.tall, hand.pen, hand.styles) = (9, 1.3, [style])
        for letter in Set(text.filter { !$0.isWhitespace }.map(String.init)) { hand.forms[letter] = [Hand.Form(ink: truth(letter).map { Learner.even($0, 0.06) })] }
        hand.right = Hand.isRight(text)
        let climb = climbs ? dice.about(0.025) : 0
        let ink = hand.write(text, seed: seed).flatMap(\.ink).map { line in
            var (a, b) = (0.0, 0.0)
            return line.map { dot in a = a * 0.9 + dice.about(messy); b = b * 0.9 + dice.about(messy); return Dot((dot.x + a) * 9 + 80, (dot.y + b + climb * dot.x) * 9 + 100, 1.3) }
        }
        return Learner.Line(text: text, ink: ink, began: began)
    }
}
let en = ["The determinant of a triangular matrix is the product", "A graph is connected if there is a path between", "Dynamic programming stores the answers of smaller", "The running time is measured by the number of steps",
          "Every finite group of prime order is cyclic and has", "We show by induction that the claim holds for every", "The expected value of a sum is the sum of", "An algorithm is correct if it stops with the right output"]
let ru = ["Определитель треугольной матрицы равен нулю", "Граф называется связным если есть путь", "Время работы измеряется числом сравнений", "Математическое ожидание суммы двух величин",
          "Каждая конечная группа простого порядка", "Докажем по индукции что утверждение верно"]
let he = ["הדטרמיננטה של מטריצה משולשית היא מכפלת", "גרף הוא קשיר אם קיים מסלול בין כל", "זמן הריצה נמדד במספר ההשוואות", "כל חבורה סופית מסדר ראשוני היא ציקלית"]
struct Sum { var far = 0.0, count = 0, bad = 0, letters = 0, wanted = 0, time = 0.0 }
var sums: [String: Sum] = [:]
func judge(_ name: String, _ hand: Hand, _ who: Writer, _ texts: [String], _ time: Double) {
    let wanted = Set(texts.joined().filter { $0.isLetter }.map(String.init))
    var one = Sum()
    (one.wanted, one.time) = (wanted.count, time)
    for letter in wanted {
        guard let forms = hand.forms[letter], !forms.isEmpty else { continue }
        one.letters += 1
        let truth = who.truth(letter)
        // What is written first is what is written most: the first four.
        for form in forms.prefix(4) { let far = Learner.far(form.ink, truth); one.far += far; one.count += 1; if far > 0.2 { one.bad += 1 } }
    }
    print(String(format: "%@ style %d lean %.2f wide %.2f: %.2f s, %d of %d letters, off %.3f, bad %d of %d", name, who.style, who.lean, who.wide, time, one.letters, one.wanted, one.far / Double(max(one.count, 1)), one.bad, one.count))
    var all = sums[name] ?? Sum()
    all.far += one.far; all.count += one.count; all.bad += one.bad; all.letters += one.letters; all.wanted += one.wanted; all.time += time
    sums[name] = all
}
func clock<T>(_ what: () -> T) -> (T, Double) { let begun = Date(); let it = what(); return (it, Date().timeIntervalSince(begun)) }
if wanders {
    // A whole notebook, line after line: do the letters wander, or grow?
    for (name, texts, style) in [("he", he, 9), ("he", he, 12), ("en", en, 7), ("en", en, 5), ("ru", ru, 10)] where only == "all" || only == name {
        let who = Writer(style: style, lean: 0.1, wide: 1, messy: 0.012)
        var hand = Hand(), says: [String] = []
        for k in 0..<60 {
            // The words of all the lines in another order every time, as no line comes twice.
            var words = texts.flatMap { $0.split(separator: " ").map(String.init) }
            for a in stride(from: words.count - 1, to: 0, by: -1) { words.swapAt(a, Int(dice.next() * Double(a + 1)) % (a + 1)) }
            let line = who.line(words.prefix(7).joined(separator: " "), UInt64(k + 50), 700_000_000 + Double(k) * 200)
            hand = Learner.learn([line], who.rest, hand).hand
            if [0, 4, 9, 19, 29, 39, 49, 59].contains(k) {
                var low: [Double] = [], size: [Double] = [], far: [Double] = []
                for (letter, forms) in hand.forms where Character(letter).isLetter { for form in forms.prefix(4) {
                    let a = Learner.Box(form.ink), b = Learner.Box(who.truth(letter))
                    low.append((a.top + a.bottom - b.top - b.bottom) / 2); far.append(Learner.far(form.ink, who.truth(letter)))
                    if b.height > 0.5 { size.append(a.height / b.height) }
                } }
                let middle = Learner.median(low)
                says.append(String(format: "%d: %.2f ±%.2f x%.2f off %.2f", k + 1, middle, Learner.median(low.map { abs($0 - middle) }) * 1.48, Learner.median(size), Learner.median(far)))
            }
        }
        print(name, style, says.joined(separator: " | "))
    }
} else {
    let ways: [(Double, Double)] = [(0, 1), (0.25, 0.85), (-0.1, 1.25), (0.4, 1.05)]
    func lists(_ texts: [String]) -> [String] {
        guard short else { return texts }
        return texts.flatMap { text in
            let words = text.split(separator: " ")
            return stride(from: 0, to: words.count, by: 2).map { words[$0..<min($0 + 2, words.count)].joined(separator: " ") }
        }
    }
    for (name, texts, styles) in [("en", lists(en), [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]), ("ru", lists(ru), [0, 8, 10, 11]), ("he", lists(he), [9, 12])] where only == "all" || only == name {
        for (at, style) in styles.enumerated() {
            let (lean, wide) = ways[at % ways.count], who = Writer(style: style, lean: lean, wide: wide, messy: 0.012)
            // Four lines at once, as of an old notebook.
            let some = short ? 16 : 4, old = texts.prefix(some).enumerated().map { who.line($1, UInt64($0 + 1), 700_000_000 + Double($0) * 20) }
            let (all, time) = clock { Learner.learn(old, who.rest, Hand()).hand }
            judge(name + " at once", all, who, Array(texts.prefix(some)), time)
            // And one after the other, as somebody writes them.
            var hand = Hand(), sum = 0.0
            for (k, text) in texts.enumerated() {
                let line = who.line(text, UInt64(k + 50), 700_100_000 + Double(k) * 20), (new, took) = clock { Learner.learn([line], who.rest, hand).hand }
                hand = new
                sum += took
            }
            judge(name + " one by one", hand, who, texts, sum)
        }
    }
    print("")
    for (name, one) in sums.sorted(by: { $0.key < $1.key }) {
        print(String(format: "ALL %@: %.1f s, %d of %d letters, off %.4f, bad %.1f %% of %d", name, one.time, one.letters, one.wanted, one.far / Double(max(one.count, 1)), 100 * Double(one.bad) / Double(max(one.count, 1)), one.count))
    }
}
