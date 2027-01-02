// MARK: Shapes and pictures

struct CGVector: Hashable, Codable, Sendable { var dx: CGFloat = 0, dy: CGFloat = 0; init() {}; init(dx: CGFloat, dy: CGFloat) {}; init(dx: Double, dy: Double) {}; init(dx: Int, dy: Int) {}; static let zero = CGVector() }
struct CGAffineTransform: Hashable, Codable, Sendable {
    var a: CGFloat = 1, b: CGFloat = 0, c: CGFloat = 0, d: CGFloat = 1, tx: CGFloat = 0, ty: CGFloat = 0
    init() {}
    init(a: CGFloat, b: CGFloat, c: CGFloat, d: CGFloat, tx: CGFloat, ty: CGFloat) {}
    init(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ tx: CGFloat, _ ty: CGFloat) {}
    init(translationX: CGFloat, y: CGFloat) {}
    init(scaleX: CGFloat, y: CGFloat) {}
    init(rotationAngle: CGFloat) {}
    static let identity = CGAffineTransform()
    var isIdentity: Bool { no() }
    func translatedBy(x: CGFloat, y: CGFloat) -> Self { no() }
    func scaledBy(x: CGFloat, y: CGFloat) -> Self { no() }
    func rotated(by angle: CGFloat) -> Self { no() }
    func concatenating(_ other: Self) -> Self { no() }
    func inverted() -> Self { no() }
}
extension CGPoint: Hashable { func applying(_ t: CGAffineTransform) -> CGPoint { no() }; func hash(into h: inout Hasher) {} }
extension CGSize: Hashable { func applying(_ t: CGAffineTransform) -> CGSize { no() }; func hash(into h: inout Hasher) {} }
extension CGRect: Hashable { func inset(by: UIEdgeInsets) -> CGRect { no() }; func applying(_ t: CGAffineTransform) -> CGRect { no() }; func hash(into h: inout Hasher) {} }
enum CGPathElementType: Int32 { case moveToPoint, addLineToPoint, addQuadCurveToPoint, addCurveToPoint, closeSubpath }
struct CGPathElement { var type: CGPathElementType; var points: UnsafeMutablePointer<CGPoint> }
enum CGPathFillRule: Int { case winding, evenOdd }
enum CGLineCap: Int32 { case butt, round, square }
enum CGLineJoin: Int32 { case miter, round, bevel }
class CGPath: Hashable, @unchecked Sendable {
    init() {}
    init(rect: CGRect, transform: UnsafePointer<CGAffineTransform>?) {}
    init(ellipseIn: CGRect, transform: UnsafePointer<CGAffineTransform>?) {}
    init(roundedRect: CGRect, cornerWidth: CGFloat, cornerHeight: CGFloat, transform: UnsafePointer<CGAffineTransform>?) {}
    static func == (a: CGPath, b: CGPath) -> Bool { no() }
    func hash(into h: inout Hasher) {}
    var boundingBox: CGRect { no() }
    var boundingBoxOfPath: CGRect { no() }
    var currentPoint: CGPoint { no() }
    var isEmpty: Bool { no() }
    func contains(_ p: CGPoint, using rule: CGPathFillRule = .winding, transform: CGAffineTransform = .identity) -> Bool { no() }
    func copy() -> CGPath? { nil }
    func copy(using t: UnsafePointer<CGAffineTransform>?) -> CGPath? { nil }
    func copy(strokingWithWidth w: CGFloat, lineCap: CGLineCap, lineJoin: CGLineJoin, miterLimit: CGFloat, transform: CGAffineTransform = .identity) -> CGPath { no() }
    func copy(dashingWithPhase p: CGFloat, lengths: [CGFloat], transform: CGAffineTransform = .identity) -> CGPath { no() }
    func mutableCopy() -> CGMutablePath? { nil }
    func applyWithBlock(_ body: (UnsafePointer<CGPathElement>) -> Void) {}
    func intersects(_ other: CGPath, using: CGPathFillRule = .winding) -> Bool { no() }
    func union(_ other: CGPath, using: CGPathFillRule = .winding) -> CGPath { no() }
    func intersection(_ other: CGPath, using: CGPathFillRule = .winding) -> CGPath { no() }
    func subtracting(_ other: CGPath, using: CGPathFillRule = .winding) -> CGPath { no() }
}
class CGMutablePath: CGPath, @unchecked Sendable { func addRelativeArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, delta: CGFloat, transform: CGAffineTransform = .identity) {};
    override init() { super.init() }
    func move(to: CGPoint, transform: CGAffineTransform = .identity) {}
    func addLine(to: CGPoint, transform: CGAffineTransform = .identity) {}
    func addLines(between: [CGPoint], transform: CGAffineTransform = .identity) {}
    func addQuadCurve(to: CGPoint, control: CGPoint, transform: CGAffineTransform = .identity) {}
    func addCurve(to: CGPoint, control1: CGPoint, control2: CGPoint, transform: CGAffineTransform = .identity) {}
    func addRect(_ r: CGRect, transform: CGAffineTransform = .identity) {}
    func addRects(_ r: [CGRect], transform: CGAffineTransform = .identity) {}
    func addEllipse(in r: CGRect, transform: CGAffineTransform = .identity) {}
    func addRoundedRect(in r: CGRect, cornerWidth: CGFloat, cornerHeight: CGFloat, transform: CGAffineTransform = .identity) {}
    func addArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool, transform: CGAffineTransform = .identity) {}
    func addArc(tangent1End: CGPoint, tangent2End: CGPoint, radius: CGFloat, transform: CGAffineTransform = .identity) {}
    func addPath(_ p: CGPath, transform: CGAffineTransform = .identity) {}
    func closeSubpath() {}
}
struct CGColorRenderingIntent { static let defaultIntent = Self(), perceptual = Self() }
class CGColorSpace: @unchecked Sendable { init?(name: CFString) {}; static let sRGB = "" as NSString, extendedSRGB = "" as NSString, genericGrayGamma2_2 = "" as NSString, linearGray = "" as NSString, displayP3 = "" as NSString; var model: Int { 0 }; var numberOfComponents: Int { 0 } }
func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { no() }
func CGColorSpaceCreateDeviceGray() -> CGColorSpace { no() }
class CGColor: Hashable, @unchecked Sendable { init?(colorSpace: CGColorSpace, components: UnsafePointer<CGFloat>) {};
    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}
    init(srgbRed: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {}
    init(gray: CGFloat, alpha: CGFloat) {}
    static func == (a: CGColor, b: CGColor) -> Bool { no() }
    func hash(into h: inout Hasher) {}
    var components: [CGFloat]? { nil }
    var alpha: CGFloat { 0 }
    var colorSpace: CGColorSpace? { nil }
    func copy(alpha: CGFloat) -> CGColor? { nil }
    func converted(to: CGColorSpace, intent: CGColorRenderingIntent, options: CFDictionary?) -> CGColor? { nil }
}
enum CGImageAlphaInfo: UInt32 { case none, premultipliedLast, premultipliedFirst, last, first, noneSkipLast, noneSkipFirst, alphaOnly }
struct CGBitmapInfo: OptionSet, Sendable { let rawValue: UInt32; static let byteOrder32Little = Self(rawValue: 1), byteOrder32Big = Self(rawValue: 2), alphaInfoMask = Self(rawValue: 3) }
class CGDataProvider { init?(data: CFData) {}; init?(url: CFURL) {}; var data: CFData? { nil } }
class CGDataConsumer { init?(data: NSMutableData) {}; init?(url: CFURL) {} }
class CGImage: @unchecked Sendable { init?(jpegDataProviderSource: CGDataProvider, decode: UnsafePointer<CGFloat>?, shouldInterpolate: Bool, intent: CGColorRenderingIntent) { nil }; func copy(maskingColorComponents: [CGFloat]) -> CGImage? { nil }; func copy(colorSpace: CGColorSpace) -> CGImage? { nil };
    init?(width: Int, height: Int, bitsPerComponent: Int, bitsPerPixel: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: CGBitmapInfo, provider: CGDataProvider, decode: UnsafePointer<CGFloat>?, shouldInterpolate: Bool, intent: CGColorRenderingIntent) {}
    var width: Int { 0 }
    var height: Int { 0 }
    var bytesPerRow: Int { 0 }
    var bitsPerPixel: Int { 0 }
    var bitsPerComponent: Int { 0 }
    var alphaInfo: CGImageAlphaInfo { no() }
    var dataProvider: CGDataProvider? { nil }
    var colorSpace: CGColorSpace? { nil }
    func cropping(to r: CGRect) -> CGImage? { nil }
}
enum CGBlendMode: Int32 { case normal, multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, softLight, hardLight, difference, exclusion, hue, saturation, color, luminosity, clear, copy, sourceIn, sourceOut, sourceAtop, destinationOver, destinationIn, destinationOut, destinationAtop, xor, plusDarker, plusLighter }
enum CGInterpolationQuality: Int32 { case `default`, none, low, medium, high }
enum CGPathDrawingMode: Int32 { case fill, eoFill, stroke, fillStroke, eoFillStroke }
enum CGTextDrawingMode: Int32 { case fill, stroke, fillStroke, invisible }
enum CGPDFBox: Int32 { case mediaBox, cropBox, bleedBox, trimBox, artBox }
struct CGGradientDrawingOptions: OptionSet { let rawValue: UInt32; static let drawsBeforeStartLocation = Self(rawValue: 1), drawsAfterEndLocation = Self(rawValue: 2) }
class CGGradient { init?(colorsSpace: CGColorSpace?, colors: CFArray, locations: [CGFloat]?) {} }
class CGPDFDictionary {}
typealias CGPDFDictionaryRef = CGPDFDictionary
typealias CGPDFArrayRef = OpaquePointer
func CGPDFDictionaryGetArray(_ d: CGPDFDictionaryRef, _ k: UnsafePointer<CChar>, _ v: UnsafeMutablePointer<CGPDFArrayRef?>?) -> Bool { false }
func CGPDFArrayGetCount(_ a: CGPDFArrayRef) -> Int { 0 }
func CGPDFArrayGetDictionary(_ a: CGPDFArrayRef, _ i: Int, _ v: UnsafeMutablePointer<CGPDFDictionaryRef?>?) -> Bool { false }
func CGPDFDictionaryGetName(_ d: CGPDFDictionaryRef, _ k: UnsafePointer<CChar>, _ v: UnsafeMutablePointer<UnsafePointer<CChar>?>?) -> Bool { false }
class CGPDFPage: @unchecked Sendable { var document: CGPDFDocument? { nil }; func getBoxRect(_ b: CGPDFBox) -> CGRect { no() }; var rotationAngle: Int32 { 0 }; var pageNumber: Int { 0 }; var dictionary: CGPDFDictionaryRef? { nil }; func getDrawingTransform(_ b: CGPDFBox, rect: CGRect, rotate: Int32, preserveAspectRatio: Bool) -> CGAffineTransform { no() } }
class CGPDFDocument: @unchecked Sendable { init?(_ p: CGDataProvider) {}; init?(_ u: CFURL) {}; var numberOfPages: Int { 0 }; func page(at: Int) -> CGPDFPage? { nil }; var isEncrypted: Bool { no() }; var isUnlocked: Bool { no() }; func unlockWithPassword(_ p: String) -> Bool { no() } }
class CGContext { func setMiterLimit(_ l: CGFloat) {}; func replacePathWithStrokedPath() {};
    init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32) {}
    init?(consumer: CGDataConsumer, mediaBox: UnsafePointer<CGRect>?, _ info: CFDictionary?) {}
    init?(_ url: CFURL, mediaBox: UnsafePointer<CGRect>?, _ info: CFDictionary?) {}
    var data: UnsafeMutableRawPointer? { nil }
    var width: Int { 0 }
    var height: Int { 0 }
    var bytesPerRow: Int { 0 }
    var ctm: CGAffineTransform { no() }
    var userSpaceToDeviceSpaceTransform: CGAffineTransform { no() }
    var boundingBoxOfClipPath: CGRect { no() }
    var textPosition = CGPoint.zero
    var textMatrix = CGAffineTransform.identity
    var interpolationQuality = CGInterpolationQuality.default
    var path: CGPath? { nil }
    func saveGState() {}
    func restoreGState() {}
    func translateBy(x: CGFloat, y: CGFloat) {}
    func scaleBy(x: CGFloat, y: CGFloat) {}
    func rotate(by: CGFloat) {}
    func concatenate(_ t: CGAffineTransform) {}
    func setFillColor(_ c: CGColor) {}
    func setStrokeColor(_ c: CGColor) {}
    func setFillColor(gray: CGFloat, alpha: CGFloat) {}
    func setLineWidth(_ w: CGFloat) {}
    func setLineCap(_ c: CGLineCap) {}
    func setLineJoin(_ c: CGLineJoin) {}
    func setLineDash(phase: CGFloat, lengths: [CGFloat]) {}
    func setAlpha(_ a: CGFloat) {}
    func setBlendMode(_ m: CGBlendMode) {}
    func setShadow(offset: CGSize, blur: CGFloat, color: CGColor?) {}
    func setShadow(offset: CGSize, blur: CGFloat) {}
    func setShouldAntialias(_ b: Bool) {}
    func setAllowsAntialiasing(_ b: Bool) {}
    func setTextDrawingMode(_ m: CGTextDrawingMode) {}
    func fill(_ r: CGRect) {}
    func fill(_ r: [CGRect]) {}
    func stroke(_ r: CGRect) {}
    func stroke(_ r: CGRect, width: CGFloat) {}
    func clear(_ r: CGRect) {}
    func fillEllipse(in r: CGRect) {}
    func strokeEllipse(in r: CGRect) {}
    func fillPath(using rule: CGPathFillRule = .winding) {}
    func strokePath() {}
    func drawPath(using: CGPathDrawingMode) {}
    func beginPath() {}
    func closePath() {}
    func move(to: CGPoint) {}
    func addLine(to: CGPoint) {}
    func addLines(between: [CGPoint]) {}
    func addRect(_ r: CGRect) {}
    func addRects(_ r: [CGRect]) {}
    func addEllipse(in r: CGRect) {}
    func addPath(_ p: CGPath) {}
    func addArc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {}
    func addQuadCurve(to: CGPoint, control: CGPoint) {}
    func addCurve(to: CGPoint, control1: CGPoint, control2: CGPoint) {}
    func strokeLineSegments(between: [CGPoint]) {}
    func clip(using rule: CGPathFillRule = .winding) {}
    func clip(to r: CGRect) {}
    func clip(to r: [CGRect]) {}
    func clip(to r: CGRect, mask: CGImage) {}
    func draw(_ i: CGImage, in r: CGRect, byTiling: Bool = false) {}
    func drawPDFPage(_ p: CGPDFPage) {}
    func drawLinearGradient(_ g: CGGradient, start: CGPoint, end: CGPoint, options: CGGradientDrawingOptions) {}
    func drawRadialGradient(_ g: CGGradient, startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint, endRadius: CGFloat, options: CGGradientDrawingOptions) {}
    func makeImage() -> CGImage? { nil }
    func beginTransparencyLayer(auxiliaryInfo: CFDictionary?) {}
    func beginTransparencyLayer(in r: CGRect, auxiliaryInfo: CFDictionary?) {}
    func endTransparencyLayer() {}
    func beginPDFPage(_ d: CFDictionary?) {}
    func endPDFPage() {}
    func closePDF() {}
    func flush() {}
}
class CGImageSource {}
class CGImageDestination {}
func CGImageSourceCreateWithData(_ d: CFData, _ o: CFDictionary?) -> CGImageSource? { nil }
func CGImageSourceCreateWithURL(_ d: CFURL, _ o: CFDictionary?) -> CGImageSource? { nil }
func CGImageSourceGetCount(_ s: CGImageSource) -> Int { 0 }
func CGImageSourceCopyPropertiesAtIndex(_ s: CGImageSource, _ i: Int, _ o: CFDictionary?) -> CFDictionary? { nil }
func CGImageSourceCreateThumbnailAtIndex(_ s: CGImageSource, _ i: Int, _ o: CFDictionary?) -> CGImage? { nil }
func CGImageSourceCreateImageAtIndex(_ s: CGImageSource, _ i: Int, _ o: CFDictionary?) -> CGImage? { nil }
func CGImageDestinationCreateWithData(_ d: NSMutableData, _ t: CFString, _ n: Int, _ o: CFDictionary?) -> CGImageDestination? { nil }
func CGImageDestinationAddImage(_ d: CGImageDestination, _ i: CGImage, _ o: CFDictionary?) {}
@discardableResult func CGImageDestinationFinalize(_ d: CGImageDestination) -> Bool { false }
let kCGImageSourceCreateThumbnailFromImageAlways = "" as NSString, kCGImageSourceThumbnailMaxPixelSize = "" as NSString, kCGImageSourceCreateThumbnailWithTransform = "" as NSString, kCGImageSourceShouldCacheImmediately = "" as NSString, kCGImagePropertyPixelWidth = "" as NSString, kCGImagePropertyPixelHeight = "" as NSString, kCGImageDestinationLossyCompressionQuality = "" as NSString, kCGImagePropertyOrientation = "" as NSString, kCGImageSourceShouldCache = "" as NSString, kCGPDFContextTitle = "" as NSString, kCGPDFContextUserPassword = "" as NSString, kCGPDFContextOwnerPassword = "" as NSString, kCGPDFContextCreator = "" as NSString, kCGPDFContextMediaBox = "" as NSString

