import Foundation

/// Finds words in what is known of the pages: here on the device, at once, and without an AI.
enum WordIndex {
    /// The words of a text, without capitals and accents. A Hebrew word is also there without the letters
    /// that are put in front of it, such as “and”, “the” or “in”.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .flatMap { word -> [String] in
                var all = [String(word)], rest = word
                while rest.count > 3, let first = rest.first, "והבלמשכ".contains(first), all.count < 3 {
                    rest = rest.dropFirst()
                    all.append(String(rest))
                }
                return all
            }
            .filter { $0.count > 1 || $0.first?.isNumber == true }
    }

    /// The words of a text, and how often each of them is there.
    private final class Count: Sendable {
        let words: [String: Double]
        init(_ text: String) { words = Dictionary(WordIndex.words(text).map { ($0, 1.0) }, uniquingKeysWith: +) }
    }

    /// Counted once: a search goes through all pages with every letter that is typed.
    nonisolated(unsafe) private static let kept: NSCache<NSString, Count> = {
        let kept = NSCache<NSString, Count>()
        kept.countLimit = 4000
        return kept
    }()

    private static func count(_ text: String) -> [String: Double] {
        if let count = kept.object(forKey: text as NSString) { return count.words }
        let count = Count(text)
        kept.setObject(count, forKey: text as NSString)
        return count.words
    }

    /// How well each text fits a request; 0 if it doesn't. Rare words count more, and long texts have no advantage.
    static func rank(_ texts: [String], _ request: String) -> [Double] {
        let wanted = Set(words(request))
        guard !wanted.isEmpty, !texts.isEmpty else { return texts.map { _ in 0 } }
        let counts = texts.map(count)
        let lengths = counts.map { $0.values.reduce(0, +) }, usual = max(lengths.reduce(0, +) / Double(texts.count), 1)
        var points = texts.map { _ in 0.0 }
        for word in wanted {
            let start = word.prefix(max(4, word.count - 2))
            let hits = counts.map { count -> Double in
                if let exact = count[word] { return exact }
                // Another form of the word: plural, case, or an ending that was read wrongly.
                guard word.count > 4 else { return 0 }
                return count.reduce(0) { $1.key.hasPrefix(start) && abs($1.key.count - word.count) < 4 ? $0 + $1.value * 0.6 : $0 }
            }
            let having = Double(hits.filter { $0 > 0 }.count)
            guard having > 0 else { continue }
            let rare = log(1 + (Double(texts.count) - having + 0.5) / (having + 0.5))
            for index in hits.indices where hits[index] > 0 {
                points[index] += rare * hits[index] * 2.2 / (hits[index] + 1.2 * (0.25 + 0.75 * lengths[index] / usual))
            }
        }
        return points
    }
}
