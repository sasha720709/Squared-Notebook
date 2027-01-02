// MARK: Gestures

@preconcurrency @MainActor class UIGestureRecognizer: NSObject {
    enum State: Int, Sendable { case possible, began, changed, ended, cancelled, failed; static let recognized = State.ended }
    init(target: Any?, action: Selector?) { super.init() }
    override convenience init() { self.init(target: nil, action: nil) }
    func addTarget(_ t: Any, action: Selector) {}
    func removeTarget(_ t: Any?, action: Selector?) {}
    var state = State.possible
    weak var delegate: (any UIGestureRecognizerDelegate)?
    var isEnabled = true
    var view: UIView? { nil }
    var name: String?
    var cancelsTouchesInView = true, delaysTouchesBegan = false, delaysTouchesEnded = true, requiresExclusiveTouchType = true
    var allowedTouchTypes: [NSNumber] = [], allowedPressTypes: [NSNumber] = []
    var buttonMask: UIEvent.ButtonMask { no() }
    var modifierFlags: UIKeyModifierFlags { no() }
    var numberOfTouches: Int { 0 }
    func location(in: UIView?) -> CGPoint { no() }
    func location(ofTouch: Int, in: UIView?) -> CGPoint { no() }
    func require(toFail: UIGestureRecognizer) {}
    func reset() {}
    func ignore(_ t: UITouch, for: UIEvent) {}
    func canPrevent(_ g: UIGestureRecognizer) -> Bool { no() }
    func canBePrevented(by g: UIGestureRecognizer) -> Bool { no() }
    func shouldReceive(_ e: UIEvent) -> Bool { no() }
    func shouldRequireFailure(of g: UIGestureRecognizer) -> Bool { no() }
    func shouldBeRequiredToFail(by g: UIGestureRecognizer) -> Bool { no() }
    func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {}
    func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {}
    func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {}
    func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {}
    func touchesEstimatedPropertiesUpdated(_ touches: Set<UITouch>) {}
}
extension UIEvent { struct ButtonMask: OptionSet, Sendable { let rawValue: Int; static let primary = Self(rawValue: 1), secondary = Self(rawValue: 2) } }
@preconcurrency @MainActor protocol UIGestureRecognizerDelegate: NSObjectProtocol {
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith: UIGestureRecognizer) -> Bool
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf: UIGestureRecognizer) -> Bool
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy: UIGestureRecognizer) -> Bool
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive: UITouch) -> Bool
}
extension UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { true }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith: UIGestureRecognizer) -> Bool { true }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf: UIGestureRecognizer) -> Bool { true }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy: UIGestureRecognizer) -> Bool { true }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive: UITouch) -> Bool { true }
}
class UITapGestureRecognizer: UIGestureRecognizer { var numberOfTapsRequired = 1, numberOfTouchesRequired = 1, buttonMaskRequired = UIEvent.ButtonMask.primary }
class UIPanGestureRecognizer: UIGestureRecognizer { var minimumNumberOfTouches = 1, maximumNumberOfTouches = 1, allowedScrollTypesMask = UIScrollTypeMask(); func translation(in: UIView?) -> CGPoint { no() }; func setTranslation(_ p: CGPoint, in: UIView?) {}; func velocity(in: UIView?) -> CGPoint { no() } }
struct UIScrollTypeMask: OptionSet, Sendable { let rawValue: Int; static let all = Self(rawValue: 3), continuous = Self(rawValue: 2), discrete = Self(rawValue: 1) }
class UIPinchGestureRecognizer: UIGestureRecognizer { var scale: CGFloat = 1; var velocity: CGFloat { 0 } }
class UIRotationGestureRecognizer: UIGestureRecognizer { var rotation: CGFloat = 0; var velocity: CGFloat { 0 } }
class UILongPressGestureRecognizer: UIGestureRecognizer { var minimumPressDuration = 0.5, allowableMovement: CGFloat = 10, numberOfTapsRequired = 0, numberOfTouchesRequired = 1 }
class UISwipeGestureRecognizer: UIGestureRecognizer { struct Direction: OptionSet { let rawValue: UInt; static let left = Self(rawValue: 1), right = Self(rawValue: 2), up = Self(rawValue: 4), down = Self(rawValue: 8) }; var direction = Direction.right, numberOfTouchesRequired = 1 }
class UIHoverGestureRecognizer: UIGestureRecognizer { var zOffset: CGFloat { 0 }; var altitudeAngle: CGFloat { 0 }; var rollAngle: CGFloat { 0 }; func azimuthAngle(in: UIView?) -> CGFloat { 0 } }
class UIScreenEdgePanGestureRecognizer: UIPanGestureRecognizer { var edges = UIRectEdge() }

// MARK: Scrolling

