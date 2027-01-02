"""Makes a copy of the app that can be tested: python3 prepare.py <app> <here>

The app itself is never changed. In the copy, everything that would go out to the internet goes to stub.py on the
same machine, Google's reader for handwriting is left out (it doesn't run in the simulator), and there are two more
targets: Inside (tests that call the app's own code) and Hands (tests that use it like a person)."""
import pathlib, re, shutil, sys
app, here = map(pathlib.Path, sys.argv[1:3])
code = app / 'SquaredNotebook'
missing, strange = [], []

def change(name, old, new, need=True, count=0):
    file = code / name
    text = file.read_text() if file.exists() else ''
    if old not in text:
        if need: missing.append(f'{name}: {old[:70]}')
        return
    file.write_text(text.replace(old, new, count or -1))

# In the sample of one's handwriting only an Apple Pencil writes (build 244), and a simulator has none.
change('OwnHand.swift', 'canvas.drawingPolicy = .default', 'canvas.drawingPolicy = .anyInput', need=False)

# 0. What became of a tap on a page, for tests that ask.
if '-taps' in sys.argv:
    say = lambda what: '_ = { () -> Void in let file = "/tmp/night/notes.txt"; if let h = FileHandle(forWritingAtPath: file) { h.seekToEndOfFile(); h.write(Data(("  app: " + ' + what + ' + "\\n").utf8)); try? h.close() } }()\n'
    change('StripView.swift', '    @objc private func tapped(_ tap: UITapGestureRecognizer) {\n', '    @objc private func tapped(_ tap: UITapGestureRecognizer) {\n        ' + say('"tapped, selecting \\(selecting) \\(selected) caught \\(-caught.timeIntervalSinceNow) goal \\(String(describing: goal)) glides \\(views.values.filter { $0.canvas.isDecelerating }.count) still \\(desk?.still == true) page \\(at)"'))
    change('StripView.swift', '    @objc private func tappedTwice(_ tap: UITapGestureRecognizer) {\n', '    @objc private func tappedTwice(_ tap: UITapGestureRecognizer) {\n        ' + say('"twice, on a page \\(page(at: tap.location(in: self)) != nil) hints \\(hints(at: tap.location(in: self))) clings \\(views.values.filter { $0.clings }.count)"'))
    change('PageView.swift', 'after pause: TimeInterval) -> ((PageView) -> Void)? {\n', 'after pause: TimeInterval) -> ((PageView) -> Void)? {\n        ' + say('"line: tap \\(Stroke.isTap(new, zoom: canvas.zoomScale)) signs \\(tool?.signs == true) tool \\(String(describing: tool)) pause \\(pause) others \\(old().count) ring \\(old().last.map { Stroke.ring($0) != nil } ?? false) at \\(new.renderBounds)"'))
    change('PageView.swift', 'held: Bool = false) -> ((PageView) -> Void)? {\n', 'held: Bool = false) -> ((PageView) -> Void)? {\n        ' + say('"circle? tap \\(tap) others \\(old.count) ring \\(old.last.flatMap { Stroke.ring($0) }.map { Stroke.outline($0).bounds }.debugDescription) shares \\(old.dropLast().map { one in old.last.flatMap { Stroke.ring($0) }.map { Self.share(one, in: Stroke.outline($0).cgPath) } ?? -1 })"'))
# 1. The outside world.
STUB = 'http://127.0.0.1:8787'
for host in ['https://api.anthropic.com', 'https://generativelanguage.googleapis.com', 'https://www.googleapis.com/drive', 'https://www.googleapis.com/upload', 'https://oauth2.googleapis.com']:
    found = False
    for file in code.rglob('*.swift'):
        text = file.read_text()
        if host in text:
            found = True
            file.write_text(text.replace(host, host.replace('https://www.googleapis.com', STUB).replace('https://api.anthropic.com', STUB).replace('https://generativelanguage.googleapis.com', STUB).replace('https://oauth2.googleapis.com', STUB)))
    # Without syncing nothing is sent up any more.
    if not found and 'upload' not in host: missing.append('address ' + host)
