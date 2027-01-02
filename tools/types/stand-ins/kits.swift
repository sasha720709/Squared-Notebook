// MARK: PencilKit

struct PKInk: Equatable, Sendable { typealias InkType = PKInkingTool.InkType; init(_ t: InkType, color: UIColor = .black) {}; var inkType: InkType { no() }; var color: UIColor { get { no() } set {} }; var requiredContentVersion: PKContentVersion { no() } }
struct PKStrokePoint: Sendable, Equatable { init(location: CGPoint, timeOffset: TimeInterval, size: CGSize, opacity: CGFloat, force: CGFloat, azimuth: CGFloat, altitude: CGFloat) {}; init(location: CGPoint, timeOffset: TimeInterval, size: CGSize, opacity: CGFloat, force: CGFloat, azimuth: CGFloat, altitude: CGFloat, secondaryScale: CGFloat) {}; var location: CGPoint { no() }; var timeOffset: TimeInterval { 0 }; var size: CGSize { no() }; var opacity: CGFloat { 0 }; var azimuth: CGFloat { 0 }; var force: CGFloat { 0 }; var altitude: CGFloat { 0 }; var secondaryScale: CGFloat { 0 } }
struct PKStrokePath: RandomAccessCollection, Sendable {
    init() {}
    init<T: Sequence>(controlPoints: T, creationDate: Date) where T.Element == PKStrokePoint {}
    var creationDate: Date { no() }
    var startIndex: Int { 0 }
    var endIndex: Int { 0 }
    subscript(i: Int) -> PKStrokePoint { no() }
    func interpolatedLocation(at: CGFloat) -> CGPoint { no() }
    func interpolatedPoint(at: CGFloat) -> PKStrokePoint { no() }
    struct InterpolatedSlice: Sequence, IteratorProtocol { enum Stride { case distance(CGFloat), time(TimeInterval), parametricStep(CGFloat) }; mutating func next() -> PKStrokePoint? { nil } }
    func interpolatedPoints(in: ClosedRange<CGFloat>? = nil, by: InterpolatedSlice.Stride) -> InterpolatedSlice { no() }
    func parametricValue(_ v: CGFloat, offsetBy: InterpolatedSlice.Stride) -> CGFloat { 0 }
}
struct PKStroke: Sendable { init(ink: PKInk, path: PKStrokePath, transform: CGAffineTransform = .identity, mask: UIBezierPath? = nil) {}; init(ink: PKInk, path: PKStrokePath, transform: CGAffineTransform = .identity, mask: UIBezierPath? = nil, randomSeed: UInt32) {}; var ink: PKInk { get { no() } set {} }; var path: PKStrokePath { get { no() } set {} }; var transform: CGAffineTransform { get { no() } set {} }; var mask: UIBezierPath? { get { nil } set {} }; var randomSeed: UInt32 { get { 0 } set {} }; var renderBounds: CGRect { no() }; var maskedPathRanges: [ClosedRange<CGFloat>] { no() }; var requiredContentVersion: PKContentVersion { no() } }
enum PKContentVersion: Int, Sendable { case version1 = 1, version2, version3, version4; static let latest = PKContentVersion.version4 }
struct PKDrawing: Equatable, Codable, Sendable { init() {}; init<S: Sequence>(strokes: S) where S.Element == PKStroke {}; init(data: Data) throws {}; var strokes: [PKStroke] { get { no() } set {} }; var bounds: CGRect { no() }; func dataRepresentation() -> Data { no() }; func image(from: CGRect, scale: CGFloat) -> UIImage { no() }; func image(from: CGRect, scale: CGFloat, userInterfaceStyle: UIUserInterfaceStyle) -> UIImage { no() }; func appending(_ d: PKDrawing) -> PKDrawing { no() }; mutating func append(_ d: PKDrawing) {}; func transformed(using: CGAffineTransform) -> PKDrawing { no() }; mutating func transform(using: CGAffineTransform) {}; var requiredContentVersion: PKContentVersion { no() } }
protocol PKTool {}
struct PKInkingTool: PKTool, Equatable, Sendable { enum InkType: String, CaseIterable, Sendable { case pen, pencil, marker, monoline, fountainPen, watercolor, crayon, reed; var defaultWidth: CGFloat { 0 }; var validWidthRange: ClosedRange<CGFloat> { no() } }; init(_ t: InkType, color: UIColor = .black, width: CGFloat? = nil) {}; init(ink: PKInk, width: CGFloat) {}; var inkType: InkType { no() }; var color: UIColor { get { no() } set {} }; var width: CGFloat { get { no() } set {} }; var ink: PKInk { no() }; static func convertColor(_ c: UIColor, from: UIUserInterfaceStyle, to: UIUserInterfaceStyle) -> UIColor { no() } }
struct PKEraserTool: PKTool, Equatable, Sendable { enum EraserType: Sendable { case vector, bitmap, fixedWidthBitmap; var validWidthRange: ClosedRange<CGFloat> { no() }; var defaultWidth: CGFloat { 0 } }; init(_ t: EraserType) {}; init(_ t: EraserType, width: CGFloat) {}; var eraserType: EraserType { no() }; var width: CGFloat { get { no() } set {} } }
struct PKLassoTool: PKTool { init() {} }
enum PKCanvasViewDrawingPolicy: UInt { case `default`, anyInput, pencilOnly }
@preconcurrency @MainActor protocol PKCanvasViewDelegate: UIScrollViewDelegate { func canvasViewDrawingDidChange(_ c: PKCanvasView); func canvasViewDidBeginUsingTool(_ c: PKCanvasView); func canvasViewDidEndUsingTool(_ c: PKCanvasView); func canvasViewDidFinishRendering(_ c: PKCanvasView) }
extension PKCanvasViewDelegate { func canvasViewDrawingDidChange(_ c: PKCanvasView) {}; func canvasViewDidBeginUsingTool(_ c: PKCanvasView) {}; func canvasViewDidEndUsingTool(_ c: PKCanvasView) {}; func canvasViewDidFinishRendering(_ c: PKCanvasView) {} }
class PKCanvasView: UIScrollView { var drawing = PKDrawing(); var tool: any PKTool { get { no() } set {} }; var drawingPolicy = PKCanvasViewDrawingPolicy.default; var isRulerActive = false; var drawingGestureRecognizer: UIGestureRecognizer { no() }; override weak var delegate: (any UIScrollViewDelegate)? { get { nil } set {} }; var isDrawingEnabled = true; var maximumSupportedContentVersion = PKContentVersion.latest }

