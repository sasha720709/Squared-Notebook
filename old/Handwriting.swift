import Foundation
import PencilKit
import SwiftUI

/// Reads handwriting on the device, without an AI: ML Kit from Google, which knows Hebrew too. It reads words,
/// one line at a time, but no formulas. Every language is a small download of its own.
actor Handwriting {
    static let shared = Handwriting()

    /// Those that can be chosen, with the names that ML Kit has for them.
    static let all: [String] = ["en", "he", "ru", "ar", "uk", "de", "fr", "es", "it", "pt", "pl"].filter { model($0) != nil }

    /// The chosen languages in words.
    static func names(_ chosen: String) -> String {
        let all = chosen.split(separator: " ").map { Locale.current.localizedString(forLanguageCode: String($0))?.localizedCapitalized ?? String($0) }
        return all.isEmpty ? String(localized: "Not set up") : all.joined(separator: ", ")
    }

    /// The languages that were chosen and are here.
    static var languages: [String] {
        (UserDefaults.standard.string(forKey: "handwriting") ?? "").split(separator: " ").map(String.init).filter(here)
    }

    static func model(_ language: String) -> DigitalInkRecognitionModel? {
        for tag in [language, language == "en" ? "en-US" : language == "pt" ? "pt-PT" : language] {
            if let known = DigitalInkRecognitionModelIdentifier(forLanguageTag: tag) { return DigitalInkRecognitionModel(modelIdentifier: known) }
        }
        return nil
    }

    static func here(_ language: String) -> Bool {
        model(language).map { ModelManager.modelManager().isModelDownloaded($0) } ?? false
    }

    private var readers: [String: DigitalInkRecognizer] = [:]

    /// What it says, line by line, and all that it could say, to be searched.
    func read(_ drawing: PKDrawing) async -> (text: String, all: String)? {
        let languages = Self.languages
        guard !languages.isEmpty else { return nil }
        var text: [String] = [], all: [String] = []
        for line in Self.lines(drawing) {
            let ink = MLKitDigitalInkRecognition.Ink(strokes: Self.strokes(line))
            var best = (text: "", sense: -1.0)
            for language in languages {
                let says = await read(ink, language)
                guard let first = says.first else { continue }
                all += says.prefix(3)
                let sense = languages.count == 1 ? 1 : await Self.sense(first, language)
                if sense > best.sense { best = (first, sense) }
            }
            if !best.text.isEmpty { text.append(best.text) }
        }
        return (text.joined(separator: "\n"), all.joined(separator: "\n"))
    }

    private func read(_ ink: MLKitDigitalInkRecognition.Ink, _ language: String) async -> [String] {
        if readers[language] == nil, let model = Self.model(language) {
            readers[language] = DigitalInkRecognizer.digitalInkRecognizer(options: DigitalInkRecognizerOptions(model: model))
        }
        guard let reader = readers[language] else { return [] }
        return await withCheckedContinuation { done in
            reader.recognize(ink: ink) { result, _ in done.resume(returning: result?.candidates.map(\.text) ?? []) }
        }
    }

    /// How much of it is made of real words, to tell in which language a line is written.
    @MainActor private static func sense(_ text: String, _ language: String) -> Double {
        guard let known = UITextChecker.availableLanguages.first(where: { $0.hasPrefix(language) }) else { return 0.5 }
        let checker = UITextChecker(), words = text.split { !$0.isLetter }.map(String.init).filter { $0.count > 1 }
        guard !words.isEmpty else { return 0.4 }
        let right = words.filter { checker.rangeOfMisspelledWord(in: $0, range: NSRange(location: 0, length: $0.utf16.count), startingAt: 0, wrap: false, language: known).location == NSNotFound }
        return Double(right.map(\.count).reduce(0, +)) / Double(words.map(\.count).reduce(0, +))
    }

    /// The strokes of each line, from top to bottom, in the order they were written. Drawings, long lines and
    /// the highlighter are left out.
    static func lines(_ drawing: PKDrawing) -> [[PKStroke]] {
        let ink = drawing.strokes.filter { $0.ink.inkType != .marker && !$0.renderBounds.isNull }
        let heights = ink.map(\.renderBounds.height).filter { $0 > 5 }.sorted()
        guard !heights.isEmpty else { return [] }
        let tall = min(max(heights[heights.count / 2], 10), 80)
        struct Line { var strokes: [(at: Int, stroke: PKStroke)]; var box: CGRect; var middle: CGFloat }
        func apart(_ one: CGRect, _ two: CGRect) -> CGFloat { max(one.minX - two.maxX, two.minX - one.maxX, 0) }
        var lines: [Line] = []
        for (at, stroke) in ink.enumerated() {
            let box = stroke.renderBounds
            guard box.height < tall * 4.5, box.width < tall * 12 else { continue }
            // Most often it goes on where the last one was; a dot belongs to what is under it.
            let near = lines.indices.suffix(12).filter { abs(lines[$0].middle - box.midY) < tall * 0.9 && apart(lines[$0].box, box) < tall * 3 }
            if let line = near.min(by: { abs(lines[$0].middle - box.midY) < abs(lines[$1].middle - box.midY) }) {
                let count = CGFloat(min(lines[line].strokes.count, 6))
                lines[line].middle = (lines[line].middle * count + box.midY) / (count + 1)
                lines[line].box = lines[line].box.union(box)
                lines[line].strokes.append((at, stroke))
            } else {
                lines.append(Line(strokes: [(at, stroke)], box: box, middle: box.midY))
            }
        }
        // Parts of one line that were written at different times.
        var whole: [Line] = []
        for line in lines.sorted(by: { $0.middle < $1.middle }) {
            if let at = whole.lastIndex(where: { abs($0.middle - line.middle) < tall * 0.6 && apart($0.box, line.box) < tall * 2 }) {
                whole[at].strokes += line.strokes
                whole[at].box = whole[at].box.union(line.box)
            } else {
                whole.append(line)
            }
        }
        return whole.filter { $0.strokes.count > 1 || $0.box.width > tall }.map { $0.strokes.sorted { $0.at < $1.at }.map(\.stroke) }
    }

    private static func strokes(_ line: [PKStroke]) -> [MLKitDigitalInkRecognition.Stroke] {
        var clock = 0, all: [MLKitDigitalInkRecognition.Stroke] = []
        for stroke in line {
            let start = clock
            // What the eraser has left of it.
            let parts = stroke.mask == nil ? [Array(stroke.path)] : stroke.maskedPathRanges.map { Array(stroke.path.interpolatedPoints(in: $0, by: .distance(3))) }
            for part in parts where !part.isEmpty {
                var points: [StrokePoint] = []
                for point in part {
                    let place = point.location.applying(stroke.transform)
                    clock = max(clock, start + Int(point.timeOffset * 1000))
                    points.append(StrokePoint(x: Float(place.x), y: Float(place.y), t: clock))
                }
                all.append(MLKitDigitalInkRecognition.Stroke(points: points))
            }
            clock += 150
        }
        return all
    }
}