change('Qwen.swift', 'https://huggingface.co', STUB + '/qwen', need=False)
change('Qwen.swift', 'https://www.modelscope.cn', STUB + '/qwen', need=False)
change('Google.swift', 'https://accounts.google.com/o/oauth2/v2/auth', STUB + '/auth')
change('AI.swift', 'https://api.openai.com/v1/', STUB + '/openai/v1/', need=False)
change('AI.swift', 'https://api.deepseek.com', STUB + '/deepseek', need=False)
change('AI.swift', 'https://api.moonshot.ai', STUB + '/kimi', need=False)
# Our own cloud and the university: made-up ones as well.
if (code / 'Remote.swift').exists():
    change('Remote.swift', 'https://mcp.open-write.app', STUB + '/cloud')
    change('Remote.swift', 'of: "https:", with: "wss:"', 'of: "http:", with: "ws:"')
if (code / 'Moodle.swift').exists():
    # Since there are several universities, the first of them is the made-up one. Without https, which the app asks for otherwise.
    if (code / 'Schools.swift').exists():
        change('Schools.swift', '"moodle.bgu.ac.il/moodle"', '"' + STUB + '/campus"')
        change('Schools.swift', '"https://" + root', '(root.hasPrefix("http") ? "" : "https://") + root')
        change('Moodle.swift', '(parts.scheme, parts.query, parts.fragment) = ("https", nil, nil)', '(parts.scheme, parts.query, parts.fragment) = (parts.host == "127.0.0.1" ? "http" : "https", nil, nil)')
        change('Moodle.swift', 'URL(string: site.wwwroot)?.scheme == "https"', 'URL(string: site.wwwroot)?.scheme != nil')
    else: change('Moodle.swift', 'https://moodle.bgu.ac.il/moodle', STUB + '/campus')
    change('Moodle.swift', 'url.scheme == "https" && ', '')
# Whatever is new and goes out has to be looked at here first. Links that the user taps are no danger, and neither are these.
fine = {'claude.ai', 'claude.com', 'apps.apple.com', 'example.com', 'www.w3.org', 'aistudio.google.com', 'console.anthropic.com', 'platform.claude.com', 'platform.openai.com', 'platform.deepseek.com', 'platform.moonshot.ai', 'platform.kimi.ai', 'www.googleapis.com', 'sasha720709.github.io', 'myaccount.google.com'}

# 2. The handwriting reader.
for file in code.rglob('*.swift'):
    text = file.read_text()
    if 'MLKit' in text:
        file.write_text(re.sub(r'^import MLKit\w+\n', '', text, flags=re.M).replace('MLKitDigitalInkRecognition.', 'NoReader.'))
(code / 'NoReader.swift').write_text('''import Foundation
enum NoReader { struct Ink { var strokes: [Stroke] }; struct Stroke { var points: [StrokePoint] } }
struct StrokePoint { var x: Float, y: Float, t: Int }
struct DigitalInkRecognitionModelIdentifier { let tag: String; init?(forLanguageTag tag: String) { self.tag = tag } }
class DigitalInkRecognitionModel { init(modelIdentifier: DigitalInkRecognitionModelIdentifier) {} }
struct DigitalInkRecognizerOptions { init(model: DigitalInkRecognitionModel) {} }
struct InkCandidate { var text = "" }
struct InkResult { var candidates: [InkCandidate] = [] }
class DigitalInkRecognizer {
    static func digitalInkRecognizer(options: DigitalInkRecognizerOptions) -> DigitalInkRecognizer { DigitalInkRecognizer() }
    func recognize(ink: NoReader.Ink, completion: @escaping (InkResult?, Error?) -> Void) { completion(InkResult(), nil) }
}
struct ModelDownloadConditions { init(allowsCellularAccess: Bool, allowsBackgroundDownloading: Bool) {} }
class ModelManager {
    static func modelManager() -> ModelManager { ModelManager() }
    func isModelDownloaded(_ model: DigitalInkRecognitionModel) -> Bool { false }
    @discardableResult func download(_ model: DigitalInkRecognitionModel, conditions: ModelDownloadConditions) -> Progress { Progress() }
}
extension Notification.Name {
    static let mlkitModelDownloadDidSucceed = Notification.Name("no.reader.yes"), mlkitModelDownloadDidFail = Notification.Name("no.reader.no")
}
''')

# 3. A file can be handed over with a launch argument, as another app would do it.
file = code / 'LibraryView.swift'
text = file.read_text()
asks = r'''\1.task { if let p = UserDefaults.standard.string(forKey: "asks") { try? await Task.sleep(for: .seconds(1)); asked = [URL(fileURLWithPath: p)] } }''' if 'var asked' in text else ''   # older ones don't ask
new, n = re.subn(r'(\n[ \t]*)(\.onOpenURL \{)', r'\1.onAppear { if arrived.isEmpty, let p = UserDefaults.standard.string(forKey: "import") { arrived = [URL(fileURLWithPath: p)] } }' + asks + r'\1\2', text, count=1)
if n: file.write_text(new)
else: missing.append('LibraryView.swift: .onOpenURL')