// MARK: PDFKit

struct PDFDocumentAttribute: Hashable, RawRepresentable { var rawValue: String; init(rawValue: String) { self.rawValue = rawValue }; static let titleAttribute = Self(rawValue: ""), authorAttribute = Self(rawValue: ""), creatorAttribute = Self(rawValue: ""), subjectAttribute = Self(rawValue: ""), keywordsAttribute = Self(rawValue: "") }
struct PDFDocumentWriteOption: Hashable, RawRepresentable { var rawValue: String; init(rawValue: String) { self.rawValue = rawValue }; static let burnInAnnotationsOption = Self(rawValue: ""), saveImagesAsJPEGOption = Self(rawValue: ""), optimizeImagesForScreenOption = Self(rawValue: ""), ownerPasswordOption = Self(rawValue: "") }
enum PDFDisplayBox: Int { case mediaBox, cropBox, bleedBox, trimBox, artBox }
class PDFDocument: NSObject { override init() {}; init?(url: URL) {}; init?(data: Data) {}; var pageCount: Int { 0 }; func page(at: Int) -> PDFPage? { nil }; func insert(_ p: PDFPage, at: Int) {}; func removePage(at: Int) {}; func index(for: PDFPage) -> Int { 0 }; func dataRepresentation() -> Data? { nil }; func dataRepresentation(options: [AnyHashable: Any]) -> Data? { nil }; @discardableResult func write(to: URL) -> Bool { no() }; @discardableResult func write(to: URL, withOptions: [PDFDocumentWriteOption: Any]?) -> Bool { no() }; var documentAttributes: [AnyHashable: Any]?; var documentURL: URL? { nil }; var documentRef: CGPDFDocument? { nil }; var isLocked: Bool { no() }; var isEncrypted: Bool { no() }; func unlock(withPassword: String) -> Bool { no() }; var string: String? { nil }; var outlineRoot: PDFOutline?; func findString(_ s: String, withOptions: NSString.CompareOptions = []) -> [PDFSelection] { no() } }
class PDFOutline: NSObject { var numberOfChildren: Int { 0 }; var label: String?; func child(at: Int) -> PDFOutline? { nil } }
class PDFSelection: NSObject { func numberOfTextRanges(on: PDFPage) -> Int { 0 }; func range(at: Int, on: PDFPage) -> NSRange { no() }; var string: String? { nil }; func bounds(for: PDFPage) -> CGRect { no() }; var pages: [PDFPage] { no() }; func selectionsByLine() -> [PDFSelection] { no() }; var attributedString: NSAttributedString? { nil } }
struct PDFAnnotationSubtype: RawRepresentable { var rawValue: String; static let ink = Self(rawValue: ""), text = Self(rawValue: ""), link = Self(rawValue: ""), highlight = Self(rawValue: ""), freeText = Self(rawValue: ""), widget = Self(rawValue: ""), stamp = Self(rawValue: "") }
class PDFAction: NSObject { var type: String { "" } }
class PDFActionURL: PDFAction { var url: URL?; init(url: URL) {} }
class PDFActionGoTo: PDFAction { var destination: PDFDestination; init(destination: PDFDestination) { self.destination = destination } }
class PDFDestination: NSObject { weak var page: PDFPage?; var point = CGPoint.zero, zoom = 1.0; init(page: PDFPage, at: CGPoint) {} }
class PDFAnnotation: NSObject { init(bounds: CGRect, forType: PDFAnnotationSubtype, withProperties: [AnyHashable: Any]?) {}; override init() {}; var bounds = CGRect.zero, type: String?, contents: String?, shouldDisplay = true, color = UIColor.black, url: URL?, destination: PDFDestination?, action: PDFAction? }
class PDFPage: NSObject { override init() {}; init?(image: UIImage) {}; var document: PDFDocument? { nil }; var string: String? { nil }; var attributedString: NSAttributedString? { nil }; var numberOfCharacters: Int { 0 }; var pageRef: CGPDFPage? { nil }; var rotation = 0; var label: String? { nil }; var annotations: [PDFAnnotation] { no() }; var displaysAnnotations = true; func bounds(for: PDFDisplayBox) -> CGRect { no() }; func setBounds(_ r: CGRect, for: PDFDisplayBox) {}; func characterBounds(at: Int) -> CGRect { no() }; func characterIndex(at: CGPoint) -> Int { 0 }; func selection(for r: CGRect) -> PDFSelection? { nil }; func selection(for r: NSRange) -> PDFSelection? { nil }; func selection(from: CGPoint, to: CGPoint) -> PDFSelection? { nil }; func selectionForWord(at: CGPoint) -> PDFSelection? { nil }; func selectionForLine(at: CGPoint) -> PDFSelection? { nil }; func thumbnail(of: CGSize, for: PDFDisplayBox) -> UIImage { no() }; func draw(with: PDFDisplayBox, to: CGContext) {}; func transform(for: PDFDisplayBox) -> CGAffineTransform { no() }; func addAnnotation(_ a: PDFAnnotation) {} }
enum PDFDisplayMode: Int { case singlePage, singlePageContinuous, twoUp, twoUpContinuous }
enum PDFDisplayDirection: Int { case vertical, horizontal }
class PDFView: UIView { var document: PDFDocument?, autoScales = false, displayMode = PDFDisplayMode.singlePage, displayDirection = PDFDisplayDirection.vertical, displaysPageBreaks = true, pageBreakMargins = UIEdgeInsets.zero, pageShadowsEnabled = true, minScaleFactor: CGFloat = 1, maxScaleFactor: CGFloat = 1, scaleFactor: CGFloat = 1; var scaleFactorForSizeToFit: CGFloat { 0 }; var currentPage: PDFPage? { nil }; func go(to: PDFPage) {} }

