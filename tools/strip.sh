# Puts the app's own code beside a small program that opens notebooks and moves their pages, on the branch "symbols".
# R is the folder with the app's sources, C the folder of the cloud's code where that isn't the one beside them.
R=${R:-/home/claude/squared-notebook/SquaredNotebook}; cd /tmp/sym && rm -rf app && mkdir app && cp $R/*.swift $R/Slides/*.swift app/ && rm -f app/Scanner.swift.bak
[ -d "$R/../Handover" ] && cp "$R"/../Handover/*.swift /tmp/sym/app/
[ -f "$R/../ShareMenu/ShareController.swift" ] && cp "$R/../ShareMenu/ShareController.swift" /tmp/sym/app/
cp $R/Localizable.xcstrings $R/answers.html $R/Guide.json /tmp/sym/
[ -f $R/Letters.json ] && cp $R/Letters.json /tmp/sym/
rm -rf Assets.xcassets && cp -r $R/Assets.xcassets .
rm -rf Stickers; [ -d $R/Stickers ] && cp -r $R/Stickers .
rm -rf Fonts; [ -d $R/Fonts ] && cp -r $R/Fonts .
python3 - <<'P'
import re
p='app/Qwen.swift'; s=open(p).read()
i=s.index("/// What the AI does in the app.")
# The models themselves are only data.
m=s.index("/// One of the open models that can work") if "/// One of the open models that can work" in s else None
kept=s[m:s.index("/// Runs a model on this device")] if m is not None else ""
s='''import CryptoKit
import Observation
import os
import SwiftUI
import Metal

actor Qwen {
    struct Around {
        var active = true
        var open = false
        var asked = 0
        var charging = false
        var working = false
        var stop: (@Sendable () -> Void)?
    }
    static let around = OSAllocatedUnfairLock(initialState: Around())
    @TaskLocal static var behind = false
    static let shared = Qwen()
    func leave() {}
    static func run(_ system: [[String: Any]], _ messages: [[String: Any]], room: Int, _ piece: (String) async -> Void) async throws -> AI.Reply { AI.Reply() }
}

'''+kept+s[i:]
open(p,'w').write(s)
p='app/Handwriting.swift'; s=open(p).read()
s=s.replace("import MLKitCommon\n","").replace("import MLKitDigitalInkRecognition\n","")
s+='''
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
'''
open(p,'w').write(s)
p='app/SquaredApp.swift'; s=open(p).read(); open(p,'w').write(s.replace("@main\n",""))
P
cp try/main.swift app/main.swift
for f in try/*.swift; do [ $f = try/main.swift ] || cp $f app/Try-$(basename $f); done
# Older states of the app, like the store version, don't have what some checks look at.
without() { echo "extension Try { func $1() async {} }" > app/Try-$2.swift; }
[ -f app/Drawer.swift ] || without drawer drawer
[ -f app/Choosing.swift ] || without saves saves
[ -f app/OwnHand.swift ] || without ownHand hand
[ -f app/Nib.swift ] || without inks inks
[ -f app/OnDrive.swift ] || { without drive drive; echo '@MainActor final class OnDrive { init(_ store: Store) {}; func stop() {} }' >> app/Try-drive.swift; sed -i 's/(Self.onDrive ? drive : icloud)/icloud/' app/Try-icloud.swift; }
[ -f app/Upward.swift ] || without upward upward
# The places where notebooks are kept, and our own cloud.
[ -f app/Vault.swift ] || { without vault vault; echo 'extension Gadget { func vaults() async {}; func began() {}; func ended() {} }' >> app/Try-vault.swift; }
if [ -f app/Keeping.swift ]; then echo 'extension Gadget { func keeps() { Keeping.shared.begin([.icloud: icloud, .drive: drive]) } }' > app/Try-keeps.swift; else echo 'extension Gadget { func keeps() {} }' > app/Try-keeps.swift; fi
grep -q "func begin(_ store: Store, _ icloud: ICloud)" app/Guide.swift || echo 'extension Guide { @MainActor static func begin(_ store: Store, _ icloud: ICloud) { begin(store) } }' >> app/Try-keeps.swift
grep -q "func cover" app/Desk.swift || { without early early; without floats float; }
if [ -f app/Tone.swift ]; then cp more/soaks.swift app/Try-soaks.swift; else echo 'extension Try { func soaks() async {} }' > app/Try-soaks.swift; fi
if [ -f app/Hands.swift ]; then cp more/deeds.swift app/Try-deeds.swift; else echo 'extension Try { func deeds() async {} }' > app/Try-deeds.swift; fi
if grep -q "func circles" app/PageView.swift; then cp more/ring.swift app/Try-ring.swift; else printf 'enum Swallowed { static func listen() {} }\nextension Try { func ring() async {} }\n' > app/Try-ring.swift; fi
if [ -f app/Remarks.swift ]; then cp more/marks.swift app/Try-marks.swift; else echo 'extension Try { func marks() async {} }' > app/Try-marks.swift; fi
if [ -f app/Remote.swift ]; then cp more/claude.swift app/Try-claude.swift; rm -rf cloud; mkdir cloud; C=${C:-$R/../cloud}; cp -r "$C"/src "$C"/package.json "$C"/package-lock.json "$C"/wrangler.jsonc "$C"/tsconfig.json $(ls "$C"/apple.mjs 2>/dev/null) cloud/; else echo 'extension Try { func claude() async {} }' > app/Try-claude.swift; fi
[ -f try/ways.py ] && { python3 try/ways.py || exit 1; }
git add -A && git commit -qm "The pages of the app, moved by a small program

Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_014eoQdE9nD4xBRUe3TVd8Kv"; git push -q origin HEAD:refs/heads/symbols 2>&1 | grep -v "remote\|negotiation\|acknowledg"