@preconcurrency @MainActor protocol UIScrollViewDelegate: NSObjectProtocol {
    func scrollViewDidScroll(_ s: UIScrollView)
    func scrollViewDidZoom(_ s: UIScrollView)
    func scrollViewWillBeginDragging(_ s: UIScrollView)
    func scrollViewWillEndDragging(_ s: UIScrollView, withVelocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>)
    func scrollViewDidEndDragging(_ s: UIScrollView, willDecelerate: Bool)
    func scrollViewWillBeginDecelerating(_ s: UIScrollView)
    func scrollViewDidEndDecelerating(_ s: UIScrollView)
    func scrollViewDidEndScrollingAnimation(_ s: UIScrollView)
    func viewForZooming(in s: UIScrollView) -> UIView?
    func scrollViewWillBeginZooming(_ s: UIScrollView, with: UIView?)
    func scrollViewDidEndZooming(_ s: UIScrollView, with: UIView?, atScale: CGFloat)
    func scrollViewShouldScrollToTop(_ s: UIScrollView) -> Bool
}
extension UIScrollViewDelegate {
    func scrollViewDidScroll(_ s: UIScrollView) {}
    func scrollViewDidZoom(_ s: UIScrollView) {}
    func scrollViewWillBeginDragging(_ s: UIScrollView) {}
    func scrollViewWillEndDragging(_ s: UIScrollView, withVelocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {}
    func scrollViewDidEndDragging(_ s: UIScrollView, willDecelerate: Bool) {}
    func scrollViewWillBeginDecelerating(_ s: UIScrollView) {}
    func scrollViewDidEndDecelerating(_ s: UIScrollView) {}
    func scrollViewDidEndScrollingAnimation(_ s: UIScrollView) {}
    func viewForZooming(in s: UIScrollView) -> UIView? { nil }
    func scrollViewWillBeginZooming(_ s: UIScrollView, with: UIView?) {}
    func scrollViewDidEndZooming(_ s: UIScrollView, with: UIView?, atScale: CGFloat) {}
    func scrollViewShouldScrollToTop(_ s: UIScrollView) -> Bool { true }
}
class UIScrollView: UIView { var topEdgeEffect: UIScrollEdgeEffect { no() }; var bottomEdgeEffect: UIScrollEdgeEffect { no() }; var leftEdgeEffect: UIScrollEdgeEffect { no() }; var rightEdgeEffect: UIScrollEdgeEffect { no() };
    enum ContentInsetAdjustmentBehavior: Int { case automatic, scrollableAxes, never, always }
    struct DecelerationRate: Equatable { static let normal = Self(rawValue: 1), fast = Self(rawValue: 2); let rawValue: CGFloat }
    enum KeyboardDismissMode: Int { case none, onDrag, interactive }
    var contentOffset = CGPoint.zero
    var contentSize = CGSize.zero
    var contentInset = UIEdgeInsets.zero
    var adjustedContentInset: UIEdgeInsets { no() }
    var contentInsetAdjustmentBehavior = ContentInsetAdjustmentBehavior.automatic
    weak var delegate: (any UIScrollViewDelegate)?
    var isScrollEnabled = true, isPagingEnabled = false, isDirectionalLockEnabled = false, bounces = true, alwaysBounceVertical = false, alwaysBounceHorizontal = false, bouncesZoom = true, bouncesVertically = true, bouncesHorizontally = true
    var showsVerticalScrollIndicator = true, showsHorizontalScrollIndicator = true, scrollIndicatorInsets = UIEdgeInsets.zero, verticalScrollIndicatorInsets = UIEdgeInsets.zero
    var decelerationRate = DecelerationRate.normal
    var delaysContentTouches = true, canCancelContentTouches = true, scrollsToTop = true
    var minimumZoomScale: CGFloat = 1, maximumZoomScale: CGFloat = 1, zoomScale: CGFloat = 1
    var keyboardDismissMode = KeyboardDismissMode.none
    var isTracking: Bool { no() }
    var isDragging: Bool { no() }
    var isDecelerating: Bool { no() }
    var isZooming: Bool { no() }
    var isZoomBouncing: Bool { no() }
    var isScrollAnimating: Bool { no() }
    var panGestureRecognizer: UIPanGestureRecognizer { no() }
    var pinchGestureRecognizer: UIPinchGestureRecognizer? { nil }
    var frameLayoutGuide: UILayoutGuide { no() }
    var contentLayoutGuide: UILayoutGuide { no() }
    func setContentOffset(_ p: CGPoint, animated: Bool) {}
    func scrollRectToVisible(_ r: CGRect, animated: Bool) {}
    func setZoomScale(_ s: CGFloat, animated: Bool) {}
    func zoom(to: CGRect, animated: Bool) {}
    func flashScrollIndicators() {}
    func stopScrollingAndZooming() {}
    func touchesShouldCancel(in: UIView) -> Bool { no() }
    func touchesShouldBegin(_ t: Set<UITouch>, with: UIEvent?, in: UIView) -> Bool { no() }
    func adjustedContentInsetDidChange() {}
}

// MARK: Controls

class UIImageView: UIView { init(image: UIImage?) { super.init(frame: .zero) }; override init(frame: CGRect) { super.init(frame: frame) }; required init?(coder: NSCoder) { nil }; var image: UIImage?, highlightedImage: UIImage?, isHighlighted = false, preferredSymbolConfiguration: UIImage.SymbolConfiguration? }
class UILabel: UIView { var text: String?, attributedText: NSAttributedString?, font: UIFont!, textColor: UIColor!, textAlignment = NSTextAlignment.natural, numberOfLines = 1, lineBreakMode = NSLineBreakMode.byTruncatingTail, adjustsFontSizeToFitWidth = false, minimumScaleFactor: CGFloat = 0, baselineAdjustment = 0, adjustsFontForContentSizeCategory = false }
class UIControl: UIView {
    struct Event: OptionSet, Sendable { let rawValue: UInt; static let touchUpInside = Self(rawValue: 1), touchDown = Self(rawValue: 2), valueChanged = Self(rawValue: 4), primaryActionTriggered = Self(rawValue: 8), editingDidEndOnExit = Self(rawValue: 1 << 19), editingChanged = Self(rawValue: 16), touchUpOutside = Self(rawValue: 32), touchCancel = Self(rawValue: 64), menuActionTriggered = Self(rawValue: 128) }
    struct State: OptionSet, Hashable, Sendable { let rawValue: UInt; static let normal = Self([]), highlighted = Self(rawValue: 1), disabled = Self(rawValue: 2), selected = Self(rawValue: 4) }
    var isEnabled = true, isSelected = false, isHighlighted = false, showsMenuAsPrimaryAction = false, isContextMenuInteractionEnabled = false
    func addTarget(_ t: Any?, action: Selector, for: Event) {}
    func removeTarget(_ t: Any?, action: Selector?, for: Event) {}
    func addAction(_ a: UIAction, for: Event) {}
    func sendActions(for: Event) {}
    var contextMenuInteraction: UIContextMenuInteraction? { nil }
}
class UIContextMenuConfiguration: NSObject {}
@MainActor protocol UIContextMenuInteractionDelegate: AnyObject { func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? }
class UIContextMenuInteraction: NSObject, UIInteraction { weak var delegate: UIContextMenuInteractionDelegate? { nil } }
class UIButton: UIControl {
    enum ButtonType: Int { case custom, system, close }
    struct Configuration { static func plain() -> Self { no() }; static func filled() -> Self { no() }; static func tinted() -> Self { no() }; static func gray() -> Self { no() }; static func glass() -> Self { no() }; static func borderless() -> Self { no() }; var title: String?, image: UIImage?, baseBackgroundColor: UIColor?, baseForegroundColor: UIColor?, contentInsets = NSDirectionalEdgeInsets.zero, cornerStyle = CornerStyle.capsule, preferredSymbolConfigurationForImage: UIImage.SymbolConfiguration?; enum CornerStyle { case capsule, fixed, dynamic, small, medium, large } }
    convenience init(type: ButtonType) { self.init(frame: .zero) }
    convenience init(type: ButtonType, primaryAction: UIAction?) { self.init(frame: .zero) }
    convenience init(configuration: Configuration, primaryAction: UIAction? = nil) { self.init(frame: .zero) }
    var configuration: Configuration?
    var menu: UIMenu?
    var titleLabel: UILabel? { nil }
    var imageView: UIImageView? { nil }
    func setTitle(_ t: String?, for: UIControl.State) {}
    func setImage(_ i: UIImage?, for: UIControl.State) {}
    func setTitleColor(_ c: UIColor?, for: UIControl.State) {}
    func setPreferredSymbolConfiguration(_ c: UIImage.SymbolConfiguration?, forImageIn: UIControl.State) {}
    var isPointerInteractionEnabled = false
}
@preconcurrency @MainActor class UIMenuElement: NSObject { struct Attributes: OptionSet, Sendable { let rawValue: UInt; static let destructive = Self(rawValue: 1), disabled = Self(rawValue: 2), hidden = Self(rawValue: 4), keepsMenuPresented = Self(rawValue: 8) }; enum State: Int { case off, on, mixed } }
class UIAction: UIMenuElement { struct Identifier: Hashable, Sendable { init(_ s: String) {} }; init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, selectedImage: UIImage? = nil, identifier: Identifier? = nil, discoverabilityTitle: String? = nil, attributes: Attributes = [], state: State = .off, handler: @escaping (UIAction) -> Void) {}; var attributes: Attributes = [], state = State.off, title = "", image: UIImage? }
extension UIAction { func performWithSender(_ sender: Any?, target: Any?) {} }
class UIMenu: UIMenuElement { struct Options: OptionSet, Sendable { let rawValue: UInt; static let displayInline = Self(rawValue: 1), destructive = Self(rawValue: 2), singleSelection = Self(rawValue: 4), displayAsPalette = Self(rawValue: 8) }; struct Identifier: Hashable, Sendable { init(_ s: String) {}; static let edit = Self(""), lookup = Self(""), share = Self(""), format = Self(""), file = Self(""), undoRedo = Self(""), standardEdit = Self("") }; enum ElementSize { case small, medium, large, automatic }; init(title: String = "", subtitle: String? = nil, image: UIImage? = nil, identifier: Identifier? = nil, options: Options = [], preferredElementSize: ElementSize = .large, children: [UIMenuElement] = []) {}; var children: [UIMenuElement] { no() }; var preferredElementSize = ElementSize.large }
class UICommand: UIMenuElement {}
@preconcurrency @MainActor class UIEditMenuConfiguration: NSObject { init(identifier: AnyHashable?, sourcePoint: CGPoint) {}; var identifier: AnyHashable { no() }; var sourcePoint: CGPoint { no() }; var preferredArrowDirection = 0 }
@preconcurrency @MainActor class UIEditMenuInteraction: NSObject, UIInteraction { init(delegate: (any UIEditMenuInteractionDelegate)?) {}; func presentEditMenu(with: UIEditMenuConfiguration) {}; func dismissMenu() {}; func reloadVisibleMenu() {}; func updateVisibleMenuPosition(animated: Bool) {} }
@preconcurrency @MainActor protocol UIEditMenuInteractionAnimating { func addAnimations(_ b: @escaping () -> Void); func addCompletion(_ b: @escaping () -> Void) }
@preconcurrency @MainActor protocol UIEditMenuInteractionDelegate: NSObjectProtocol {
    func editMenuInteraction(_ i: UIEditMenuInteraction, menuFor: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu?
    func editMenuInteraction(_ i: UIEditMenuInteraction, targetRectFor: UIEditMenuConfiguration) -> CGRect
    func editMenuInteraction(_ i: UIEditMenuInteraction, willDismissMenuFor: UIEditMenuConfiguration, animator: any UIEditMenuInteractionAnimating)
}
extension UIEditMenuInteractionDelegate {
    func editMenuInteraction(_ i: UIEditMenuInteraction, menuFor: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? { nil }
    func editMenuInteraction(_ i: UIEditMenuInteraction, targetRectFor: UIEditMenuConfiguration) -> CGRect { no() }
    func editMenuInteraction(_ i: UIEditMenuInteraction, willDismissMenuFor: UIEditMenuConfiguration, animator: any UIEditMenuInteractionAnimating) {}
}
protocol UITextInputTraits: NSObjectProtocol {}
@preconcurrency @MainActor class UITextPosition: NSObject {}
@preconcurrency @MainActor class UITextRange: NSObject { var start: UITextPosition { no() }; var end: UITextPosition { no() }; var isEmpty: Bool { no() } }
@preconcurrency @MainActor protocol UIKeyInput: UITextInputTraits { func insertText(_ s: String); func deleteBackward(); var hasText: Bool { get } }
@preconcurrency @MainActor protocol UITextInput: UIKeyInput { var selectedTextRange: UITextRange? { get set }; var markedTextRange: UITextRange? { get }; var beginningOfDocument: UITextPosition { get }; var endOfDocument: UITextPosition { get }; func caretRect(for: UITextPosition) -> CGRect; func text(in: UITextRange) -> String?; func replace(_ r: UITextRange, withText: String); func position(from: UITextPosition, offset: Int) -> UITextPosition?; func textRange(from: UITextPosition, to: UITextPosition) -> UITextRange?; func unmarkText() }
enum UIKeyboardType: Int { case `default`, asciiCapable, numbersAndPunctuation, URL, numberPad, phonePad, emailAddress, decimalPad, webSearch }
enum UIReturnKeyType: Int { case `default`, go, search, send, done, next, join, `continue` }
enum UITextAutocorrectionType: Int { case `default`, no, yes }
enum UITextSpellCheckingType: Int { case `default`, no, yes }
enum UITextAutocapitalizationType: Int { case none, words, sentences, allCharacters }
@preconcurrency @MainActor protocol UITextViewDelegate: UIScrollViewDelegate { func textViewDidChange(_ t: UITextView); func textViewDidBeginEditing(_ t: UITextView); func textViewDidEndEditing(_ t: UITextView); func textView(_ t: UITextView, shouldChangeTextIn: NSRange, replacementText: String) -> Bool; func textViewDidChangeSelection(_ t: UITextView); func textViewShouldBeginEditing(_ t: UITextView) -> Bool; func textViewShouldEndEditing(_ t: UITextView) -> Bool }
extension UITextViewDelegate { func textViewDidChange(_ t: UITextView) {}; func textViewDidBeginEditing(_ t: UITextView) {}; func textViewDidEndEditing(_ t: UITextView) {}; func textView(_ t: UITextView, shouldChangeTextIn: NSRange, replacementText: String) -> Bool { true }; func textViewDidChangeSelection(_ t: UITextView) {}; func textViewShouldBeginEditing(_ t: UITextView) -> Bool { true }; func textViewShouldEndEditing(_ t: UITextView) -> Bool { true } }
class NSTextContainer: NSObject { override init() {}; init(size: CGSize) {}; var lineFragmentPadding: CGFloat = 0, size = CGSize.zero, maximumNumberOfLines = 0, lineBreakMode = NSLineBreakMode.byWordWrapping, widthTracksTextView = true }
class NSTextStorage: NSMutableAttributedString, @unchecked Sendable {}
class UITextView: UIScrollView, UITextInput {
    var text: String!, attributedText: NSAttributedString!, font: UIFont?, textColor: UIColor?, textAlignment = NSTextAlignment.natural, isEditable = true, isSelectable = true, selectedRange = NSRange(), textContainerInset = UIEdgeInsets.zero, typingAttributes: [NSAttributedString.Key: Any] = [:], allowsEditingTextAttributes = false, writingToolsBehavior = UIWritingToolsBehavior.default
    init(frame: CGRect, textContainer: NSTextContainer?) { super.init(frame: frame) }
    override convenience init(frame: CGRect) { self.init(frame: frame, textContainer: nil) }
    required init?(coder: NSCoder) { super.init(coder: coder) }
    var layoutManager: NSLayoutManager { no() }
    var textContainer: NSTextContainer { no() }
    var textStorage: NSTextStorage { no() }
    var keyboardType = UIKeyboardType.default, returnKeyType = UIReturnKeyType.default, autocorrectionType = UITextAutocorrectionType.default, spellCheckingType = UITextSpellCheckingType.default, autocapitalizationType = UITextAutocapitalizationType.sentences, smartQuotesType = 0, smartDashesType = 0
    func scrollRangeToVisible(_ r: NSRange) {}
    var selectedTextRange: UITextRange?
    var markedTextRange: UITextRange? { nil }
    var beginningOfDocument: UITextPosition { no() }
    var endOfDocument: UITextPosition { no() }
    func caretRect(for: UITextPosition) -> CGRect { no() }
    func text(in: UITextRange) -> String? { nil }
    func replace(_ r: UITextRange, withText: String) {}
    func position(from: UITextPosition, offset: Int) -> UITextPosition? { nil }
    func textRange(from: UITextPosition, to: UITextPosition) -> UITextRange? { nil }
    func unmarkText() {}
    func insertText(_ s: String) {}
    func deleteBackward() {}
    var hasText: Bool { no() }
}
enum UIWritingToolsBehavior: Int { case none, `default`, complete, limited }
class UITextField: UIControl { var text: String?, placeholder: String?, font: UIFont?, textColor: UIColor?, textAlignment = NSTextAlignment.natural; func selectAll() {} }
class UITextChecker: NSObject { func rangeOfMisspelledWord(in: String, range: NSRange, startingAt: Int, wrap: Bool, language: String) -> NSRange { no() }; func guesses(forWordRange: NSRange, in: String, language: String) -> [String]? { nil }; class var availableLanguages: [String] { no() } }
@preconcurrency @MainActor class UITextInputMode: NSObject { class var activeInputModes: [UITextInputMode] { no() }; var primaryLanguage: String? { nil } }
class UIVisualEffect: NSObject {}
class UIBlurEffect: UIVisualEffect { enum Style: Int { case systemMaterial, systemThinMaterial, systemUltraThinMaterial, regular, prominent, light, dark, systemThickMaterial, systemChromeMaterial }; convenience init(style: Style) { self.init() } }
class UIGlassEffect: UIVisualEffect { enum Style { case regular, clear }; convenience init(style: Style) { self.init() }; var isInteractive = false, tintColor: UIColor? }
class UIVisualEffectView: UIView { init(effect: UIVisualEffect?) { super.init(frame: .zero) }; required init?(coder: NSCoder) { nil }; var contentView: UIView { no() }; var effect: UIVisualEffect? }
class UIActivityIndicatorView: UIView { enum Style { case medium, large }; convenience init(style: Style) { self.init(frame: .zero) }; func startAnimating() {}; func stopAnimating() {}; var hidesWhenStopped = true, color: UIColor! }

// MARK: Windows and what is shown over them

class UIWindow: UIView { var rootViewController: UIViewController?, windowScene: UIWindowScene?, windowLevel = 0.0; var isKeyWindow: Bool { no() }; func makeKeyAndVisible() {}; func makeKey() {}; convenience init(windowScene: UIWindowScene) { self.init(frame: .zero) }; var screen: UIScreen { no() }; func sendEvent(_ e: UIEvent) {} }
@preconcurrency @MainActor class UIScreen: NSObject, UICoordinateSpace { class var main: UIScreen { no() }; var bounds: CGRect { no() }; var scale: CGFloat { 0 }; var nativeScale: CGFloat { 0 }; var maximumFramesPerSecond: Int { 0 }; var brightness: CGFloat = 0; var traitCollection: UITraitCollection { no() } }
@preconcurrency @MainActor class UIScene: UIResponder { enum ActivationState: Int { case unattached = -1, foregroundActive, foregroundInactive, background }; var activationState: ActivationState { no() }; var session: UISceneSession { no() }; var title: String! }
@preconcurrency @MainActor class UISceneSession: NSObject { var persistentIdentifier: String { no() }; struct Role: RawRepresentable, Hashable, Sendable { let rawValue: String; nonisolated static let windowApplication = Role(rawValue: "a"), windowExternalDisplayNonInteractive = Role(rawValue: "b") }; var role: Role { no() }; var userInfo: [String: Any]? }
class UIWindowScene: UIScene { var windows: [UIWindow] { no() }; var keyWindow: UIWindow? { nil }; var screen: UIScreen { no() }; var coordinateSpace: any UICoordinateSpace { no() }; var interfaceOrientation: UIInterfaceOrientation { no() }; var effectiveGeometry: Int { 0 }; var statusBarManager: Int? { nil }; var traitCollection: UITraitCollection { no() } }
enum UIInterfaceOrientation: Int { case unknown, portrait, portraitUpsideDown, landscapeLeft, landscapeRight; var isLandscape: Bool { no() }; var isPortrait: Bool { no() } }
struct UIInterfaceOrientationMask: OptionSet, Sendable { let rawValue: UInt; static let all = Self(rawValue: 1), portrait = Self(rawValue: 2), landscape = Self(rawValue: 4) }
struct UIBackgroundTaskIdentifier: Hashable, Sendable { static let invalid = Self() }
class UIApplication: UIResponder {
    struct OpenExternalURLOptionsKey: Hashable { static let universalLinksOnly = Self() }
    struct LaunchOptionsKey: Hashable, Sendable { static let url = Self() }
    enum State: Int { case active, inactive, background }
    class var shared: UIApplication { no() }
    nonisolated static let didReceiveMemoryWarningNotification = Notification.Name("a"), didBecomeActiveNotification = Notification.Name("b"), willResignActiveNotification = Notification.Name("c"), didEnterBackgroundNotification = Notification.Name("d"), willEnterForegroundNotification = Notification.Name("e"), willTerminateNotification = Notification.Name("f"), userDidTakeScreenshotNotification = Notification.Name("g"), significantTimeChangeNotification = Notification.Name("h")
    nonisolated static let openSettingsURLString = ""
    var connectedScenes: Set<UIScene> { no() }
    var applicationState: State { no() }
    var isIdleTimerDisabled = false
    var applicationIconBadgeNumber = 0
    var supportsAlternateIcons: Bool { no() }
    var alternateIconName: String? { nil }
    var backgroundTimeRemaining: TimeInterval { 0 }
    var userInterfaceLayoutDirection: UIUserInterfaceLayoutDirection { no() }
    var isProtectedDataAvailable: Bool { no() }
    func setAlternateIconName(_ n: String?) async throws {}
    func setAlternateIconName(_ n: String?, completionHandler: ((Error?) -> Void)? = nil) {}
    func canOpenURL(_ u: URL) -> Bool { no() }
    func open(_ u: URL, options: [OpenExternalURLOptionsKey: Any] = [:], completionHandler: ((Bool) -> Void)? = nil) {}
    @discardableResult func open(_ u: URL, options: [OpenExternalURLOptionsKey: Any] = [:]) async -> Bool { no() }
    nonisolated func beginBackgroundTask(expirationHandler: (@MainActor @Sendable () -> Void)? = nil) -> UIBackgroundTaskIdentifier { no() }
    nonisolated func beginBackgroundTask(withName: String?, expirationHandler: (@MainActor @Sendable () -> Void)? = nil) -> UIBackgroundTaskIdentifier { no() }
    nonisolated func endBackgroundTask(_ t: UIBackgroundTaskIdentifier) {}
    func sendAction(_ a: Selector, to: Any?, from: Any?, for: UIEvent?) -> Bool { no() }
    func registerForRemoteNotifications() {}
    func beginReceivingRemoteControlEvents() {}
}
@preconcurrency @MainActor protocol UIApplicationDelegate: NSObjectProtocol {}
@preconcurrency @MainActor class UIDevice: NSObject { class var current: UIDevice { no() }; var userInterfaceIdiom: UIUserInterfaceIdiom { no() }; var name: String { no() }; var model: String { no() }; var systemName: String { no() }; var systemVersion: String { no() }; var identifierForVendor: UUID? { nil }; var orientation: Int { 0 }; enum BatteryState: Int { case unknown, unplugged, charging, full }; var batteryState: BatteryState { no() }; var batteryLevel: Float { 0 }; var isBatteryMonitoringEnabled = false; nonisolated static let batteryStateDidChangeNotification = Notification.Name("a"), batteryLevelDidChangeNotification = Notification.Name("b"), orientationDidChangeNotification = Notification.Name("c") }
enum UIModalPresentationStyle: Int, Sendable { case none = -1, automatic = -2, fullScreen = 0, pageSheet, formSheet, currentContext, custom, overFullScreen, overCurrentContext, popover }
enum UIModalTransitionStyle: Int { case coverVertical, flipHorizontal, crossDissolve, partialCurl }
@preconcurrency @MainActor class UIPresentationController: NSObject { var presentedViewController: UIViewController { no() }; var containerView: UIView? { nil }; weak var delegate: (any UIAdaptivePresentationControllerDelegate)? }
struct UIPopoverArrowDirection: OptionSet, Sendable { let rawValue: UInt; static let up = Self(rawValue: 1), down = Self(rawValue: 2), left = Self(rawValue: 4), right = Self(rawValue: 8), any = Self(rawValue: 15) }
class UIPopoverPresentationController: UIPresentationController { var sourceView: UIView?, sourceRect = CGRect.zero, sourceItem: AnyObject?, permittedArrowDirections = UIPopoverArrowDirection.any, passthroughViews: [UIView]?, backgroundColor: UIColor?; var canOverlapSourceViewRect = false }
class UISheetPresentationController: UIPresentationController { var prefersGrabberVisible = false }
@preconcurrency @MainActor protocol UIAdaptivePresentationControllerDelegate: NSObjectProtocol { func adaptivePresentationStyle(for: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle; func adaptivePresentationStyle(for: UIPresentationController) -> UIModalPresentationStyle; func presentationControllerDidDismiss(_ p: UIPresentationController) }
extension UIAdaptivePresentationControllerDelegate { func adaptivePresentationStyle(for: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle { no() }; func adaptivePresentationStyle(for: UIPresentationController) -> UIModalPresentationStyle { no() }; func presentationControllerDidDismiss(_ p: UIPresentationController) {} }
@preconcurrency @MainActor protocol UIPopoverPresentationControllerDelegate: UIAdaptivePresentationControllerDelegate {}
@preconcurrency @MainActor protocol UIContentContainer: NSObjectProtocol {}
@preconcurrency @MainActor protocol UIViewControllerTransitionCoordinatorContext: NSObjectProtocol { var isAnimated: Bool { get }; var initiallyInteractive: Bool { get }; var isInterruptible: Bool { get }; var isInteractive: Bool { get }; var isCancelled: Bool { get }; var transitionDuration: TimeInterval { get }; var percentComplete: CGFloat { get }; func viewController(forKey: UITransitionContextViewControllerKey) -> UIViewController?; var containerView: UIView { get } }
@preconcurrency @MainActor protocol UIViewControllerTransitionCoordinator: UIViewControllerTransitionCoordinatorContext { @discardableResult func animate(alongsideTransition: ((Any) -> Void)?, completion: ((Any) -> Void)?) -> Bool }
struct UITransitionContextViewControllerKey: Hashable, Sendable { let name: String; static let from = Self(name: "from"), to = Self(name: "to") }
class UIViewController: UIResponder { var transitionCoordinator: (any UIViewControllerTransitionCoordinator)? { nil };
    init(nibName: String?, bundle: Bundle?) { super.init() }
    required init?(coder: NSCoder) { super.init() }
    override convenience init() { self.init(nibName: nil, bundle: nil) }
    var view: UIView! = nil
    var viewIfLoaded: UIView? { nil }
    var isViewLoaded: Bool { no() }
    var title: String?
    var parent: UIViewController? { nil }
    var children: [UIViewController] { no() }
    var presentedViewController: UIViewController? { nil }
    var presentingViewController: UIViewController? { nil }
    var presentationController: UIPresentationController? { nil }
    var popoverPresentationController: UIPopoverPresentationController? { nil }
    var sheetPresentationController: UISheetPresentationController? { nil }
    var navigationController: UINavigationController? { nil }
    var navigationItem: UINavigationItem { no() }
    var modalPresentationStyle = UIModalPresentationStyle.automatic
    var modalTransitionStyle = UIModalTransitionStyle.coverVertical
    var isModalInPresentation = false
    var preferredContentSize = CGSize.zero
    var additionalSafeAreaInsets = UIEdgeInsets.zero
    var overrideUserInterfaceStyle = UIUserInterfaceStyle.unspecified
    var traitCollection: UITraitCollection { no() }
    var extensionContext: NSExtensionContext? { nil }
    var isBeingDismissed: Bool { no() }
    var isBeingPresented: Bool { no() }
    var preferredStatusBarStyle: Int { 0 }
    var prefersStatusBarHidden: Bool { no() }
    var prefersHomeIndicatorAutoHidden: Bool { no() }
    var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { no() }
    var supportedInterfaceOrientations: UIInterfaceOrientationMask { no() }
    func loadView() {}
    func viewDidLoad() {}
    func viewWillAppear(_ a: Bool) {}
    func viewDidAppear(_ a: Bool) {}
    func viewWillDisappear(_ a: Bool) {}
    func viewDidDisappear(_ a: Bool) {}
    func viewWillLayoutSubviews() {}
    func viewDidLayoutSubviews() {}
    func viewWillTransition(to: CGSize, with: any UIViewControllerTransitionCoordinator) {}
    func present(_ v: UIViewController, animated: Bool, completion: (() -> Void)? = nil) {}
    func dismiss(animated: Bool, completion: (() -> Void)? = nil) {}
    func addChild(_ v: UIViewController) {}
    func removeFromParent() {}
    func willMove(toParent: UIViewController?) {}
    func didMove(toParent: UIViewController?) {}
    func setNeedsStatusBarAppearanceUpdate() {}
}
class NSExtensionContext: NSObject { var inputItems: [Any] { no() }; func completeRequest(returningItems: [Any]?, completionHandler: ((Bool) -> Void)? = nil) {}; func cancelRequest(withError: Error) {}; func open(_ u: URL, completionHandler: ((Bool) -> Void)? = nil) {} }
class NSExtensionItem: NSObject { var attachments: [NSItemProvider]? }
@preconcurrency @MainActor class UINavigationItem: NSObject { var title: String?, rightBarButtonItem: UIBarButtonItem?, leftBarButtonItem: UIBarButtonItem? }
@preconcurrency @MainActor class UIBarButtonItem: NSObject { enum SystemItem: Int { case done, cancel, save, add }; convenience init(barButtonSystemItem: SystemItem, target: Any?, action: Selector?) { self.init() } }
@preconcurrency @MainActor protocol UINavigationControllerDelegate: NSObjectProtocol {}
@preconcurrency @MainActor class UINavigationBar: UIView {}
class UINavigationController: UIViewController { var interactiveContentPopGestureRecognizer: UIGestureRecognizer? { nil }; init(rootViewController: UIViewController) { super.init(nibName: nil, bundle: nil) }; required init?(coder: NSCoder) { nil }; var viewControllers: [UIViewController] = []; var interactivePopGestureRecognizer: UIGestureRecognizer? { nil }; func pushViewController(_ v: UIViewController, animated: Bool) {}; var isNavigationBarHidden = false; var navigationBar: UINavigationBar { no() }; weak var delegate: (any UINavigationControllerDelegate)?; var topViewController: UIViewController? { nil } }
@preconcurrency @MainActor protocol UIImagePickerControllerDelegate: NSObjectProtocol { func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo: [UIImagePickerController.InfoKey: Any]); func imagePickerControllerDidCancel(_ p: UIImagePickerController) }
class UIImagePickerController: UINavigationController { struct InfoKey: Hashable, Sendable { static let originalImage = Self(), editedImage = Self(), imageURL = Self() }; enum SourceType: Int { case photoLibrary, camera, savedPhotosAlbum }; convenience init() { self.init(rootViewController: UIViewController()) }; var sourceType = SourceType.camera; override weak var delegate: (any UINavigationControllerDelegate)? { get { nil } set {} }; class func isSourceTypeAvailable(_ s: SourceType) -> Bool { no() }; var allowsEditing = false }
class UIActivityViewController: UIViewController { struct ActivityType: Hashable, Sendable { static let print = Self() }; init(activityItems: [Any], applicationActivities: [Any]?) { super.init(nibName: nil, bundle: nil) }; required init?(coder: NSCoder) { nil }; var excludedActivityTypes: [ActivityType]?; var completionWithItemsHandler: ((ActivityType?, Bool, [Any]?, Error?) -> Void)? }
class UIDocumentPickerViewController: UIViewController {}
class UIDeferredMenuElement: UIMenuElement, @unchecked Sendable {}
class UIAlertAction: NSObject { var title: String? { nil } }
class UIAlertController: UIViewController { var textFields: [UITextField]? { nil }; var actions: [UIAlertAction] { no() }; var message: String? }
@preconcurrency @MainActor protocol UIColorPickerViewControllerDelegate: NSObjectProtocol { func colorPickerViewController(_ v: UIColorPickerViewController, didSelect: UIColor, continuously: Bool); func colorPickerViewControllerDidFinish(_ v: UIColorPickerViewController) }
class UIColorPickerViewController: UIViewController { var selectedColor = UIColor.black, supportsAlpha = true; weak var delegate: (any UIColorPickerViewControllerDelegate)? }
class UIPrintFormatter: NSObject {}
class UISimpleTextPrintFormatter: UIPrintFormatter { init(attributedText: NSAttributedString) {}; init(text: String) {}; var perPageContentInsets = UIEdgeInsets.zero }
@preconcurrency @MainActor class UIPrintPageRenderer: NSObject { func setValue(_ v: Any?, forKey: String) {}; var paperRect: CGRect { no() }; var printableRect: CGRect { no() }; var numberOfPages: Int { 0 }; func addPrintFormatter(_ f: UIPrintFormatter, startingAtPageAt: Int) {}; func drawPage(at: Int, in: CGRect) {}; func prepare(forDrawingPages: NSRange) {} }

// MARK: The clipboard, dropping, tapping feedback

class UIPasteboard: NSObject, @unchecked Sendable {
    class var general: UIPasteboard { no() }
    static let changedNotification = Notification.Name("a")
    var changeCount: Int { 0 }
    var string: String?
    var strings: [String]?
    var image: UIImage?
    var images: [UIImage]?
    var url: URL?
    var items: [[String: Any]] = []
    var itemProviders: [NSItemProvider] = []
    var hasStrings: Bool { no() }
    var hasImages: Bool { no() }
    var hasURLs: Bool { no() }
    var numberOfItems: Int { 0 }
    struct OptionsKey: Hashable { static let localOnly = Self(), expirationDate = Self() }
    func setItems(_ i: [[String: Any]], options: [OptionsKey: Any] = [:]) {}
    func setItemProviders(_ i: [NSItemProvider], localOnly: Bool, expirationDate: Date?) {}
    func addItems(_ i: [[String: Any]]) {}
    func data(forPasteboardType: String) -> Data? { nil }
    func setData(_ d: Data, forPasteboardType: String) {}
    func contains(pasteboardTypes: [String]) -> Bool { no() }
}
@preconcurrency @MainActor protocol UIDropSession: NSObjectProtocol { func location(in: UIView) -> CGPoint; var items: [UIDragItem] { get }; func hasItemsConforming(toTypeIdentifiers: [String]) -> Bool; func canLoadObjects(ofClass: AnyClass) -> Bool; var localDragSession: AnyObject? { get } }
@preconcurrency @MainActor class UIDragItem: NSObject { init(itemProvider: NSItemProvider) {}; var itemProvider: NSItemProvider { no() }; var localObject: Any? }
enum UIDropOperation: UInt { case cancel, forbidden, copy, move }
@preconcurrency @MainActor class UIDropProposal: NSObject { init(operation: UIDropOperation) {}; var operation: UIDropOperation { no() } }
@preconcurrency @MainActor class UIDropInteraction: NSObject, UIInteraction { init(delegate: any UIDropInteractionDelegate) {} }
@preconcurrency @MainActor protocol UIDropInteractionDelegate: NSObjectProtocol { func dropInteraction(_ i: UIDropInteraction, canHandle: any UIDropSession) -> Bool; func dropInteraction(_ i: UIDropInteraction, sessionDidUpdate: any UIDropSession) -> UIDropProposal; func dropInteraction(_ i: UIDropInteraction, performDrop: any UIDropSession) }
@preconcurrency @MainActor class UIFeedbackGenerator: NSObject { func prepare() {}; convenience init(view: UIView) { self.init() } }
class UIImpactFeedbackGenerator: UIFeedbackGenerator { enum FeedbackStyle: Int { case light, medium, heavy, soft, rigid }; convenience init(style: FeedbackStyle) { self.init() }; convenience init(style: FeedbackStyle, view: UIView) { self.init() }; func impactOccurred() {}; func impactOccurred(intensity: CGFloat) {}; func impactOccurred(at: CGPoint) {}; func impactOccurred(intensity: CGFloat, at: CGPoint) {} }
class UISelectionFeedbackGenerator: UIFeedbackGenerator { func selectionChanged() {}; func selectionChanged(at: CGPoint) {} }
class UINotificationFeedbackGenerator: UIFeedbackGenerator { enum FeedbackType: Int { case success, warning, error }; func notificationOccurred(_ t: FeedbackType) {} }
class UICanvasFeedbackGenerator: UIFeedbackGenerator { func alignmentOccurred(at: CGPoint) {}; func pathCompleted(at: CGPoint) {} }
enum UIPencilPreferredAction: Int { case ignore, switchEraser, switchPrevious, showColorPalette, showInkAttributes, showContextualPalette, runSystemShortcut }
@preconcurrency @MainActor class UIPencilInteraction: NSObject, UIInteraction {
    struct HoverPose { var location: CGPoint { no() }; var zOffset: CGFloat { 0 }; var azimuthAngle: CGFloat { 0 }; var altitudeAngle: CGFloat { 0 }; var rollAngle: CGFloat { 0 } }
    struct Tap { var timestamp: TimeInterval { 0 }; var hoverPose: HoverPose? { nil } }
    struct Squeeze { var timestamp: TimeInterval { 0 }; var phase: Phase { no() }; var hoverPose: HoverPose? { nil } }
    enum Phase { case began, changed, ended, cancelled }
    convenience init(delegate: any UIPencilInteractionDelegate) { self.init() }
    weak var delegate: (any UIPencilInteractionDelegate)?
    var isEnabled = true
    class var preferredTapAction: UIPencilPreferredAction { no() }
    class var preferredSqueezeAction: UIPencilPreferredAction { no() }
    class var prefersPencilOnlyDrawing: Bool { no() }
    class var prefersHoverToolPreview: Bool { no() }
}
@preconcurrency @MainActor protocol UIPencilInteractionDelegate: NSObjectProtocol { func pencilInteraction(_ i: UIPencilInteraction, didReceiveTap: UIPencilInteraction.Tap); func pencilInteraction(_ i: UIPencilInteraction, didReceiveSqueeze: UIPencilInteraction.Squeeze) }
enum UIAccessibility { struct Notification { static let announcement = Self(), layoutChanged = Self(), screenChanged = Self() }; @MainActor static func post(notification: Notification, argument: Any?) {}; @MainActor static func convertToScreenCoordinates(_ r: CGRect, in v: UIView) -> CGRect { r }; @MainActor static var isVoiceOverRunning: Bool { no() }; @MainActor static var isReduceMotionEnabled: Bool { no() }; @MainActor static var isReduceTransparencyEnabled: Bool { no() }; @MainActor static var isDarkerSystemColorsEnabled: Bool { no() }; static let voiceOverStatusDidChangeNotification = Foundation.Notification.Name("") }
struct UIAccessibilityTraits: OptionSet, Sendable { let rawValue: UInt64; static let button = Self(rawValue: 1), image = Self(rawValue: 2), staticText = Self(rawValue: 4), selected = Self(rawValue: 8), notEnabled = Self(rawValue: 16), adjustable = Self(rawValue: 32), header = Self(rawValue: 64), allowsDirectInteraction = Self(rawValue: 128), none = Self([]) }
@preconcurrency @MainActor class UIAccessibilityCustomAction: NSObject { var name = "", actionHandler: ((UIAccessibilityCustomAction) -> Bool)?; init(name: String, actionHandler: ((UIAccessibilityCustomAction) -> Bool)?) {}; init(name: String, image: UIImage?, actionHandler: @escaping (UIAccessibilityCustomAction) -> Bool) {} }
class UIAccessibilityElement: UIResponder { init(accessibilityContainer: Any) {}; var accessibilityFrameInContainerSpace = CGRect.zero }

// MARK: Lists

@preconcurrency @MainActor protocol UICollectionViewDelegate: UIScrollViewDelegate { func collectionView(_ c: UICollectionView, didSelectItemAt: IndexPath); func collectionView(_ c: UICollectionView, willDisplay: UICollectionViewCell, forItemAt: IndexPath); func collectionView(_ c: UICollectionView, didEndDisplaying: UICollectionViewCell, forItemAt: IndexPath) }
extension UICollectionViewDelegate { func collectionView(_ c: UICollectionView, didSelectItemAt: IndexPath) {}; func collectionView(_ c: UICollectionView, willDisplay: UICollectionViewCell, forItemAt: IndexPath) {}; func collectionView(_ c: UICollectionView, didEndDisplaying: UICollectionViewCell, forItemAt: IndexPath) {} }
class UICollectionReusableView: UIView { func prepareForReuse() {} }
class UICollectionViewCell: UICollectionReusableView { var backgroundConfiguration: UIBackgroundConfiguration?; var contentView: UIView { no() }; var contentConfiguration: (any UIContentConfiguration)?; var isSelected = false }
protocol UIContentConfiguration {}
class UICollectionViewLayoutAttributes: NSObject { var frame = CGRect.zero, center = CGPoint.zero, size = CGSize.zero, alpha: CGFloat = 1, transform = CGAffineTransform.identity, zIndex = 0; var indexPath: IndexPath { no() } }
@preconcurrency @MainActor class UICollectionViewLayout: NSObject { func invalidateLayout() {}; func prepare() {}; var collectionView: UICollectionView? { nil }; func layoutAttributesForElements(in: CGRect) -> [UICollectionViewLayoutAttributes]? { nil }; func layoutAttributesForItem(at: IndexPath) -> UICollectionViewLayoutAttributes? { nil }; func shouldInvalidateLayout(forBoundsChange: CGRect) -> Bool { no() }; func targetContentOffset(forProposedContentOffset: CGPoint, withScrollingVelocity: CGPoint) -> CGPoint { no() }; func targetContentOffset(forProposedContentOffset: CGPoint) -> CGPoint { no() } }
class UICollectionViewFlowLayout: UICollectionViewLayout { func layoutAttributesForInteractivelyMovingItem(at: IndexPath, withTargetPosition: CGPoint) -> UICollectionViewLayoutAttributes { no() }; var itemSize = CGSize.zero, minimumLineSpacing: CGFloat = 0, minimumInteritemSpacing: CGFloat = 0, sectionInset = UIEdgeInsets.zero, scrollDirection = UICollectionView.ScrollDirection.vertical }
class UICollectionView: UIScrollView { func numberOfItems(inSection: Int) -> Int { 0 }; func deselectItem(at: IndexPath, animated: Bool) {}; enum ScrollDirection: Int { case vertical, horizontal }; struct ScrollPosition: OptionSet { let rawValue: UInt; static let centeredVertically = Self(rawValue: 1), centeredHorizontally = Self(rawValue: 2), top = Self(rawValue: 4), left = Self(rawValue: 8), bottom = Self(rawValue: 16) }; struct CellRegistration<Cell, Item> { init(handler: @escaping @MainActor (Cell, IndexPath, Item) -> Void) {} }; init(frame: CGRect, collectionViewLayout: UICollectionViewLayout) { super.init(frame: frame) }; required init?(coder: NSCoder) { nil }; var collectionViewLayout: UICollectionViewLayout { get { no() } set {} }; func dequeueConfiguredReusableCell<C, I>(using: CellRegistration<C, I>, for: IndexPath, item: I?) -> C { no() }; var indexPathsForVisibleItems: [IndexPath] { no() }; func cellForItem(at: IndexPath) -> UICollectionViewCell? { nil }; func scrollToItem(at: IndexPath, at position: ScrollPosition, animated: Bool) {}; var allowsSelection = true, dataSource: AnyObject?; func indexPathForItem(at: CGPoint) -> IndexPath? { nil }; func reloadData() {}; func layoutAttributesForItem(at: IndexPath) -> UICollectionViewLayoutAttributes? { nil }; func beginInteractiveMovementForItem(at: IndexPath) -> Bool { no() }; func updateInteractiveMovementTargetPosition(_ p: CGPoint) {}; func endInteractiveMovement() {}; func cancelInteractiveMovement() {}; var visibleCells: [UICollectionViewCell] { no() } }
struct NSDiffableDataSourceTransaction<S: Hashable, I: Hashable> { var finalSnapshot: NSDiffableDataSourceSnapshot<S, I> { no() } }
struct NSDiffableDataSourceSnapshot<S: Hashable, I: Hashable> { init() {}; mutating func appendSections(_ s: [S]) {}; mutating func appendItems(_ i: [I], toSection: S? = nil) {}; mutating func reconfigureItems(_ i: [I]) {}; mutating func reloadItems(_ i: [I]) {}; var itemIdentifiers: [I] { no() }; var numberOfItems: Int { 0 } }
@preconcurrency @MainActor class UICollectionViewDiffableDataSource<S: Hashable, I: Hashable>: NSObject { init(collectionView: UICollectionView, cellProvider: @escaping (UICollectionView, IndexPath, I) -> UICollectionViewCell?) {}; func apply(_ s: NSDiffableDataSourceSnapshot<S, I>, animatingDifferences: Bool = true, completion: (() -> Void)? = nil) {}; func snapshot() -> NSDiffableDataSourceSnapshot<S, I> { no() }; func itemIdentifier(for: IndexPath) -> I? { nil }; func indexPath(for: I) -> IndexPath? { nil }; struct ReorderingHandlers { var canReorderItem: ((I) -> Bool)?, didReorder: ((NSDiffableDataSourceTransaction<S, I>) -> Void)? }; var reorderingHandlers = ReorderingHandlers() }
extension IndexPath { init(item: Int, section: Int) { fatalError() }; init(row: Int, section: Int) { fatalError() }; var item: Int { 0 }; var row: Int { 0 }; var section: Int { 0 } }

@preconcurrency @MainActor class UIScrollEdgeEffect: NSObject { var isHidden = false }
struct UIBackgroundConfiguration: Hashable { static func clear() -> Self { no() }; static func listCell() -> Self { no() }; var backgroundColor: UIColor? { get { nil } set {} }; var cornerRadius: CGFloat { get { 0 } set {} } }
enum UIUserInterfaceActiveAppearance: Int { case unspecified = -1, inactive, active }
extension UIColorPickerViewControllerDelegate { func colorPickerViewController(_ v: UIColorPickerViewController, didSelect: UIColor, continuously: Bool) {}; func colorPickerViewControllerDidFinish(_ v: UIColorPickerViewController) {} }
extension UIScene { nonisolated static let didEnterBackgroundNotification = Notification.Name("scene.b"), didDisconnectNotification = Notification.Name("scene.d"), didActivateNotification = Notification.Name("scene.a"), willDeactivateNotification = Notification.Name("scene.w"), willEnterForegroundNotification = Notification.Name("scene.f") }