# A clean start, and a key, without going through the settings each time.
change('SquaredApp.swift', '    init() {\n', '''    init() {
        let words = ProcessInfo.processInfo.arguments
        if words.contains("-wipe") {
            for one in Provider.allCases { Key.save(nil, for: one); Key.allow(one, nil) }
            for one in ["google", "account", "remote"] { Secret(name: one, whenLocked: true).save(nil) }
            Secret(name: "moodle").save(nil); Secret(name: "moodle school").save(nil)
            for place in [URL.documentsDirectory, .cachesDirectory, .applicationSupportDirectory, .temporaryDirectory] {
                for file in (try? FileManager.default.contentsOfDirectory(at: place, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: file) }
            }
            UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
        }
// Where several companies have keys that look the same, its name comes first: "kimi:sk-demo".
        if let at = words.firstIndex(of: "-withkey"), words.count > at + 1 {
            let parts = words[at + 1].split(separator: ":", maxSplits: 1).map(String.init), key = parts.last ?? ""
            let whose = (parts.count > 1 ? Provider(rawValue: parts[0]) : nil) ?? (Provider.of(key) as Provider?) ?? .claude
            Key.save(key, for: whose); Key.allow(whose, true)
        }
        // The sign-in of the made-up university, without its page.
        if let at = words.firstIndex(of: "-moodle"), words.count > at + 1 { Secret(name: "moodle").save(words[at + 1]) }
''', count=1)

# What the app notes about its own steps is kept beside the results: starting anew deletes it there.
change('Steps.swift', '        let time = Date.now\n', '''        let time = Date.now
        queue.async {
            let file = "/tmp/night/out/steps.txt"
            if !FileManager.default.fileExists(atPath: file) { try? Data().write(to: URL(filePath: file)) }
            if let h = FileHandle(forWritingAtPath: file) { _ = try? h.seekToEnd(); try? h.write(contentsOf: Data("\\(time.formatted(date: .omitted, time: .standard))  \\(what)\\n".utf8)); try? h.close() }
        }
''', need=False)

# 4. The settings of the copy.
plist = app / 'Info.plist'
text = plist.read_text().replace('$(GOOGLE_CLIENT_ID)', '' if 'store' in sys.argv else '1234-demo.apps.googleusercontent.com')
# The App Store edition of the newest app: a file edition.txt beside the tests.
if (here / 'edition.txt').exists():
    text, n = re.subn(r'(<key>AppStoreEdition</key>\s*)<(?:true|false)/>', r'\1<true/>', text)
    if not n: missing.append('Info.plist: AppStoreEdition')
plist.write_text(text.replace('</dict>\n</plist>', '\t<key>NSAppTransportSecurity</key>\n\t<dict><key>NSAllowsLocalNetworking</key><true/><key>NSAllowsArbitraryLoads</key><true/></dict>\n</dict>\n</plist>'))

# 5. Two more targets.
project = app / 'SquaredNotebook.xcodeproj/project.pbxproj'
text = project.read_text()
bundle = re.search(r'PRODUCT_BUNDLE_IDENTIFIER = ([\w.]+);', text)[1]
APP = 'B00000000000000000000010'
def section(kind, body):
    global text
    mark = f'/* End {kind} section */'
    if mark in text: text = text.replace(mark, body + mark)
    else: text = text.replace('\tobjects = {\n', f'\tobjects = {{\n\n/* Begin {kind} section */\n{body}{mark}\n', 1)
def into(pattern, line):
    global text
    text, n = re.subn(pattern, lambda m: m[0] + line, text, count=1, flags=re.S)
    if not n: missing.append('project: ' + pattern)