// MARK: WebKit

@preconcurrency @MainActor class WKNavigation: NSObject {}
@preconcurrency @MainActor class WKNavigationAction: NSObject { var request: URLRequest { no() }; var navigationType: Int { 0 } }
enum WKNavigationActionPolicy: Int { case cancel, allow }
@preconcurrency @MainActor protocol WKNavigationDelegate: NSObjectProtocol { func webView(_ w: WKWebView, didFinish: WKNavigation!); func webView(_ w: WKWebView, didFail: WKNavigation!, withError: Error); func webView(_ w: WKWebView, didFailProvisionalNavigation: WKNavigation!, withError: Error); func webViewWebContentProcessDidTerminate(_ w: WKWebView) }
extension WKNavigationDelegate { func webView(_ w: WKWebView, didFinish: WKNavigation!) {}; func webView(_ w: WKWebView, didFail: WKNavigation!, withError: Error) {}; func webView(_ w: WKWebView, didFailProvisionalNavigation: WKNavigation!, withError: Error) {}; func webViewWebContentProcessDidTerminate(_ w: WKWebView) {} }
@preconcurrency @MainActor class WKScriptMessage: NSObject { var body: Any { no() }; var name: String { no() } }
@preconcurrency @MainActor protocol WKScriptMessageHandler: NSObjectProtocol { func userContentController(_ c: WKUserContentController, didReceive: WKScriptMessage) }
@preconcurrency @MainActor class WKUserContentController: NSObject { func add(_ h: any WKScriptMessageHandler, name: String) {}; func removeScriptMessageHandler(forName: String) {} }
@preconcurrency @MainActor class WKWebViewConfiguration: NSObject { var userContentController: WKUserContentController { no() } }
@preconcurrency @MainActor class WKContentWorld: NSObject { class var page: WKContentWorld { no() }; class var defaultClient: WKContentWorld { no() } }
@preconcurrency @MainActor class WKPDFConfiguration: NSObject { var rect: CGRect? }
@preconcurrency @MainActor class WKSnapshotConfiguration: NSObject { var rect = CGRect.null, snapshotWidth: NSNumber?, afterScreenUpdates = true }
class WKWebView: UIView { var url: URL? { nil }; func callAsyncJavaScript(_ s: String, arguments: [String: Any] = [:], in: Int? = nil, in world: WKContentWorld, completionHandler: ((Result<Any, any Error>) -> Void)? = nil) {};
    override init(frame: CGRect) { super.init(frame: frame) }
    init(frame: CGRect, configuration: WKWebViewConfiguration) { super.init(frame: frame) }
    required init?(coder: NSCoder) { nil }
    var configuration: WKWebViewConfiguration { no() }
    weak var navigationDelegate: (any WKNavigationDelegate)?
    var scrollView: UIScrollView { no() }
    var isInspectable = false, underPageBackgroundColor: UIColor!
    var isLoading: Bool { no() }
    @discardableResult func loadFileURL(_ u: URL, allowingReadAccessTo: URL) -> WKNavigation? { nil }
    @discardableResult func loadHTMLString(_ s: String, baseURL: URL?) -> WKNavigation? { nil }
    @discardableResult func load(_ r: URLRequest) -> WKNavigation? { nil }
    @discardableResult func reload() -> WKNavigation? { nil }
    func stopLoading() {}
    func evaluateJavaScript(_ s: String, completionHandler: ((Any?, Error?) -> Void)? = nil) {}
    @discardableResult func evaluateJavaScript(_ s: String) async throws -> Any { no() }
    @discardableResult func callAsyncJavaScript(_ s: String, arguments: [String: Any] = [:], in: Int? = nil, contentWorld: WKContentWorld) async throws -> Any? { nil }
    func pdf() async throws -> Data { no() }
    func pdf(configuration: WKPDFConfiguration) async throws -> Data { no() }
    func takeSnapshot(configuration: WKSnapshotConfiguration?) async throws -> UIImage { no() }
    func viewPrintFormatter() -> UIPrintFormatter { no() }
}

