// MARK: UIKit

typealias UIViewContentMode = UIView.ContentMode
struct UIEdgeInsets: Equatable, Sendable { var top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0; init() {}; init(top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat) {}; static let zero = UIEdgeInsets() }
struct NSDirectionalEdgeInsets: Equatable, Sendable { init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {}; static let zero = Self(top: 0, leading: 0, bottom: 0, trailing: 0) }
struct UIRectEdge: OptionSet, Sendable { let rawValue: UInt; static let top = Self(rawValue: 1), left = Self(rawValue: 2), bottom = Self(rawValue: 4), right = Self(rawValue: 8), all = Self(rawValue: 15) }
struct UIRectCorner: OptionSet, Sendable { let rawValue: UInt; static let topLeft = Self(rawValue: 1), topRight = Self(rawValue: 2), bottomLeft = Self(rawValue: 4), bottomRight = Self(rawValue: 8), allCorners = Self(rawValue: 15) }
extension NSCoder {
    static func cgPoint(for s: String) -> CGPoint { no() }
    static func cgSize(for s: String) -> CGSize { no() }
    static func cgRect(for s: String) -> CGRect { no() }
    static func string(for s: CGPoint) -> String { no() }
    static func string(for s: CGSize) -> String { no() }
    static func string(for s: CGRect) -> String { no() }
    static func cgAffineTransform(for s: String) -> CGAffineTransform { no() }
}
extension NSValue { convenience init(cgPoint: CGPoint) { fatalError() }; convenience init(cgRect: CGRect) { fatalError() }; convenience init(cgSize: CGSize) { fatalError() }; var cgRectValue: CGRect { no() }; var cgPointValue: CGPoint { no() }; var cgSizeValue: CGSize { no() } }

