// What only the small Mac program uses, which opens the app's pages and looks at them.
@preconcurrency @MainActor class UISegmentedControl: UIControl { var selectedSegmentIndex = 0; var numberOfSegments: Int { 0 }; func titleForSegment(at: Int) -> String? { nil } }
@preconcurrency @MainActor class UISlider: UIControl { var value: Float = 0, minimumValue: Float = 0, maximumValue: Float = 1; func setValue(_ v: Float, animated: Bool) {} }
@preconcurrency @MainActor class UIRefreshControl: UIControl { func beginRefreshing() {}; func endRefreshing() {}; var isRefreshing: Bool { no() } }
extension UIViewController { var traitOverrides: UITraitOverrides { get { no() } set {} } }
extension UIScrollView { var refreshControl: UIRefreshControl? { get { nil } set {} } }
extension UINavigationController { @discardableResult func popViewController(animated: Bool) -> UIViewController? { nil } }
extension UITextField { func insertText(_ t: String) {} }
extension UICollectionView { var numberOfSections: Int { 0 }; var allowsFocus: Bool { get { no() } set {} } }
extension CALayer { var backgroundFilters: [Any]? { get { nil } set {} } }
func NSSelectorFromString(_ s: String) -> Selector { no() }
protocol _Speaks {}
extension NSObject: _Speaks {}
extension _Speaks { var accessibilityElements: [Any]? { get { nil } nonmutating set {} }; func accessibilityActivate() -> Bool { false }; static func instancesRespond(to: Selector!) -> Bool { false }; func accessibilityIncrement() {}; func accessibilityDecrement() {}; func method(for: Selector!) -> OpaquePointer! { nil }; func accessibilityElementCount() -> Int { 0 }; func accessibilityElement(at: Int) -> Any? { nil }; func responds(to: Selector!) -> Bool { false } }
extension UIView { @discardableResult func perform(_ s: Selector!, with object: Any!) -> Unmanaged<AnyObject>! { nil } }
extension UIApplication { func perform(_ s: Selector!) -> Unmanaged<AnyObject>? { nil }; func sendEvent(_ e: UIEvent) {} }
extension UndoManager { @discardableResult func perform(_ s: Selector!) -> Unmanaged<AnyObject>! { nil } }
func clock_gettime_nsec_np(_ c: Int32) -> UInt64 { 0 }
let CLOCK_UPTIME_RAW: Int32 = 8
func mach_absolute_time() -> UInt64 { 0 }
func CFGetTypeID(_ t: AnyObject) -> UInt { 0 }
extension CGImage { static var typeID: UInt { 0 } }
class IOSurfaceRef {}
func IOSurfaceGetTypeID() -> UInt { 0 }
func IOSurfaceGetWidth(_ s: IOSurfaceRef) -> Int { 0 }
func IOSurfaceGetHeight(_ s: IOSurfaceRef) -> Int { 0 }
class NSException: NSObject, Error, @unchecked Sendable { var name: NSExceptionName { no() }; var reason: String? { nil }; var callStackSymbols: [String] { [] }; var userInfo: [AnyHashable: Any]? { nil } }
func NSSetUncaughtExceptionHandler(_ h: ((NSException) -> Void)?) {}
func UIApplicationMain(_ c: Int32, _ v: UnsafeMutablePointer<UnsafeMutablePointer<Int8>?>, _ p: String?, _ d: String?) -> Int32 { 0 }
extension ProcessInfo { struct ActivityOptions: OptionSet { let rawValue: UInt64; static let userInitiated = Self(rawValue: 1), latencyCritical = Self(rawValue: 2), background = Self(rawValue: 4) }; func beginActivity(options: ActivityOptions, reason: String) -> any NSObjectProtocol { no() }; func endActivity(_ a: any NSObjectProtocol) {} }
protocol UIFocusEnvironment: NSObjectProtocol {}
extension UIView: UIFocusEnvironment {}
@preconcurrency @MainActor class UIFocusSystem: NSObject { static func focusSystem(for: any UIFocusEnvironment) -> UIFocusSystem? { nil }; var focusedItem: AnyObject? { nil }; func requestFocusUpdate(to: any UIFocusEnvironment) {}; func updateFocusIfNeeded() {} }
struct NSExceptionName: RawRepresentable, Hashable { var rawValue: String }