/// Which languages are read without an AI.
struct HandwritingSection: View {
    @Environment(Reading.self) private var reading
    @AppStorage("handwriting") private var chosen = ""
    @State private var coming: Set<String> = []
    @State private var failed = false

    private var list: [String] { chosen.split(separator: " ").map(String.init) }

    var body: some View {
        Section {
            if list.isEmpty { picker("Handwriting language", "") }
            ForEach(list, id: \.self) { language in picker(language == list.first ? "Handwriting language" : "Also", language) }
                .onDelete { gone in gone.map { list[$0] }.forEach { choose($0, false) } }
            if !list.isEmpty, !left.isEmpty {
                Menu {
                    ForEach(left, id: \.self) { language in Button(name(language)) { choose(language, true) } }
                } label: { Label("Add another language", systemImage: "plus") }
            }
        } footer: {
            Text(failed ? "The language could not be downloaded. Check the connection and choose it again." : "The words you write are found on this device, without an AI. Each language is a small download from Google, whose reader (ML Kit) also reports to Google how it is used, but not what you write. Choose only those you write in. Formulas are left to the AI.")
        }
        .onReceive(NotificationCenter.default.publisher(for: .mlkitModelDownloadDidSucceed)) { _ in Task { await came() } }
        .onReceive(NotificationCenter.default.publisher(for: .mlkitModelDownloadDidFail)) { _ in
            Task {
                failed = true
                chosen = list.filter { Handwriting.here($0) }.joined(separator: " ")
                coming = []
            }
        }
    }