// MARK: Sound and speech

class AVAudioSession: NSObject, @unchecked Sendable { struct Category { static let record = Self(), playback = Self(), playAndRecord = Self(), ambient = Self(), soloAmbient = Self() }; struct Mode { static let `default` = Self(), measurement = Self(), spokenAudio = Self() }; struct CategoryOptions: OptionSet { let rawValue: UInt; static let duckOthers = Self(rawValue: 1), mixWithOthers = Self(rawValue: 2), defaultToSpeaker = Self(rawValue: 4), allowBluetooth = Self(rawValue: 8) }; struct SetActiveOptions: OptionSet { let rawValue: UInt; static let notifyOthersOnDeactivation = Self(rawValue: 1) }; class func sharedInstance() -> AVAudioSession { no() }; func setCategory(_ c: Category, mode: Mode = .default, options: CategoryOptions = []) throws {}; func setActive(_ b: Bool, options: SetActiveOptions = []) throws {}; func setAllowHapticsAndSystemSoundsDuringRecording(_ b: Bool) throws {}; static let interruptionNotification = Notification.Name("a"), routeChangeNotification = Notification.Name("b"), mediaServicesWereResetNotification = Notification.Name("c"); var isInputAvailable: Bool { no() } }
class AVAudioApplication: NSObject { enum recordPermission { case granted, denied, undetermined }; class var shared: AVAudioApplication { no() }; var recordPermission: recordPermission { no() }; class func requestRecordPermission() async -> Bool { no() } }
class AVAudioFormat: NSObject, @unchecked Sendable { var sampleRate: Double { 0 }; var channelCount: UInt32 { 0 }; var settings: [String: Any] { no() } }
class AVAudioPCMBuffer: NSObject, @unchecked Sendable { var frameLength: UInt32 = 0; var format: AVAudioFormat { no() }; var floatChannelData: UnsafePointer<UnsafeMutablePointer<Float>>? { nil }; var stride: Int { 1 } }
class AVAudioTime: NSObject, @unchecked Sendable {}
class AVAudioNode: NSObject { func outputFormat(forBus: Int) -> AVAudioFormat { no() }; func inputFormat(forBus: Int) -> AVAudioFormat { no() }; func installTap(onBus: Int, bufferSize: UInt32, format: AVAudioFormat?, block: @escaping (AVAudioPCMBuffer, AVAudioTime) -> Void) {}; func removeTap(onBus: Int) {} }
class AVAudioInputNode: AVAudioNode {}
class AVAudioEngine: NSObject { var inputNode: AVAudioInputNode { no() }; func prepare() {}; func start() throws {}; func stop() {}; func reset() {}; var isRunning: Bool { no() } }
class AVAudioFile: NSObject { init(forWriting: URL, settings: [String: Any]) throws {}; init(forReading: URL) throws {}; func write(from: AVAudioPCMBuffer) throws {}; var length: Int64 { 0 }; var processingFormat: AVAudioFormat { no() } }
enum SFSpeechRecognizerAuthorizationStatus: Int, Sendable { case notDetermined, denied, restricted, authorized }
class SFTranscription: NSObject, @unchecked Sendable { var formattedString: String { no() }; var segments: [SFTranscriptionSegment] { no() } }
class SFTranscriptionSegment: NSObject, @unchecked Sendable { var confidence: Float { 0 }; var substring: String { no() } }
class SFSpeechRecognitionResult: NSObject, @unchecked Sendable { var bestTranscription: SFTranscription { no() }; var isFinal: Bool { no() }; var transcriptions: [SFTranscription] { no() } }
class SFSpeechRecognitionRequest: NSObject { var shouldReportPartialResults = true, requiresOnDeviceRecognition = false, addsPunctuation = false, contextualStrings: [String] = [], taskHint = SFSpeechRecognitionTaskHint.unspecified }
enum SFSpeechRecognitionTaskHint: Int { case unspecified, dictation, search, confirmation }
class SFSpeechAudioBufferRecognitionRequest: SFSpeechRecognitionRequest { func append(_ b: AVAudioPCMBuffer) {}; func endAudio() {} }
class SFSpeechURLRecognitionRequest: SFSpeechRecognitionRequest { init(url: URL) {} }
class SFSpeechRecognitionTask: NSObject { func cancel() {}; func finish() {} }
class SFSpeechRecognizer: NSObject { override init() {}; init?(locale: Locale) {}; class func supportedLocales() -> Set<Locale> { no() }; class func requestAuthorization(_ h: @escaping @Sendable (SFSpeechRecognizerAuthorizationStatus) -> Void) {}; class func authorizationStatus() -> SFSpeechRecognizerAuthorizationStatus { no() }; var isAvailable: Bool { no() }; var supportsOnDeviceRecognition: Bool { no() }; var locale: Locale { no() }; @discardableResult func recognitionTask(with: SFSpeechRecognitionRequest, resultHandler: @escaping @Sendable (SFSpeechRecognitionResult?, Error?) -> Void) -> SFSpeechRecognitionTask { no() } }
func AudioServicesPlaySystemSound(_ n: UInt32) {}
func AudioServicesPlayAlertSound(_ n: UInt32) {}
let kSystemSoundID_Vibrate: UInt32 = 0