// MARK: Layers

func CACurrentMediaTime() -> CFTimeInterval { 0 }
struct CATransform3D { var m11: CGFloat = 0, m12: CGFloat = 0, m13: CGFloat = 0, m14: CGFloat = 0, m21: CGFloat = 0, m22: CGFloat = 0, m23: CGFloat = 0, m24: CGFloat = 0, m31: CGFloat = 0, m32: CGFloat = 0, m33: CGFloat = 0, m34: CGFloat = 0, m41: CGFloat = 0, m42: CGFloat = 0, m43: CGFloat = 0, m44: CGFloat = 0 }
let CATransform3DIdentity = CATransform3D()
func CATransform3DGetAffineTransform(_ t: CATransform3D) -> CGAffineTransform { no() }
func CATransform3DMakeAffineTransform(_ t: CGAffineTransform) -> CATransform3D { no() }
func CATransform3DMakeTranslation(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D { no() }
func CATransform3DMakeScale(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D { no() }
struct CALayerContentsGravity { static let resize = Self(), resizeAspect = Self(), resizeAspectFill = Self(), topLeft = Self(), center = Self(), bottomLeft = Self() }
struct CALayerCornerCurve { static let continuous = Self(), circular = Self() }
struct CACornerMask: OptionSet { let rawValue: UInt; static let layerMinXMinYCorner = Self(rawValue: 1), layerMaxXMinYCorner = Self(rawValue: 2), layerMinXMaxYCorner = Self(rawValue: 4), layerMaxXMaxYCorner = Self(rawValue: 8) }
struct CAShapeLayerLineCap { static let round = Self(), butt = Self(), square = Self() }
struct CAShapeLayerLineJoin { static let round = Self(), miter = Self(), bevel = Self() }
struct CAShapeLayerFillRule { static let evenOdd = Self(), nonZero = Self() }
struct CAMediaTimingFunctionName { static let easeOut = Self(), easeIn = Self(), easeInEaseOut = Self(), linear = Self(), `default` = Self() }
struct CAMediaTimingFillMode { static let forwards = Self(), backwards = Self(), both = Self(), removed = Self() }
protocol CAAction {}
class CAMediaTimingFunction: NSObject { init(name: CAMediaTimingFunctionName) {}; init(controlPoints: Float, _ b: Float, _ c: Float, _ d: Float) {} }
class CALayer: NSObject {
    override init() {}
    init(layer: Any) {}
    class func layoutManager() {}
    var frame = CGRect.zero, bounds = CGRect.zero, position = CGPoint.zero, anchorPoint = CGPoint.zero, zPosition: CGFloat = 0
    var transform = CATransform3DIdentity, sublayerTransform = CATransform3DIdentity
    func affineTransform() -> CGAffineTransform { no() }
    func setAffineTransform(_ t: CGAffineTransform) {}
    var sublayers: [CALayer]?
    var superlayer: CALayer? { nil }
    var mask: CALayer?
    var contents: Any?
    var contentsScale: CGFloat = 1, contentsRect = CGRect.zero, contentsGravity = CALayerContentsGravity.resize
    var backgroundColor: CGColor?, borderColor: CGColor?, shadowColor: CGColor?
    var borderWidth: CGFloat = 0, cornerRadius: CGFloat = 0, cornerCurve = CALayerCornerCurve.circular, maskedCorners = CACornerMask()
    var opacity: Float = 1, shadowOpacity: Float = 0, shadowRadius: CGFloat = 0, shadowOffset = CGSize.zero, shadowPath: CGPath?
    var isHidden = false, masksToBounds = false, isOpaque = false, allowsEdgeAntialiasing = false, drawsAsynchronously = false, shouldRasterize = false, rasterizationScale: CGFloat = 1, needsDisplayOnBoundsChange = false
    var compositingFilter: Any?, filters: [Any]?, name: String?
    var speed: Float = 1, timeOffset = 0.0, beginTime = 0.0, duration = 0.0
    var actions: [String: any CAAction]?
    weak var delegate: AnyObject?
    func addSublayer(_ l: CALayer) {}
    func insertSublayer(_ l: CALayer, at: UInt32) {}
    func insertSublayer(_ l: CALayer, below: CALayer?) {}
    func insertSublayer(_ l: CALayer, above: CALayer?) {}
    func removeFromSuperlayer() {}
    func setNeedsDisplay() {}
    func setNeedsDisplay(_ r: CGRect) {}
    func displayIfNeeded() {}
    func display() {}
    func draw(in c: CGContext) {}
    func render(in c: CGContext) {}
    func setNeedsLayout() {}
    func layoutIfNeeded() {}
    func layoutSublayers() {}
    func add(_ a: CAAnimation, forKey: String?) {}
    func removeAnimation(forKey: String) {}
    func removeAllAnimations() {}
    func animation(forKey: String) -> CAAnimation? { nil }
    func animationKeys() -> [String]? { nil }
    func presentation() -> Self? { nil }
    func model() -> Self { no() }
    func convert(_ p: CGPoint, from: CALayer?) -> CGPoint { no() }
    func convert(_ p: CGPoint, to: CALayer?) -> CGPoint { no() }
    func convert(_ p: CGRect, from: CALayer?) -> CGRect { no() }
    func convert(_ p: CGRect, to: CALayer?) -> CGRect { no() }
    func contains(_ p: CGPoint) -> Bool { no() }
    func hitTest(_ p: CGPoint) -> CALayer? { nil }
    func action(forKey: String) -> (any CAAction)? { nil }
    class func needsDisplay(forKey: String) -> Bool { false }
    class func defaultAction(forKey: String) -> (any CAAction)? { nil }
}
class CAShapeLayer: CALayer {
    var path: CGPath?, fillColor: CGColor?, strokeColor: CGColor?
    var lineWidth: CGFloat = 1, strokeStart: CGFloat = 0, strokeEnd: CGFloat = 1, miterLimit: CGFloat = 10, lineDashPhase: CGFloat = 0
    var lineCap = CAShapeLayerLineCap.butt, lineJoin = CAShapeLayerLineJoin.miter, fillRule = CAShapeLayerFillRule.nonZero
    var lineDashPattern: [NSNumber]?
}
class CAGradientLayer: CALayer { var type: CAGradientLayerType = .axial; var colors: [Any]?, locations: [NSNumber]?, startPoint = CGPoint.zero, endPoint = CGPoint.zero }
class CAReplicatorLayer: CALayer { var instanceCount = 1, instanceDelay = 0.0, instanceTransform = CATransform3DIdentity, instanceColor: CGColor? }
class CATiledLayer: CALayer { class func fadeDuration() -> CFTimeInterval { 0 }; var levelsOfDetail = 1, levelsOfDetailBias = 0, tileSize = CGSize.zero }
class CAMetalLayer: CALayer {}
class CAAnimation: NSObject, CAAction { var duration = 0.0, beginTime = 0.0, timeOffset = 0.0, repeatCount: Float = 0, repeatDuration = 0.0, autoreverses = false, speed: Float = 1, fillMode = CAMediaTimingFillMode.removed, isRemovedOnCompletion = true, timingFunction: CAMediaTimingFunction?; var delegate: AnyObject?; var preferredFrameRateRange: CAFrameRateRange = .default }
class CAPropertyAnimation: CAAnimation { var keyPath: String?, isAdditive = false, isCumulative = false; convenience init(keyPath: String?) { self.init() } }
class CABasicAnimation: CAPropertyAnimation { var fromValue: Any?, toValue: Any?, byValue: Any? }
class CAKeyframeAnimation: CAPropertyAnimation { var values: [Any]?, keyTimes: [NSNumber]?, path: CGPath?, timingFunctions: [CAMediaTimingFunction]? }
class CASpringAnimation: CABasicAnimation { var mass: CGFloat = 1, stiffness: CGFloat = 1, damping: CGFloat = 1, initialVelocity: CGFloat = 0; var settlingDuration: CFTimeInterval { 0 }; convenience init(perceptualDuration: Double, bounce: CGFloat) { self.init() } }
class CAAnimationGroup: CAAnimation { var animations: [CAAnimation]? }
class CATransaction { class func begin() {}; class func commit() {}; class func flush() {}; class func setDisableActions(_ b: Bool) {}; class func setAnimationDuration(_ d: Double) {}; class func setAnimationTimingFunction(_ f: CAMediaTimingFunction?) {}; class func setCompletionBlock(_ b: (() -> Void)?) {} }
struct CAFrameRateRange: Equatable, Sendable { init(minimum: Float, maximum: Float, preferred: Float? = nil) {}; static let `default` = CAFrameRateRange(minimum: 0, maximum: 0); var minimum: Float { 0 }; var maximum: Float { 0 } }
class CADisplayLink: NSObject { init(target: Any, selector: Selector) {}; func add(to: RunLoop, forMode: RunLoop.Mode) {}; func remove(from: RunLoop, forMode: RunLoop.Mode) {}; func invalidate() {}; var isPaused = false; var timestamp: CFTimeInterval { 0 }; var targetTimestamp: CFTimeInterval { 0 }; var duration: CFTimeInterval { 0 }; var preferredFrameRateRange: CAFrameRateRange = .default }

// MARK: Lines of words

class CTFont: @unchecked Sendable {}
class CTFontDescriptor {}
class CTLine {}
class CTRun {}
class CTTypesetter {}
class CTParagraphStyle {}
class CTTextTab {}
class CTRunDelegate {}
class CTFramesetter {}
class CTFrame {}
enum CTFontUIFontType: UInt32 { case system, userFixedPitch, emphasizedSystem }
struct CTFontSymbolicTraits: OptionSet { let rawValue: UInt32; static let traitBold = Self(rawValue: 1), boldTrait = Self(rawValue: 1), traitItalic = Self(rawValue: 2), italicTrait = Self(rawValue: 2), monoSpaceTrait = Self(rawValue: 4), traitMonoSpace = Self(rawValue: 4) }
enum CTFontManagerScope: UInt32 { case none, process, persistent, session }
enum CTTextAlignment: UInt8 { case left, right, center, justified, natural }
enum CTLineBreakMode: UInt8 { case byWordWrapping, byCharWrapping, byClipping, byTruncatingHead, byTruncatingTail, byTruncatingMiddle }
enum CTLineTruncationType: UInt32 { case start, end, middle }
enum CTWritingDirection: Int8 { case natural = -1, leftToRight, rightToLeft }
struct CTLineBoundsOptions: OptionSet { let rawValue: UInt; static let useOpticalBounds = Self(rawValue: 1), useGlyphPathBounds = Self(rawValue: 2), excludeTypographicLeading = Self(rawValue: 4) }
struct CTUnderlineStyle: OptionSet { let rawValue: Int32; static let single = Self(rawValue: 1), thick = Self(rawValue: 2), double = Self(rawValue: 9) }
enum CTParagraphStyleSpecifier: UInt32 { case alignment, firstLineHeadIndent, headIndent, tailIndent, tabStops, defaultTabInterval, lineBreakMode, lineHeightMultiple, maximumLineHeight, minimumLineHeight, lineSpacing, paragraphSpacing, paragraphSpacingBefore, baseWritingDirection, maximumLineSpacing, minimumLineSpacing, lineSpacingAdjustment, lineBoundsOptions }
struct CTParagraphStyleSetting { init(spec: CTParagraphStyleSpecifier, valueSize: Int, value: UnsafeRawPointer) {} }
struct CTRunDelegateCallbacks { init(version: Int, dealloc: @escaping (UnsafeMutableRawPointer) -> Void, getAscent: @escaping (UnsafeMutableRawPointer) -> CGFloat, getDescent: @escaping (UnsafeMutableRawPointer) -> CGFloat, getWidth: @escaping (UnsafeMutableRawPointer) -> CGFloat) {} }
let kCTRunDelegateVersion1 = 1, kCTRunDelegateCurrentVersion = 1
func CTRunDelegateCreate(_ c: UnsafePointer<CTRunDelegateCallbacks>, _ r: UnsafeMutableRawPointer?) -> CTRunDelegate? { nil }
func CTFontCreateWithName(_ n: CFString, _ s: CGFloat, _ m: UnsafePointer<CGAffineTransform>?) -> CTFont { no() }
func CTFontCreateUIFontForLanguage(_ t: CTFontUIFontType, _ s: CGFloat, _ l: CFString?) -> CTFont? { nil }
func CTFontCreateCopyWithSymbolicTraits(_ f: CTFont, _ s: CGFloat, _ m: UnsafePointer<CGAffineTransform>?, _ v: CTFontSymbolicTraits, _ k: CTFontSymbolicTraits) -> CTFont? { nil }
func CTFontCreateCopyWithAttributes(_ f: CTFont, _ s: CGFloat, _ m: UnsafePointer<CGAffineTransform>?, _ d: CTFontDescriptor?) -> CTFont { no() }
typealias CGGlyph = UInt16
func CTFontCreatePathForGlyph(_ f: CTFont, _ g: UInt16, _ m: UnsafePointer<CGAffineTransform>?) -> CGPath? { nil }
func CTRunGetGlyphs(_ r: CTRun, _ o: CFRange, _ b: UnsafeMutablePointer<CGGlyph>) {}
func CTFontGetSymbolicTraits(_ f: CTFont) -> CTFontSymbolicTraits { no() }
func CTFontCopyPostScriptName(_ f: CTFont) -> CFString { no() }
func CTFontCopyFamilyName(_ f: CTFont) -> CFString { no() }
func CTFontCopyFullName(_ f: CTFont) -> CFString { no() }
func CTFontGetSize(_ f: CTFont) -> CGFloat { no() }
func CTFontGetAscent(_ f: CTFont) -> CGFloat { no() }
func CTFontGetDescent(_ f: CTFont) -> CGFloat { no() }
func CTFontGetLeading(_ f: CTFont) -> CGFloat { no() }
@discardableResult func CTFontManagerRegisterFontsForURL(_ u: CFURL, _ s: CTFontManagerScope, _ e: UnsafeMutablePointer<Unmanaged<AnyObject>?>?) -> Bool { no() }
func CTLineCreateWithAttributedString(_ s: NSAttributedString) -> CTLine { no() }
func CTLineGetTypographicBounds(_ l: CTLine, _ a: UnsafeMutablePointer<CGFloat>?, _ d: UnsafeMutablePointer<CGFloat>?, _ g: UnsafeMutablePointer<CGFloat>?) -> Double { 0 }
func CTLineGetBoundsWithOptions(_ l: CTLine, _ o: CTLineBoundsOptions) -> CGRect { no() }
func CTLineGetTrailingWhitespaceWidth(_ l: CTLine) -> Double { 0 }
func CTLineGetImageBounds(_ l: CTLine, _ c: CGContext?) -> CGRect { no() }
func CTLineGetStringRange(_ l: CTLine) -> CFRange { no() }
func CTLineGetGlyphRuns(_ l: CTLine) -> CFArray { no() }
func CTLineDraw(_ l: CTLine, _ c: CGContext) {}
func CTLineCreateTruncatedLine(_ l: CTLine, _ w: Double, _ t: CTLineTruncationType, _ k: CTLine?) -> CTLine? { nil }
func CTLineCreateJustifiedLine(_ l: CTLine, _ f: CGFloat, _ w: Double) -> CTLine? { nil }
func CTTypesetterCreateWithAttributedString(_ s: NSAttributedString) -> CTTypesetter { no() }
func CTTypesetterSuggestLineBreak(_ t: CTTypesetter, _ s: Int, _ w: Double) -> Int { 0 }
func CTTypesetterSuggestLineBreakWithOffset(_ t: CTTypesetter, _ s: Int, _ w: Double, _ o: Double) -> Int { 0 }
func CTTypesetterCreateLine(_ t: CTTypesetter, _ r: CFRange) -> CTLine { no() }
func CTTypesetterCreateLineWithOffset(_ t: CTTypesetter, _ r: CFRange, _ o: Double) -> CTLine { no() }
func CTTextTabCreate(_ a: CTTextAlignment, _ l: Double, _ o: CFDictionary?) -> CTTextTab { no() }
func CTParagraphStyleCreate(_ s: UnsafePointer<CTParagraphStyleSetting>?, _ n: Int) -> CTParagraphStyle { no() }
func CTRunGetGlyphCount(_ r: CTRun) -> Int { 0 }
func CTRunGetPositions(_ r: CTRun, _ g: CFRange, _ b: UnsafeMutablePointer<CGPoint>) {}
func CTRunGetAttributes(_ r: CTRun) -> CFDictionary { no() }
func CTRunGetTypographicBounds(_ r: CTRun, _ g: CFRange, _ a: UnsafeMutablePointer<CGFloat>?, _ d: UnsafeMutablePointer<CGFloat>?, _ l: UnsafeMutablePointer<CGFloat>?) -> Double { 0 }
let kCTFontAttributeName = "" as NSString, kCTForegroundColorAttributeName = "" as NSString, kCTParagraphStyleAttributeName = "" as NSString, kCTRunDelegateAttributeName = "" as NSString, kCTUnderlineStyleAttributeName = "" as NSString, kCTKernAttributeName = "" as NSString, kCTBaselineOffsetAttributeName = "" as NSString, kCTForegroundColorFromContextAttributeName = "" as NSString, kCTStrokeWidthAttributeName = "" as NSString

struct CAGradientLayerType: Hashable, Sendable { static let axial = Self(), radial = Self(), conic = Self() }
protocol MTLDevice { func supportsFamily(_ f: MTLGPUFamily) -> Bool }
enum MTLGPUFamily: Int { case apple1, apple2, apple3, apple4, apple5, apple6, apple7, apple8, apple9 }
func MTLCreateSystemDefaultDevice() -> (any MTLDevice)? { nil }