    /// Those that aren't chosen yet.
    private var left: [String] { Handwriting.all.filter { !list.contains($0) } }

    private func name(_ language: String) -> String { Locale.current.localizedString(forLanguageCode: language)?.localizedCapitalized ?? language }

    /// One language, in a menu with the others. Nothing takes it away.
    private func picker(_ title: LocalizedStringKey, _ language: String) -> some View {
        Picker(selection: Binding { language } set: { new in
            guard new != language else { return }
            let place = list.firstIndex(of: language)
            if !language.isEmpty { choose(language, false) }
            if !new.isEmpty { choose(new, true, at: place) }
        }) {
            Text("None").tag("")
            ForEach(Handwriting.all.filter { $0 == language || !list.contains($0) }, id: \.self) { Text(name($0)).tag($0) }
        } label: {
            HStack {
                Text(title)
                if coming.contains(language) { ProgressView().padding(.leading, 6) }
            }
        }
        .pickerStyle(.menu)
    }

    private func choose(_ language: String, _ on: Bool, at place: Int? = nil) {
        failed = false
        var new = list.filter { $0 != language }
        if on { new.insert(language, at: min(place ?? new.count, new.count)) }
        chosen = new.joined(separator: " ")
        guard let model = Handwriting.model(language) else { return }
        if on, !Handwriting.here(language) {
            coming.insert(language)
            ModelManager.modelManager().download(model, conditions: ModelDownloadConditions(allowsCellularAccess: true, allowsBackgroundDownloading: true))
        } else if on {
            Task { await reading.read() }
        } else {
            coming.remove(language)
        }
    }

    private func came() async {
        coming = coming.filter { !Handwriting.here($0) }
        await reading.read()
    }
}

final class DigitalInkRecognitionModelIdentifier { init?(forLanguageTag: String) { return nil } }
final class DigitalInkRecognitionModel { init(modelIdentifier: DigitalInkRecognitionModelIdentifier) {} }
final class ModelDownloadConditions { init(allowsCellularAccess: Bool, allowsBackgroundDownloading: Bool) {} }
final class ModelManager {
    static func modelManager() -> ModelManager { ModelManager() }
    func isModelDownloaded(_ model: DigitalInkRecognitionModel) -> Bool { false }
    func download(_ model: DigitalInkRecognitionModel, conditions: ModelDownloadConditions) {}
}
final class DigitalInkRecognizerOptions { init(model: DigitalInkRecognitionModel) {} }
struct FakeCandidate { let text: String }
struct FakeResult { let candidates: [FakeCandidate] }
final class DigitalInkRecognizer {
    static func digitalInkRecognizer(options: DigitalInkRecognizerOptions) -> DigitalInkRecognizer { DigitalInkRecognizer() }
    func recognize(ink: MLKitDigitalInkRecognition.Ink, completion: @escaping (FakeResult?, Error?) -> Void) { completion(nil, nil) }
}
enum MLKitDigitalInkRecognition {
    final class Ink { init(strokes: [Stroke]) {} }
    final class Stroke { init(points: [StrokePoint]) {} }
}
final class StrokePoint { init(x: Float, y: Float, t: Int) {} }
extension Notification.Name {
    static let mlkitModelDownloadDidSucceed = Notification.Name("s"), mlkitModelDownloadDidFail = Notification.Name("f")
}