refs = []
for at, (name, kind, more) in enumerate([
        ('Inside', 'unit-test', 'BUNDLE_LOADER = "$(TEST_HOST)";\n\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/SquaredNotebook.app/SquaredNotebook";'),
        ('Hands', 'ui-testing', 'TEST_TARGET_NAME = SquaredNotebook;')], 1):
    i = lambda n: f'C{at}00000000000000000000{n:02d}'
    shutil.copytree(here / name, app / name)
    section('PBXContainerItemProxy', f'\t\t{i(1)} = {{isa = PBXContainerItemProxy; containerPortal = B00000000000000000000001; proxyType = 1; remoteGlobalIDString = {APP}; remoteInfo = SquaredNotebook; }};\n')
    section('PBXFileReference', f'\t\t{i(2)} = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = {name}.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};\n')
    section('PBXFileSystemSynchronizedRootGroup', f'\t\t{i(3)} = {{isa = PBXFileSystemSynchronizedRootGroup; path = {name}; sourceTree = "<group>"; }};\n')
    for n, phase in [(4, 'Sources'), (5, 'Frameworks'), (6, 'Resources')]:
        section(f'PBX{phase}BuildPhase', f'\t\t{i(n)} = {{isa = PBX{phase}BuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};\n')
    section('PBXTargetDependency', f'\t\t{i(7)} = {{isa = PBXTargetDependency; target = {APP}; targetProxy = {i(1)}; }};\n')
    section('PBXNativeTarget', f'\t\t{i(8)} = {{isa = PBXNativeTarget; buildConfigurationList = {i(9)}; buildPhases = ({i(4)}, {i(5)}, {i(6)}, ); buildRules = (); dependencies = ({i(7)}, ); fileSystemSynchronizedGroups = ({i(3)}, ); name = {name}; productName = {name}; productReference = {i(2)}; productType = "com.apple.product-type.bundle.{kind}"; }};\n')
    settings = f'''CODE_SIGN_STYLE = Automatic; CURRENT_PROJECT_VERSION = 1; MARKETING_VERSION = 1.0; GENERATE_INFOPLIST_FILE = YES;
				LD_RUNPATH_SEARCH_PATHS = ("$(inherited)", "@executable_path/Frameworks", "@loader_path/Frameworks", );
				PRODUCT_BUNDLE_IDENTIFIER = {bundle}.{name.lower()}; PRODUCT_NAME = "$(TARGET_NAME)"; SWIFT_VERSION = 5.0; TARGETED_DEVICE_FAMILY = "1,2";
				{more}'''
    for n, way in [(10, 'Debug'), (11, 'Release')]:
        section('XCBuildConfiguration', f'\t\t{i(n)} = {{isa = XCBuildConfiguration; buildSettings = {{ {settings} }}; name = {way}; }};\n')
    section('XCConfigurationList', f'\t\t{i(9)} = {{isa = XCConfigurationList; buildConfigurations = ({i(10)}, {i(11)}, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }};\n')
    into(r'\n\t\t\ttargets = \(', f'\n\t\t\t\t{i(8)},')
    into(r'TargetAttributes = \{', f'\n\t\t\t\t\t{i(8)} = {{ CreatedOnToolsVersion = 26.0; TestTargetID = {APP}; }};')
    into(r'B00000000000000000000002 = \{.*?children = \(', f'\n\t\t\t\t{i(3)},')
    into(r'B00000000000000000000003 /\* Products \*/ = \{.*?children = \(', f'\n\t\t\t\t{i(2)},')
    refs.append(f'''         <TestableReference skipped = "NO" parallelizable = "NO">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{i(8)}" BuildableName = "{name}.xctest" BlueprintName = "{name}" ReferencedContainer = "container:SquaredNotebook.xcodeproj"></BuildableReference>
         </TestableReference>
''')
project.write_text(text)
scheme = app / 'SquaredNotebook.xcodeproj/xcshareddata/xcschemes/SquaredNotebook.xcscheme'
text = scheme.read_text()
assert '      </Testables>' in text
scheme.write_text(text.replace('      </Testables>', ''.join(refs) + '      </Testables>', 1))

# The simulator has too little for a private AI. The iPads and iPhones in the pictures have enough.
if 'store' in sys.argv: change('Qwen.swift', "nonisolated static let fits = ProcessInfo", "nonisolated static let fits = true || ProcessInfo", need=False); change('Qwen.swift', 'LocalAI.fits && ProcessInfo.processInfo.physicalMemory > $0.memory', 'LocalAI.fits && 9_000_000_000 > $0.memory', need=False)

for file in code.rglob('*.swift'):
    for host in set(re.findall(r'https://([\w.-]+)', file.read_text())) - fine: strange.append(f'{file.name}: {host}')
if strange: print('Addresses in the app that nobody has looked at here:\n' + '\n'.join(sorted(strange)))

if missing:
    print('The app has changed, and prepare.py has to follow:\n' + '\n'.join(missing))
    sys.exit(1)