// MARK: The rest

struct UNAuthorizationOptions: OptionSet, Sendable { let rawValue: UInt; static let alert = Self(rawValue: 1), sound = Self(rawValue: 2), badge = Self(rawValue: 4) }
struct UNNotificationPresentationOptions: OptionSet, Sendable { let rawValue: UInt; static let banner = Self(rawValue: 1), sound = Self(rawValue: 2), list = Self(rawValue: 4) }
class UNNotificationSound: NSObject { static let `default` = UNNotificationSound() }
class UNNotificationContent: NSObject {}
class UNMutableNotificationContent: UNNotificationContent { var title = "", body = "", sound: UNNotificationSound?, userInfo: [AnyHashable: Any] = [:], interruptionLevel = Level.active; enum Level { case active, passive, timeSensitive, critical } }
class UNNotificationTrigger: NSObject {}
class UNTimeIntervalNotificationTrigger: UNNotificationTrigger { init(timeInterval: TimeInterval, repeats: Bool) {} }
class UNNotificationRequest: NSObject, @unchecked Sendable { init(identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?) {}; var identifier: String { no() } }
class UNNotification: NSObject, @unchecked Sendable { var request: UNNotificationRequest { no() } }
class UNNotificationSettings: NSObject, @unchecked Sendable { enum Status { case authorized, denied, notDetermined, provisional }; var authorizationStatus: Status { no() } }
protocol UNUserNotificationCenterDelegate: NSObjectProtocol {}
class UNUserNotificationCenter: NSObject, @unchecked Sendable { class func current() -> UNUserNotificationCenter { no() }; weak var delegate: (any UNUserNotificationCenterDelegate)?; func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool { no() }; func add(_ r: UNNotificationRequest) async throws {}; func add(_ r: UNNotificationRequest, withCompletionHandler: ((Error?) -> Void)?) {}; func removePendingNotificationRequests(withIdentifiers: [String]) {}; func removeDeliveredNotifications(withIdentifiers: [String]) {}; func notificationSettings() async -> UNNotificationSettings { no() } }
class ASWebAuthenticationSession: NSObject { func start() -> Bool { no() } }
class ASAuthorizationController: NSObject { func performRequests() {} }
struct ASWebAuthenticationSessionError: Error { enum Code { case canceledLogin, presentationContextNotProvided }; static let canceledLogin = Code.canceledLogin; var code: Code { no() } }
struct WebAuthenticationSession { enum BrowserSession { case ephemeral, shared }; enum Callback { case customScheme(String), https(host: String, path: String) }; func authenticate(using: URL, callbackURLScheme: String, preferredBrowserSession: BrowserSession? = nil) async throws -> URL { no() }; func authenticate(using: URL, callback: Callback, preferredBrowserSession: BrowserSession? = nil, additionalHeaderFields: [String: String] = [:]) async throws -> URL { no() } }
class ASAuthorizationRequest: NSObject {}
struct ASAuthorizationScope { static let email = Self(), fullName = Self() }
class ASAuthorizationAppleIDRequest: ASAuthorizationRequest { var requestedScopes: [ASAuthorizationScope]?, nonce: String?, state: String? }
class ASAuthorizationAppleIDCredential: NSObject { var identityToken: Data? { nil }; var authorizationCode: Data? { nil }; var user: String { no() }; var email: String? { nil } }
class ASAuthorizationAppleIDProvider: NSObject { enum CredentialState { case authorized, revoked, notFound, transferred }; func createRequest() -> ASAuthorizationAppleIDRequest { no() }; func credentialState(forUserID: String) async throws -> CredentialState { no() } }
class ASAuthorization: NSObject { var credential: Any { no() } }
struct ASAuthorizationError: Error { enum Code { case canceled, failed, unknown, notHandled, invalidResponse, notInteractive }; static let canceled = Code.canceled; var code: Code { no() } }
@preconcurrency @MainActor protocol VNDocumentCameraViewControllerDelegate: NSObjectProtocol {}
class VNDocumentCameraScan: NSObject, @unchecked Sendable { var pageCount: Int { 0 }; var title: String { no() }; func imageOfPage(at: Int) -> UIImage { no() } }
class VNDocumentCameraViewController: UIViewController { weak var delegate: (any VNDocumentCameraViewControllerDelegate)?; class var isSupported: Bool { no() } }
protocol MXMetricManagerSubscriber: NSObjectProtocol {}
class MXMetricManager: NSObject { class var shared: MXMetricManager { no() }; func add(_ s: any MXMetricManagerSubscriber) {}; func remove(_ s: any MXMetricManagerSubscriber) {}; var pastDiagnosticPayloads: [MXDiagnosticPayload] { no() } }
class MXMetaData: NSObject { var applicationBuildVersion: String { no() }; var osVersion: String { no() }; var deviceType: String { no() } }
class MXCallStackTree: NSObject { func jsonRepresentation() -> Data { no() } }
class MXDiagnostic: NSObject { var metaData: MXMetaData { no() }; var applicationVersion: String { no() } }
class MXCrashDiagnostic: MXDiagnostic { var callStackTree: MXCallStackTree { no() }; var terminationReason: String? { nil }; var virtualMemoryRegionInfo: String? { nil }; var exceptionType: NSNumber? { nil }; var exceptionCode: NSNumber? { nil }; var signal: NSNumber? { nil }; var exceptionReason: MXReason? { nil } }
class MXReason: NSObject { var composedMessage: String { no() }; var exceptionName: String { no() } }
class MXHangDiagnostic: MXDiagnostic { var callStackTree: MXCallStackTree { no() }; var hangDuration: Measurement<UnitDuration> { no() } }
class MXDiagnosticPayload: NSObject, @unchecked Sendable { var timeStampBegin: Date { no() }; var timeStampEnd: Date { no() }; var crashDiagnostics: [MXCrashDiagnostic]? { nil }; var hangDiagnostics: [MXHangDiagnostic]? { nil }; func jsonRepresentation() -> Data { no() } }
@preconcurrency @MainActor class QLPreviewController: UIViewController {}