class UIColor: NSObject, @unchecked Sendable {
    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}
    init(displayP3Red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}
    init(white: CGFloat, alpha: CGFloat) {}
    init(hue: CGFloat, saturation: CGFloat, brightness: CGFloat, alpha: CGFloat) {}
    init(cgColor: CGColor) {}
    init(dynamicProvider: @escaping @Sendable (UITraitCollection) -> UIColor) {}
    init(_ color: Color) {}
    init?(named: String) {}
    init(patternImage: UIImage) {}
    var cgColor: CGColor { no() }
    func withAlphaComponent(_ a: CGFloat) -> UIColor { no() }
    func resolvedColor(with: UITraitCollection) -> UIColor { no() }
    @discardableResult func getRed(_ r: UnsafeMutablePointer<CGFloat>?, green: UnsafeMutablePointer<CGFloat>?, blue: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool { no() }
    @discardableResult func getHue(_ r: UnsafeMutablePointer<CGFloat>?, saturation: UnsafeMutablePointer<CGFloat>?, brightness: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool { no() }
    @discardableResult func getWhite(_ r: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool { no() }
    func setFill() {}
    func setStroke() {}
    func set() {}
    static let black = UIColor(white: 0, alpha: 1), white = black, clear = black, red = black, blue = black, green = black, gray = black, lightGray = black, darkGray = black, yellow = black, orange = black, purple = black, brown = black, cyan = black, magenta = black
    static let label = black, secondaryLabel = black, tertiaryLabel = black, quaternaryLabel = black, systemBackground = black, secondarySystemBackground = black, tertiarySystemBackground = black, systemGroupedBackground = black, secondarySystemGroupedBackground = black, separator = black, opaqueSeparator = black, tintColor = black, link = black, placeholderText = black, systemFill = black, secondarySystemFill = black, tertiarySystemFill = black, quaternarySystemFill = black
    static let systemRed = black, systemBlue = black, systemGreen = black, systemYellow = black, systemOrange = black, systemGray = black, systemGray2 = black, systemGray3 = black, systemGray4 = black, systemGray5 = black, systemGray6 = black, systemPurple = black, systemPink = black, systemTeal = black, systemIndigo = black, systemBrown = black, systemCyan = black, systemMint = black
}
class UIImage: NSObject, @unchecked Sendable {
    enum Orientation: Int, Sendable { case up, down, left, right, upMirrored, downMirrored, leftMirrored, rightMirrored }
    enum RenderingMode: Int { case automatic, alwaysOriginal, alwaysTemplate }
    enum ResizingMode: Int { case tile, stretch }
    class Configuration: NSObject { func applying(_ c: Configuration?) -> Self { no() } }
    class SymbolConfiguration: Configuration {
        convenience init(pointSize: CGFloat, weight: SymbolWeight = .regular, scale: SymbolScale = .default) { self.init() }
        convenience init(weight: SymbolWeight) { self.init() }
        convenience init(scale: SymbolScale) { self.init() }
        convenience init(textStyle: UIFont.TextStyle) { self.init() }
        convenience init(paletteColors: [UIColor]) { self.init() }
        convenience init(hierarchicalColor: UIColor) { self.init() }
        convenience init(font: UIFont) { self.init() }
    }
    enum SymbolWeight: Int { case unspecified, ultraLight, thin, light, regular, medium, semibold, bold, heavy, black }
    enum SymbolScale: Int { case `default`, unspecified, small, medium, large }
    override init() {}
    init?(data: Data) {}
    init?(data: Data, scale: CGFloat) {}
    init?(named: String) {}
    init?(named: String, in: Bundle?, compatibleWith: UITraitCollection?) {}
    init?(named: String, in: Bundle?, with: Configuration?) {}
    init?(systemName: String) {}
    init?(systemName: String, withConfiguration: Configuration?) {}
    init?(contentsOfFile: String) {}
    init(cgImage: CGImage) {}
    init(cgImage: CGImage, scale: CGFloat, orientation: Orientation) {}
    init(ciImage: CIImage) {}
    var size: CGSize { no() }
    var scale: CGFloat { no() }
    var cgImage: CGImage? { nil }
    var ciImage: CIImage? { nil }
    var imageOrientation: Orientation { no() }
    var renderingMode: RenderingMode { no() }
    func pngData() -> Data? { nil }
    func jpegData(compressionQuality: CGFloat) -> Data? { nil }
    func heicData() -> Data? { nil }
    func draw(in: CGRect) {}
    func draw(at: CGPoint) {}
    func draw(in: CGRect, blendMode: CGBlendMode, alpha: CGFloat) {}
    func withTintColor(_ c: UIColor) -> UIImage { no() }
    func withTintColor(_ c: UIColor, renderingMode: RenderingMode) -> UIImage { no() }
    func withRenderingMode(_ m: RenderingMode) -> UIImage { no() }
    func withConfiguration(_ c: Configuration) -> UIImage { no() }
    func preparingForDisplay() -> UIImage? { nil }
    func byPreparingForDisplay() async -> UIImage? { nil }
    func preparingThumbnail(of: CGSize) -> UIImage? { nil }
    func byPreparingThumbnail(ofSize: CGSize) async -> UIImage? { nil }
    func resizableImage(withCapInsets: UIEdgeInsets) -> UIImage { no() }
}
class CIImage: NSObject { init?(image: UIImage) {}; init?(data: Data) {}; init(cgImage: CGImage) {} }
class UIFont: NSObject, @unchecked Sendable {
    struct Weight: Hashable, Sendable { static let ultraLight = Self(), thin = Self(), light = Self(), regular = Self(), medium = Self(), semibold = Self(), bold = Self(), heavy = Self(), black = Self() }
    struct TextStyle: Hashable, Sendable { static let body = Self(), headline = Self(), subheadline = Self(), caption1 = Self(), caption2 = Self(), footnote = Self(), callout = Self(), title1 = Self(), title2 = Self(), title3 = Self(), largeTitle = Self() }
    override init() {}
    init?(name: String, size: CGFloat) {}
    init(descriptor: UIFontDescriptor, size: CGFloat) {}
    class func systemFont(ofSize: CGFloat) -> UIFont { no() }
    class func systemFont(ofSize: CGFloat, weight: Weight) -> UIFont { no() }
    class func boldSystemFont(ofSize: CGFloat) -> UIFont { no() }
    class func italicSystemFont(ofSize: CGFloat) -> UIFont { no() }
    class func monospacedSystemFont(ofSize: CGFloat, weight: Weight) -> UIFont { no() }
    class func monospacedDigitSystemFont(ofSize: CGFloat, weight: Weight) -> UIFont { no() }
    class func preferredFont(forTextStyle: TextStyle) -> UIFont { no() }
    var lineHeight: CGFloat { 0 }
    var pointSize: CGFloat { 0 }
    var ascender: CGFloat { 0 }
    var descender: CGFloat { 0 }
    var capHeight: CGFloat { 0 }
    var xHeight: CGFloat { 0 }
    var leading: CGFloat { 0 }
    var fontName: String { no() }
    var familyName: String { no() }
    var fontDescriptor: UIFontDescriptor { no() }
    func withSize(_ s: CGFloat) -> UIFont { no() }
}
class UIFontDescriptor: NSObject { struct SymbolicTraits: OptionSet { let rawValue: UInt32; static let traitBold = Self(rawValue: 1), traitItalic = Self(rawValue: 2), traitMonoSpace = Self(rawValue: 4) }; enum SystemDesign { case `default`, rounded, serif, monospaced }; func withSymbolicTraits(_ t: SymbolicTraits) -> UIFontDescriptor? { nil }; func withDesign(_ d: SystemDesign) -> UIFontDescriptor? { nil }; var symbolicTraits: SymbolicTraits { no() } }
enum NSTextAlignment: Int, Sendable { case left, center, right, justified, natural }
enum NSLineBreakMode: Int, Sendable { case byWordWrapping, byCharWrapping, byClipping, byTruncatingHead, byTruncatingTail, byTruncatingMiddle }
enum NSWritingDirection: Int, Sendable { case natural = -1, leftToRight, rightToLeft }
class NSParagraphStyle: NSObject, @unchecked Sendable { static let `default` = NSParagraphStyle() }
class NSMutableParagraphStyle: NSParagraphStyle, @unchecked Sendable { var alignment = NSTextAlignment.natural, lineBreakMode = NSLineBreakMode.byWordWrapping, lineSpacing: CGFloat = 0, paragraphSpacing: CGFloat = 0, paragraphSpacingBefore: CGFloat = 0, baseWritingDirection = NSWritingDirection.natural, minimumLineHeight: CGFloat = 0, maximumLineHeight: CGFloat = 0, lineHeightMultiple: CGFloat = 0, headIndent: CGFloat = 0, firstLineHeadIndent: CGFloat = 0, tailIndent: CGFloat = 0, allowsDefaultTighteningForTruncation = false, hyphenationFactor: Float = 0, usesDefaultHyphenation = false }
struct NSStringDrawingOptions: OptionSet { let rawValue: Int; static let usesLineFragmentOrigin = Self(rawValue: 1), usesFontLeading = Self(rawValue: 2), truncatesLastVisibleLine = Self(rawValue: 4), usesDeviceMetrics = Self(rawValue: 8) }
class NSStringDrawingContext: NSObject { var minimumScaleFactor: CGFloat = 0 }
struct NSUnderlineStyle: OptionSet { let rawValue: Int; static let single = Self(rawValue: 1), thick = Self(rawValue: 2), double = Self(rawValue: 9) }
class NSTextAttachment: NSObject { var image: UIImage?, bounds = CGRect.zero; convenience init(image: UIImage) { self.init() } }
extension NSAttributedString.Key { static let font = Self("a"), foregroundColor = Self("b"), backgroundColor = Self("c"), paragraphStyle = Self("d"), kern = Self("e"), underlineStyle = Self("f"), baselineOffset = Self("g"), strokeWidth = Self("h"), strokeColor = Self("i"), attachment = Self("j"), strikethroughStyle = Self("k"), tracking = Self("l"), ligature = Self("m"), link = Self("n"), writingDirection = Self("o"), shadow = Self("p") }
extension NSAttributedString {
    struct DocumentType { static let html = Self(), rtf = Self(), plain = Self(), rtfd = Self() }
    struct DocumentReadingOptionKey: Hashable { static let documentType = Self(), characterEncoding = Self() }
    struct DocumentAttributeKey: Hashable { static let documentType = Self() }
    convenience init(data: Data, options: [DocumentReadingOptionKey: Any], documentAttributes: AutoreleasingUnsafeMutablePointer<NSDictionary?>?) throws { fatalError() }
    convenience init(url: URL, options: [DocumentReadingOptionKey: Any], documentAttributes: AutoreleasingUnsafeMutablePointer<NSDictionary?>?) throws { fatalError() }
    convenience init(attachment: NSTextAttachment) { fatalError() }
    func size() -> CGSize { no() }
    func draw(at: CGPoint) {}
    func draw(in: CGRect) {}
    func draw(with: CGRect, options: NSStringDrawingOptions = [], context: NSStringDrawingContext?) {}
    func boundingRect(with: CGSize, options: NSStringDrawingOptions = [], context: NSStringDrawingContext?) -> CGRect { no() }
}
struct AutoreleasingUnsafeMutablePointer<T>: ExpressibleByNilLiteral { init(nilLiteral: ()) {} }
extension NSString {
    func size(withAttributes: [NSAttributedString.Key: Any]? = nil) -> CGSize { no() }
    func draw(at: CGPoint, withAttributes: [NSAttributedString.Key: Any]? = nil) {}
    func draw(in: CGRect, withAttributes: [NSAttributedString.Key: Any]? = nil) {}
    func boundingRect(with: CGSize, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext?) -> CGRect { no() }
}
extension String {
    func size(withAttributes: [NSAttributedString.Key: Any]? = nil) -> CGSize { no() }
    func draw(at: CGPoint, withAttributes: [NSAttributedString.Key: Any]? = nil) {}
    func draw(in: CGRect, withAttributes: [NSAttributedString.Key: Any]? = nil) {}
    func boundingRect(with: CGSize, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext?) -> CGRect { no() }
}
class UIBezierPath: NSObject, @unchecked Sendable {
    override init() {}
    init(rect: CGRect) {}
    init(ovalIn: CGRect) {}
    init(roundedRect: CGRect, cornerRadius: CGFloat) {}
    init(roundedRect: CGRect, byRoundingCorners: UIRectCorner, cornerRadii: CGSize) {}
    init(arcCenter: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {}
    init(cgPath: CGPath) {}
    var cgPath: CGPath = CGPath()
    var bounds: CGRect { no() }
    var isEmpty: Bool { no() }
    var currentPoint: CGPoint { no() }
    var lineWidth: CGFloat = 1, lineCapStyle = CGLineCap.butt, lineJoinStyle = CGLineJoin.miter, miterLimit: CGFloat = 10, flatness: CGFloat = 0, usesEvenOddFillRule = false
    func move(to: CGPoint) {}
    func addLine(to: CGPoint) {}
    func addCurve(to: CGPoint, controlPoint1: CGPoint, controlPoint2: CGPoint) {}
    func addQuadCurve(to: CGPoint, controlPoint: CGPoint) {}
    func addArc(withCenter: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {}
    func close() {}
    func append(_ p: UIBezierPath) {}
    func apply(_ t: CGAffineTransform) {}
    func reversing() -> UIBezierPath { no() }
    func fill() {}
    func stroke() {}
    func fill(with: CGBlendMode, alpha: CGFloat) {}
    func stroke(with: CGBlendMode, alpha: CGFloat) {}
    func addClip() {}
    func contains(_ p: CGPoint) -> Bool { no() }
    func setLineDash(_ p: UnsafePointer<CGFloat>?, count: Int, phase: CGFloat) {}
}
func UIRectFill(_ r: CGRect) {}
func UIGraphicsPushContext(_ c: CGContext) {}
func UIGraphicsPopContext() {}
func UIGraphicsGetCurrentContext() -> CGContext? { nil }
class UIGraphicsRendererFormat: NSObject {}
class UIGraphicsImageRendererFormat: UIGraphicsRendererFormat { enum Range { case unspecified, automatic, extended, standard }; var scale: CGFloat = 1, opaque = false, preferredRange = Range.automatic; class func `default`() -> UIGraphicsImageRendererFormat { no() }; class func preferred() -> UIGraphicsImageRendererFormat { no() }; convenience init(for: UITraitCollection) { self.init() } }
class UIGraphicsImageRendererContext: NSObject { var cgContext: CGContext { no() }; func fill(_ r: CGRect) {}; func fill(_ r: CGRect, blendMode: CGBlendMode) {}; func stroke(_ r: CGRect) {}; func clip(to: CGRect) {}; var currentImage: UIImage { no() } }
class UIGraphicsImageRenderer: NSObject {
    init(size: CGSize) {}
    init(size: CGSize, format: UIGraphicsImageRendererFormat) {}
    init(bounds: CGRect) {}
    init(bounds: CGRect, format: UIGraphicsImageRendererFormat) {}
    func image(actions: (UIGraphicsImageRendererContext) -> Void) -> UIImage { no() }
    func pngData(actions: (UIGraphicsImageRendererContext) -> Void) -> Data { no() }
    func jpegData(withCompressionQuality: CGFloat, actions: (UIGraphicsImageRendererContext) -> Void) -> Data { no() }
}
class UIGraphicsPDFRendererFormat: UIGraphicsRendererFormat { var documentInfo: [String: Any] = [:] }
class UIGraphicsPDFRendererContext: NSObject { var cgContext: CGContext { no() }; var pdfContextBounds: CGRect { no() }; func beginPage() {}; func beginPage(withBounds: CGRect, pageInfo: [String: Any]) {}; func fill(_ r: CGRect) {} }
class UIGraphicsPDFRenderer: NSObject { init(bounds: CGRect) {}; init(bounds: CGRect, format: UIGraphicsPDFRendererFormat) {}; func pdfData(actions: (UIGraphicsPDFRendererContext) -> Void) -> Data { no() }; func writePDF(to: URL, withActions: (UIGraphicsPDFRendererContext) -> Void) throws {} }

enum UIUserInterfaceStyle: Int, Sendable { case unspecified, light, dark }
enum UIUserInterfaceIdiom: Int, Sendable { case unspecified, phone, pad, tv, carPlay, mac, vision }
enum UIUserInterfaceSizeClass: Int, Sendable { case unspecified, compact, regular }
enum UIUserInterfaceLayoutDirection: Int, Sendable { case leftToRight, rightToLeft }
enum UISemanticContentAttribute: Int, Sendable { case unspecified, playback, spatial, forceLeftToRight, forceRightToLeft }
class UITraitCollection: NSObject, @unchecked Sendable { var activeAppearance: UIUserInterfaceActiveAppearance { no() };
    override init() {}
    init(userInterfaceStyle: UIUserInterfaceStyle) {}
    init(displayScale: CGFloat) {}
    init(mutations: (inout UIMutableTraits) -> Void) {}
    class var current: UITraitCollection { get { no() } set {} }
    var userInterfaceStyle: UIUserInterfaceStyle { no() }
    var userInterfaceIdiom: UIUserInterfaceIdiom { no() }
    var displayScale: CGFloat { no() }
    var horizontalSizeClass: UIUserInterfaceSizeClass { no() }
    var verticalSizeClass: UIUserInterfaceSizeClass { no() }
    var layoutDirection: UIUserInterfaceLayoutDirection { no() }
    func performAsCurrent(_ b: () -> Void) {}
}
struct UIMutableTraits { var userInterfaceStyle = UIUserInterfaceStyle.light, displayScale: CGFloat = 1 }
protocol UITraitDefinition {}
enum UITraitUserInterfaceStyle: UITraitDefinition {}
enum UITraitDisplayScale: UITraitDefinition {}
enum UITraitHorizontalSizeClass: UITraitDefinition {}
protocol UITraitChangeRegistration {}
struct UITraitOverrides { var userInterfaceStyle = UIUserInterfaceStyle.light, layoutDirection = UITraitEnvironmentLayoutDirection.leftToRight, horizontalSizeClass = UIUserInterfaceSizeClass.regular, verticalSizeClass = UIUserInterfaceSizeClass.regular, activeAppearance = UIUserInterfaceActiveAppearance.active, preferredContentSizeCategory = UIContentSizeCategory.large, displayScale: CGFloat = 1, userInterfaceIdiom = UIUserInterfaceIdiom.pad }
enum UITraitEnvironmentLayoutDirection: Int, Sendable { case unspecified = -1, leftToRight, rightToLeft }

@preconcurrency @MainActor class UIResponder: NSObject {
    var next: UIResponder? { nil }
    var canBecomeFirstResponder: Bool { false }
    @discardableResult func becomeFirstResponder() -> Bool { false }
    @discardableResult func resignFirstResponder() -> Bool { false }
    var isFirstResponder: Bool { false }
    func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { false }
    func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {}
    func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}
    func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {}
    func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {}
    func pressesBegan(_ p: Set<UIPress>, with event: UIPressesEvent?) {}
    var undoManager: UndoManager? { nil }
    var editingInteractionConfiguration: UIEditingInteractionConfiguration { no() }
    var keyCommands: [UIKeyCommand]? { nil }
    func paste(_ s: Any?) {}
    func copy(_ s: Any?) {}
    func cut(_ s: Any?) {}
    func selectAll(_ s: Any?) {}
    func delete(_ s: Any?) {}
    var inputView: UIView? { nil }
    var inputAccessoryView: UIView? { nil }
    class var keyboardWillShowNotification: Notification.Name { Notification.Name("a") }
    class var keyboardWillHideNotification: Notification.Name { Notification.Name("b") }
    class var keyboardWillChangeFrameNotification: Notification.Name { Notification.Name("c") }
    class var keyboardDidShowNotification: Notification.Name { Notification.Name("d") }
    class var keyboardDidHideNotification: Notification.Name { Notification.Name("e") }
    class var keyboardFrameEndUserInfoKey: String { "" }
    class var keyboardAnimationDurationUserInfoKey: String { "" }
}
enum UIEditingInteractionConfiguration { case none, `default` }
class UIPress: NSObject {}
class UIPressesEvent: UIEvent, @unchecked Sendable {}
class UIKeyCommand: NSObject { static let inputEscape = "", inputUpArrow = "", inputDownArrow = "", inputLeftArrow = "", inputRightArrow = ""; convenience init(input: String, modifierFlags: UIKeyModifierFlags, action: Selector) { self.init() } }
struct UIKeyModifierFlags: OptionSet, Sendable { let rawValue: Int; static let command = Self(rawValue: 1), shift = Self(rawValue: 2), alternate = Self(rawValue: 4), control = Self(rawValue: 8) }
@preconcurrency @MainActor class UIEvent: NSObject { enum EventType: Int { case touches, motion, remoteControl, presses, scroll, hover, transform }; var type: EventType { no() }; var timestamp: TimeInterval { 0 }; var allTouches: Set<UITouch>? { nil }; func coalescedTouches(for: UITouch) -> [UITouch]? { nil }; func predictedTouches(for: UITouch) -> [UITouch]? { nil }; func touches(for: UIView) -> Set<UITouch>? { nil }; func touches(for: UIGestureRecognizer) -> Set<UITouch>? { nil }; var modifierFlags: UIKeyModifierFlags { no() } }
@preconcurrency @MainActor class UITouch: NSObject {
    enum Phase: Int, Sendable { case began, moved, stationary, ended, cancelled, regionEntered, regionMoved, regionExited }
    enum TouchType: Int, Sendable { case direct, indirect, pencil, indirectPointer; static let stylus = TouchType.pencil }
    struct Properties: OptionSet, Sendable { let rawValue: Int; static let force = Self(rawValue: 1), azimuth = Self(rawValue: 2), altitude = Self(rawValue: 4), location = Self(rawValue: 8), roll = Self(rawValue: 16) }
    var timestamp: TimeInterval { 0 }
    var phase: Phase { no() }
    var type: TouchType { no() }
    var tapCount: Int { 0 }
    var force: CGFloat { 0 }
    var maximumPossibleForce: CGFloat { 0 }
    var majorRadius: CGFloat { 0 }
    var majorRadiusTolerance: CGFloat { 0 }
    var altitudeAngle: CGFloat { 0 }
    var rollAngle: CGFloat { 0 }
    var estimationUpdateIndex: NSNumber? { nil }
    var estimatedProperties: Properties { no() }
    var estimatedPropertiesExpectingUpdates: Properties { no() }
    var view: UIView? { nil }
    var window: UIWindow? { nil }
    var gestureRecognizers: [UIGestureRecognizer]? { nil }
    func location(in: UIView?) -> CGPoint { no() }
    func preciseLocation(in: UIView?) -> CGPoint { no() }
    func previousLocation(in: UIView?) -> CGPoint { no() }
    func precisePreviousLocation(in: UIView?) -> CGPoint { no() }
    func azimuthAngle(in: UIView?) -> CGFloat { 0 }
    func azimuthUnitVector(in: UIView?) -> CGVector { no() }
}
protocol UICoordinateSpace: NSObjectProtocol { @preconcurrency @MainActor var bounds: CGRect { get } }
protocol UIInteraction: NSObjectProtocol {}
protocol UIAppearanceContainer {}
@preconcurrency @MainActor class UILayoutGuide: NSObject { var layoutFrame: CGRect { no() } }
@preconcurrency @MainActor class NSLayoutConstraint: NSObject { var constant: CGFloat = 0, isActive = false; class func activate(_ a: [NSLayoutConstraint]) {} }
@preconcurrency @MainActor class NSLayoutAnchor<T>: NSObject { func constraint(equalTo: NSLayoutAnchor<T>, constant: CGFloat = 0) -> NSLayoutConstraint { no() }; func constraint(lessThanOrEqualTo: NSLayoutAnchor<T>, constant: CGFloat = 0) -> NSLayoutConstraint { no() }; func constraint(greaterThanOrEqualTo: NSLayoutAnchor<T>, constant: CGFloat = 0) -> NSLayoutConstraint { no() }; func constraint(equalToConstant: CGFloat) -> NSLayoutConstraint { no() } }
@preconcurrency @MainActor class UIView: UIResponder, UICoordinateSpace, CALayerDelegate { func accessibilityActivate() -> Bool { false }; class var inheritedAnimationDuration: TimeInterval { 0 };
    enum ContentMode: Int { case scaleToFill, scaleAspectFit, scaleAspectFill, redraw, center, top, bottom, left, right, topLeft, topRight, bottomLeft, bottomRight }
    struct AutoresizingMask: OptionSet { let rawValue: UInt; static let flexibleWidth = Self(rawValue: 1), flexibleHeight = Self(rawValue: 2), flexibleTopMargin = Self(rawValue: 4), flexibleBottomMargin = Self(rawValue: 8), flexibleLeftMargin = Self(rawValue: 16), flexibleRightMargin = Self(rawValue: 32) }
    struct AnimationOptions: OptionSet, Sendable { let rawValue: UInt; static let curveEaseOut = Self(rawValue: 1), curveEaseIn = Self(rawValue: 2), curveEaseInOut = Self(rawValue: 4), curveLinear = Self(rawValue: 8), allowUserInteraction = Self(rawValue: 16), beginFromCurrentState = Self(rawValue: 32), layoutSubviews = Self(rawValue: 64), transitionCrossDissolve = Self(rawValue: 128), `repeat` = Self(rawValue: 256), autoreverse = Self(rawValue: 512) }
    override convenience init() { self.init(frame: .zero) }
    init(frame: CGRect) { super.init() }
    required init?(coder: NSCoder) { super.init() }
    class var layerClass: AnyClass { CALayer.self }
    var layer: CALayer { no() }
    var frame = CGRect.zero
    var bounds = CGRect.zero
    var center = CGPoint.zero
    var transform = CGAffineTransform.identity
    var transform3D = CATransform3DIdentity
    var alpha: CGFloat = 1
    var isHidden = false
    var isOpaque = false
    var clipsToBounds = false
    var backgroundColor: UIColor?
    var tintColor: UIColor!
    var contentMode = ContentMode.scaleToFill
    var contentScaleFactor: CGFloat = 1
    var autoresizingMask = AutoresizingMask()
    var translatesAutoresizingMaskIntoConstraints = true
    var isUserInteractionEnabled = true
    var isMultipleTouchEnabled = false
    var isExclusiveTouch = false
    var clearsContextBeforeDrawing = true
    var autoresizesSubviews = true
    var tag = 0
    var mask: UIView?
    var superview: UIView? { nil }
    var subviews: [UIView] { no() }
    var window: UIWindow? { nil }
    var safeAreaInsets: UIEdgeInsets { no() }
    var safeAreaLayoutGuide: UILayoutGuide { no() }
    var layoutMargins = UIEdgeInsets.zero
    var directionalLayoutMargins = NSDirectionalEdgeInsets.zero
    var gestureRecognizers: [UIGestureRecognizer]?
    var interactions: [any UIInteraction] = []
    var traitCollection: UITraitCollection { no() }
    var traitOverrides = UITraitOverrides()
    var overrideUserInterfaceStyle = UIUserInterfaceStyle.unspecified
    var semanticContentAttribute = UISemanticContentAttribute.unspecified
    var effectiveUserInterfaceLayoutDirection: UIUserInterfaceLayoutDirection { no() }
    var intrinsicContentSize: CGSize { no() }
    var leadingAnchor: NSLayoutAnchor<Int> { no() }
    var trailingAnchor: NSLayoutAnchor<Int> { no() }
    var topAnchor: NSLayoutAnchor<Double> { no() }
    var bottomAnchor: NSLayoutAnchor<Double> { no() }
    var widthAnchor: NSLayoutAnchor<String> { no() }
    var heightAnchor: NSLayoutAnchor<String> { no() }
    class var areAnimationsEnabled: Bool { true }
    class func setAnimationsEnabled(_ b: Bool) {}
    class func performWithoutAnimation(_ b: () -> Void) {}
    class func animate(withDuration: TimeInterval, animations: @escaping () -> Void) {}
    class func animate(withDuration: TimeInterval, animations: @escaping () -> Void, completion: ((Bool) -> Void)?) {}
    class func animate(withDuration: TimeInterval, delay: TimeInterval, options: AnimationOptions = [], animations: @escaping () -> Void, completion: ((Bool) -> Void)? = nil) {}
    class func animate(withDuration: TimeInterval, delay: TimeInterval, usingSpringWithDamping: CGFloat, initialSpringVelocity: CGFloat, options: AnimationOptions = [], animations: @escaping () -> Void, completion: ((Bool) -> Void)? = nil) {}
    class func animate(springDuration: TimeInterval = 0.5, bounce: CGFloat = 0, initialSpringVelocity: CGFloat = 0, delay: TimeInterval = 0, options: AnimationOptions = [], animations: () -> Void, completion: ((Bool) -> Void)? = nil) {}
    class func animate(_ a: Animation, changes: () -> Void, completion: (() -> Void)? = nil) {}
    class func transition(with: UIView, duration: TimeInterval, options: AnimationOptions = [], animations: (() -> Void)?, completion: ((Bool) -> Void)? = nil) {}
    func addSubview(_ v: UIView) {}
    func insertSubview(_ v: UIView, at: Int) {}
    func insertSubview(_ v: UIView, aboveSubview: UIView) {}
    func insertSubview(_ v: UIView, belowSubview: UIView) {}
    func exchangeSubview(at: Int, withSubviewAt: Int) {}
    func bringSubviewToFront(_ v: UIView) {}
    func sendSubviewToBack(_ v: UIView) {}
    func removeFromSuperview() {}
    func didAddSubview(_ v: UIView) {}
    func willRemoveSubview(_ v: UIView) {}
    func willMove(toSuperview: UIView?) {}
    func didMoveToSuperview() {}
    func willMove(toWindow: UIWindow?) {}
    func didMoveToWindow() {}
    func isDescendant(of: UIView) -> Bool { no() }
    func viewWithTag(_ t: Int) -> UIView? { nil }
    func setNeedsLayout() {}
    func layoutIfNeeded() {}
    func layoutSubviews() {}
    func setNeedsDisplay() {}
    func setNeedsDisplay(_ r: CGRect) {}
    func draw(_ r: CGRect) {}
    func draw(_ layer: CALayer, in: CGContext) {}
    func display(_ layer: CALayer) {}
    func action(for: CALayer, forKey: String) -> (any CAAction)? { nil }
    func sizeThatFits(_ s: CGSize) -> CGSize { no() }
    func sizeToFit() {}
    func systemLayoutSizeFitting(_ s: CGSize) -> CGSize { no() }
    func invalidateIntrinsicContentSize() {}
    func setContentHuggingPriority(_ p: UILayoutPriority, for: NSLayoutConstraint.Axis) {}
    func setContentCompressionResistancePriority(_ p: UILayoutPriority, for: NSLayoutConstraint.Axis) {}
    func safeAreaInsetsDidChange() {}
    func tintColorDidChange() {}
    func traitCollectionDidChange(_ t: UITraitCollection?) {}
    @discardableResult func registerForTraitChanges(_ t: [any UITraitDefinition.Type], handler: @escaping (Self, UITraitCollection) -> Void) -> any UITraitChangeRegistration { no() }
    @discardableResult func registerForTraitChanges(_ t: [any UITraitDefinition.Type], action: Selector) -> any UITraitChangeRegistration { no() }
    func hitTest(_ p: CGPoint, with: UIEvent?) -> UIView? { nil }
    func point(inside: CGPoint, with: UIEvent?) -> Bool { no() }
    func convert(_ p: CGPoint, to: UIView?) -> CGPoint { no() }
    func convert(_ p: CGPoint, from: UIView?) -> CGPoint { no() }
    func convert(_ p: CGRect, to: UIView?) -> CGRect { no() }
    func convert(_ p: CGRect, from: UIView?) -> CGRect { no() }
    func convert(_ p: CGPoint, to: any UICoordinateSpace) -> CGPoint { no() }
    func convert(_ p: CGPoint, from: any UICoordinateSpace) -> CGPoint { no() }
    func convert(_ p: CGRect, to: any UICoordinateSpace) -> CGRect { no() }
    func convert(_ p: CGRect, from: any UICoordinateSpace) -> CGRect { no() }
    func addGestureRecognizer(_ g: UIGestureRecognizer) {}
    func removeGestureRecognizer(_ g: UIGestureRecognizer) {}
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { no() }
    func addInteraction(_ i: any UIInteraction) {}
    func removeInteraction(_ i: any UIInteraction) {}
    @discardableResult func drawHierarchy(in: CGRect, afterScreenUpdates: Bool) -> Bool { no() }
    func snapshotView(afterScreenUpdates: Bool) -> UIView? { nil }
    func resizableSnapshotView(from: CGRect, afterScreenUpdates: Bool, withCapInsets: UIEdgeInsets) -> UIView? { nil }
    @discardableResult func endEditing(_ f: Bool) -> Bool { no() }
}
protocol CALayerDelegate: NSObjectProtocol {}
struct UILayoutPriority { static let required = Self(), defaultLow = Self(), defaultHigh = Self() }
extension NSLayoutConstraint { enum Axis { case horizontal, vertical } }
extension NSObject {
    nonisolated var isAccessibilityElement: Bool { get { no() } set {} }
    nonisolated var accessibilityLabel: String? { get { no() } set {} }
    nonisolated var accessibilityValue: String? { get { no() } set {} }
    nonisolated var accessibilityHint: String? { get { no() } set {} }
    nonisolated var accessibilityIdentifier: String? { get { no() } set {} }
    nonisolated var accessibilityFrame: CGRect { get { no() } set {} }
    nonisolated var accessibilityTraits: UIAccessibilityTraits { get { no() } set {} }
    nonisolated var accessibilityElements: [Any]? { get { no() } set {} }
    nonisolated var accessibilityElementsHidden: Bool { get { no() } set {} }
    nonisolated var accessibilityViewIsModal: Bool { get { no() } set {} }
    nonisolated var shouldGroupAccessibilityChildren: Bool { get { no() } set {} }
    nonisolated var accessibilityCustomActions: [UIAccessibilityCustomAction]? { get { no() } set {} }
}

extension NSMutableAttributedString { convenience init() { self.init(string: "") } }
struct UIContentSizeCategory: Hashable, Sendable { static let extraSmall = Self(), small = Self(), medium = Self(), large = Self(), extraLarge = Self(), extraExtraLarge = Self(), extraExtraExtraLarge = Self(), accessibilityMedium = Self(), accessibilityLarge = Self(), accessibilityExtraLarge = Self(), accessibilityExtraExtraLarge = Self(), accessibilityExtraExtraExtraLarge = Self() }
