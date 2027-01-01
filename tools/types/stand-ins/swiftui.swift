// MARK: SwiftUI, what everything is made of

@MainActor @preconcurrency protocol View { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency var body: Self.Body { get } }
extension Never: View { var body: Never { fatalError() } }
extension Optional: View where Wrapped: View { var body: Never { fatalError() } }
protocol _Plain: View where Body == Never {}
extension _Plain { var body: Never { fatalError() } }
struct EmptyView: _Plain { nonisolated init() {} }
struct AnyView: _Plain { init<V: View>(_ v: V) {} }
struct TupleView<T>: _Plain { init(_ t: T) {} }
struct _ConditionalContent<A, B> {}
extension _ConditionalContent: View where A: View, B: View { var body: Never { fatalError() } }
@resultBuilder struct ViewBuilder {
    static func buildExpression<C: View>(_ c: C) -> C { c }
    static func buildBlock() -> EmptyView { no() }
    static func buildBlock<C: View>(_ c: C) -> C { c }
    static func buildBlock<each C: View>(_ c: repeat each C) -> TupleView<(repeat each C)> { no() }
    static func buildIf<C: View>(_ c: C?) -> C? { c }
    static func buildEither<A: View, B: View>(first: A) -> _ConditionalContent<A, B> { no() }
    static func buildEither<A: View, B: View>(second: B) -> _ConditionalContent<A, B> { no() }
    static func buildLimitedAvailability<C: View>(_ c: C) -> AnyView { no() }
}
@MainActor @preconcurrency protocol ViewModifier { associatedtype Body: View; typealias Content = _ViewModifier_Content<Self>; @ViewBuilder @MainActor @preconcurrency func body(content: Self.Content) -> Self.Body }
struct _ViewModifier_Content<M>: _Plain {}
struct ModifiedContent<C, M> { init(content: C, modifier: M) {} }
extension ModifiedContent: View where C: View, M: ViewModifier { var body: Never { fatalError() } }
struct _Changed: _Plain {}

// MARK: Values that are kept

protocol DynamicProperty { mutating func update() }
extension DynamicProperty { mutating func update() {} }
@propertyWrapper struct State<V>: DynamicProperty { init(wrappedValue: V) {}; init(initialValue: V) {}; var wrappedValue: V { get { no() } nonmutating set {} }; var projectedValue: Binding<V> { no() } }
extension State where V: ExpressibleByNilLiteral { init() {} }
@propertyWrapper @dynamicMemberLookup struct Binding<V>: DynamicProperty { init(get: @escaping @isolated(any) @Sendable () -> V, set: @escaping @isolated(any) @Sendable (V) -> Void) {}; init(get: @escaping @isolated(any) @Sendable () -> V, set: @escaping @isolated(any) @Sendable (V, Transaction) -> Void) {}; init(projectedValue: Binding<V>) {}; init?(_ b: Binding<V?>) {}; static func constant(_ v: V) -> Binding<V> { no() }; var wrappedValue: V { get { no() } nonmutating set {} }; var projectedValue: Binding<V> { no() }; subscript<S>(dynamicMember k: WritableKeyPath<V, S>) -> Binding<S> { no() }; var transaction: Transaction { get { no() } set {} }; func animation(_ a: Animation? = .default) -> Binding<V> { no() } }
extension Binding { init<W>(_ b: Binding<W>) where V == W? {} }
extension Binding: Sendable where V: Sendable {}
extension Binding: Identifiable where V: Identifiable { var id: V.ID { no() } }
extension Binding: Sequence where V: MutableCollection { typealias Element = Binding<V.Element>; typealias Iterator = IndexingIterator<Self> }
extension Binding: Collection where V: MutableCollection { typealias Index = V.Index; var startIndex: V.Index { no() }; var endIndex: V.Index { no() }; func index(after i: V.Index) -> V.Index { no() }; subscript(i: V.Index) -> Binding<V.Element> { no() } }
extension Binding: BidirectionalCollection where V: BidirectionalCollection, V: MutableCollection { func index(before i: V.Index) -> V.Index { no() } }
extension Binding: RandomAccessCollection where V: RandomAccessCollection, V: MutableCollection {}
@propertyWrapper @dynamicMemberLookup struct Bindable<V: AnyObject> { init(wrappedValue: V) {}; init(_ v: V) {}; var wrappedValue: V { get { no() } set {} }; var projectedValue: Bindable<V> { no() }; subscript<S>(dynamicMember k: ReferenceWritableKeyPath<V, S>) -> Binding<S> { no() } }
@propertyWrapper struct Environment<V>: DynamicProperty { init(_ k: KeyPath<EnvironmentValues, V>) {}; var wrappedValue: V { no() } }
extension Environment { init(_ t: V.Type) where V: AnyObject, V: Observable {}; init<T: AnyObject & Observable>(_ t: T.Type) where V == T? {} }
@propertyWrapper struct AppStorage<V>: DynamicProperty { var wrappedValue: V { get { no() } nonmutating set {} }; var projectedValue: Binding<V> { no() } }
extension AppStorage {
    init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) where V == Bool {}
    init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) where V == Int {}
    init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) where V == Double {}
    init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) where V == String {}
    init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) where V == Data {}
    init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) where V == URL {}
    init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) where V: RawRepresentable, V.RawValue == Int {}
    init(wrappedValue: V, _ key: String, store: UserDefaults? = nil) where V: RawRepresentable, V.RawValue == String {}
}
extension AppStorage where V: ExpressibleByNilLiteral { init(_ key: String, store: UserDefaults? = nil) {} }
@propertyWrapper struct FocusState<V: Hashable>: DynamicProperty { @propertyWrapper struct Binding { var wrappedValue: V { get { no() } nonmutating set {} }; var projectedValue: FocusState<V>.Binding { no() } }; init() where V == Bool {}; init<T>() where V == T?, T: Hashable {}; var wrappedValue: V { get { no() } nonmutating set {} }; var projectedValue: FocusState<V>.Binding { no() } }
@propertyWrapper struct GestureState<V>: DynamicProperty { init(wrappedValue: V) {}; init(initialValue: V) {}; init(wrappedValue: V, resetTransaction: Transaction) {}; var wrappedValue: V { no() }; var projectedValue: GestureState<V> { no() } }
extension GestureState where V: ExpressibleByNilLiteral { init() {} }
@propertyWrapper struct Namespace: DynamicProperty { struct ID: Hashable {}; init() {}; var wrappedValue: ID { no() } }
@propertyWrapper struct ScaledMetric<V: BinaryFloatingPoint>: DynamicProperty { init(wrappedValue: V, relativeTo: Font.TextStyle = .body) {}; var wrappedValue: V { no() } }
protocol EnvironmentKey { associatedtype Value; static var defaultValue: Value { get } }
protocol PreferenceKey { associatedtype Value; static var defaultValue: Value { get }; static func reduce(value: inout Value, nextValue: () -> Value) }
protocol ContainerValueKey { associatedtype Value; static var defaultValue: Value { get } }
struct ContainerValues { subscript<K: ContainerValueKey>(k: K.Type) -> K.Value { get { no() } set {} } }
struct EnvironmentValues {
    subscript<K: EnvironmentKey>(k: K.Type) -> K.Value { get { no() } set {} }
    subscript<T: AnyObject & Observable>(k: T.Type) -> T? { get { no() } set {} }
    var colorScheme: ColorScheme { get { no() } set {} }
    var layoutDirection: LayoutDirection { get { no() } set {} }
    var horizontalSizeClass: UserInterfaceSizeClass? { get { no() } set {} }
    var verticalSizeClass: UserInterfaceSizeClass? { get { no() } set {} }
    var dynamicTypeSize: DynamicTypeSize { get { no() } set {} }
    var locale: Locale { get { no() } set {} }
    var calendar: Calendar { get { no() } set {} }
    var scenePhase: ScenePhase { get { no() } set {} }
    var displayScale: CGFloat { get { no() } set {} }
    var isEnabled: Bool { get { no() } set {} }
    var isSearching: Bool { no() }
    var font: Font? { get { no() } set {} }
    var dismiss: DismissAction { no() }
    var dismissSearch: DismissAction { no() }
    var openURL: OpenURLAction { get { no() } set {} }
    var openWindow: DismissAction { no() }
    var requestReview: DismissAction { no() }
    var accessibilityReduceMotion: Bool { no() }
    var accessibilityReduceTransparency: Bool { no() }
    var accessibilityVoiceOverEnabled: Bool { no() }
    var accessibilityDifferentiateWithoutColor: Bool { no() }
    var supportsMultipleWindows: Bool { no() }
    var webAuthenticationSession: WebAuthenticationSession { no() }
    var refresh: DismissAction? { nil }
    var editMode: Binding<EditMode>? { get { nil } set {} }
    var undoManager: UndoManager? { nil }
    var backgroundStyle: AnyShapeStyle? { get { nil } set {} }
    var isFocused: Bool { no() }
    var controlSize: ControlSize { get { no() } set {} }
    var multilineTextAlignment: TextAlignment { get { no() } set {} }
    var lineLimit: Int? { get { no() } set {} }
    var presentationMode: Binding<Int> { no() }
    var headerProminence: Prominence { get { no() } set {} }
}
enum Prominence { case standard, increased }
enum EditMode { case active, inactive, transient; var isEditing: Bool { no() } }
@preconcurrency @MainActor struct DismissAction { func callAsFunction() {} }
@preconcurrency @MainActor struct OpenURLAction { init(handler: @escaping (URL) -> Result) {}; struct Result { static let handled = Self(), discarded = Self(), systemAction = Self(); static func systemAction(_ u: URL) -> Self { no() } }; func callAsFunction(_ u: URL) {}; func callAsFunction(_ u: URL, completion: @escaping (Bool) -> Void) {} }
enum ColorScheme: CaseIterable, Sendable { case light, dark }
enum LayoutDirection: Hashable, CaseIterable, Sendable { case leftToRight, rightToLeft }
enum UserInterfaceSizeClass: Sendable { case compact, regular }
enum DynamicTypeSize: Hashable, Comparable, CaseIterable, Sendable { case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5; var isAccessibilitySize: Bool { no() } }
enum ScenePhase: Comparable, Sendable { case background, inactive, active }
enum ControlSize: CaseIterable { case mini, small, regular, large, extraLarge }

// MARK: Motion

struct UnitPoint: Hashable, Sendable { init() {}; init(x: CGFloat, y: CGFloat) {}; var x: CGFloat { get { no() } set {} }; var y: CGFloat { get { no() } set {} }; static let zero = Self(), center = Self(), leading = Self(), trailing = Self(), top = Self(), bottom = Self(), topLeading = Self(), topTrailing = Self(), bottomLeading = Self(), bottomTrailing = Self() }
struct UnitCurve: Hashable, Sendable { static let easeOut = Self(), easeIn = Self(), easeInOut = Self(), linear = Self(); static func bezier(startControlPoint: UnitPoint, endControlPoint: UnitPoint) -> Self { no() }; func value(at: Double) -> Double { 0 }; func velocity(at: Double) -> Double { 0 } }
struct Spring: Hashable, Sendable { init(duration: TimeInterval = 0.5, bounce: Double = 0) {}; init(response: Double, dampingRatio: Double) {}; init(mass: Double = 1, stiffness: Double, damping: Double, allowOverDamping: Bool = false) {}; static let smooth = Self(), snappy = Self(), bouncy = Self(); static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Self { no() }; static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Self { no() }; var duration: TimeInterval { 0 }; var settlingDuration: TimeInterval { 0 }; func value<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V { no() }; func velocity<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V { no() } }
protocol CustomAnimation: Hashable, Sendable { func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V?; func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V?; func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool }
extension CustomAnimation { func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? { nil }; func shouldMerge<V: VectorArithmetic>(previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>) -> Bool { false } }
protocol AnimationStateKey { associatedtype Value; static var defaultValue: Value { get } }
struct AnimationState<V: VectorArithmetic> { subscript<K: AnimationStateKey>(k: K.Type) -> K.Value { get { no() } set {} } }
struct AnimationContext<V: VectorArithmetic> { var state: AnimationState<V> { get { no() } set {} }; var isLogicallyComplete: Bool { get { no() } set {} }; var environment: EnvironmentValues { no() } }
struct Animation: Hashable, Sendable { var base: any CustomAnimation { no() };
    init() {}
    init<A: CustomAnimation>(_ a: A) {}
    static let `default` = Self(), linear = Self(), easeIn = Self(), easeOut = Self(), easeInOut = Self(), spring = Self(), smooth = Self(), snappy = Self(), bouncy = Self(), interactiveSpring = Self()
    static func linear(duration: TimeInterval) -> Self { no() }
    static func easeIn(duration: TimeInterval) -> Self { no() }
    static func easeOut(duration: TimeInterval) -> Self { no() }
    static func easeInOut(duration: TimeInterval) -> Self { no() }
    static func timingCurve(_ a: Double, _ b: Double, _ c: Double, _ d: Double, duration: TimeInterval = 0.35) -> Self { no() }
    static func timingCurve(_ c: UnitCurve, duration: TimeInterval) -> Self { no() }
    static func spring(duration: TimeInterval = 0.5, bounce: Double = 0, blendDuration: Double = 0) -> Self { no() }
    static func spring(response: Double = 0.5, dampingFraction: Double = 0.8, blendDuration: TimeInterval = 0) -> Self { no() }
    static func spring(_ s: Spring, blendDuration: TimeInterval = 0) -> Self { no() }
    static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Self { no() }
    static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Self { no() }
    static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Self { no() }
    static func interactiveSpring(duration: TimeInterval = 0.15, extraBounce: Double = 0, blendDuration: TimeInterval = 0.25) -> Self { no() }
    static func interactiveSpring(response: Double = 0.15, dampingFraction: Double = 0.86, blendDuration: TimeInterval = 0.25) -> Self { no() }
    static func interpolatingSpring(mass: Double = 1, stiffness: Double, damping: Double, initialVelocity: Double = 0) -> Self { no() }
    static func interpolatingSpring(duration: TimeInterval = 0.5, bounce: Double = 0, initialVelocity: Double = 0) -> Self { no() }
    static func interpolatingSpring(_ s: Spring, initialVelocity: Double = 0) -> Self { no() }
    func delay(_ d: TimeInterval) -> Self { no() }
    func speed(_ s: Double) -> Self { no() }
    func repeatCount(_ n: Int, autoreverses: Bool = true) -> Self { no() }
    func repeatForever(autoreverses: Bool = true) -> Self { no() }
    func logicallyComplete(after: TimeInterval) -> Self { no() }
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? { nil }
    func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? { nil }
}
struct AnimationCompletionCriteria: Hashable, Sendable { static let logicallyComplete = Self(), removed = Self() }
struct Transaction { init() {}; init(animation: Animation?) {}; var animation: Animation? { get { nil } set {} }; var disablesAnimations: Bool { get { no() } set {} }; var isContinuous: Bool { get { no() } set {} }; mutating func addAnimationCompletion(criteria: AnimationCompletionCriteria = .logicallyComplete, _ b: @escaping () -> Void) {}; var tracksVelocity: Bool { get { no() } set {} } }
@discardableResult func withAnimation<R>(_ a: Animation? = .default, _ b: () throws -> R) rethrows -> R { no() }
@discardableResult func withAnimation<R>(_ a: Animation? = .default, completionCriteria: AnimationCompletionCriteria = .logicallyComplete, _ b: () throws -> R, completion: @escaping () -> Void) rethrows -> R { no() }
@discardableResult func withTransaction<R>(_ t: Transaction, _ b: () throws -> R) rethrows -> R { no() }
@discardableResult func withTransaction<R, V>(_ k: WritableKeyPath<Transaction, V>, _ v: V, _ b: () throws -> R) rethrows -> R { no() }
protocol VectorArithmetic: AdditiveArithmetic { mutating func scale(by: Double); var magnitudeSquared: Double { get } }
extension VectorArithmetic { func scaled(by: Double) -> Self { no() }; mutating func interpolate(towards: Self, amount: Double) {}; func interpolated(towards: Self, amount: Double) -> Self { no() } }
extension Double: VectorArithmetic { mutating func scale(by: Double) {}; var magnitudeSquared: Double { 0 } }
extension CGFloat: VectorArithmetic { mutating func scale(by: Double) {}; var magnitudeSquared: Double { 0 } }
extension Float: VectorArithmetic { mutating func scale(by: Double) {}; var magnitudeSquared: Double { 0 } }
struct AnimatablePair<A: VectorArithmetic, B: VectorArithmetic>: VectorArithmetic { var first: A, second: B; init(_ a: A, _ b: B) { first = a; second = b }; static var zero: Self { no() }; static func + (a: Self, b: Self) -> Self { no() }; static func - (a: Self, b: Self) -> Self { no() }; mutating func scale(by: Double) {}; var magnitudeSquared: Double { 0 } }
struct EmptyAnimatableData: VectorArithmetic { init() {}; static var zero: Self { no() }; static func + (a: Self, b: Self) -> Self { no() }; static func - (a: Self, b: Self) -> Self { no() }; mutating func scale(by: Double) {}; var magnitudeSquared: Double { 0 } }
protocol Animatable { associatedtype AnimatableData: VectorArithmetic = EmptyAnimatableData; var animatableData: AnimatableData { get set } }
extension Animatable where AnimatableData == EmptyAnimatableData { var animatableData: EmptyAnimatableData { get { no() } set {} } }
extension Animatable where Self: VectorArithmetic { var animatableData: Self { get { self } set {} } }
struct AnyTransition { static let opacity = Self(), slide = Self(), scale = Self(), identity = Self(), blurReplace = Self(); static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> Self { no() }; static func move(edge: Edge) -> Self { no() }; static func push(from: Edge) -> Self { no() }; static func offset(_ s: CGSize) -> Self { no() }; static func offset(x: CGFloat = 0, y: CGFloat = 0) -> Self { no() }; static func modifier<M: ViewModifier>(active: M, identity: M) -> Self { no() }; static func asymmetric(insertion: AnyTransition, removal: AnyTransition) -> Self { no() }; func combined(with: AnyTransition) -> Self { no() }; func animation(_ a: Animation?) -> Self { no() } }
struct SensoryFeedback: Equatable, Sendable { static let selection = Self(), success = Self(), warning = Self(), error = Self(), increase = Self(), decrease = Self(), start = Self(), stop = Self(), alignment = Self(), levelChange = Self(), impact = Self(), pathComplete = Self(); struct Weight: Equatable, Sendable { static let light = Self(), medium = Self(), heavy = Self() }; struct Flexibility: Equatable, Sendable { static let rigid = Self(), solid = Self(), soft = Self() }; static func impact(weight: Weight = .medium, intensity: Double = 1) -> Self { no() }; static func impact(flexibility: Flexibility, intensity: Double = 1) -> Self { no() } }
protocol Keyframes {}
struct KeyframeTrack<R, V, C>: Keyframes { init(_ k: WritableKeyPath<R, V>, @KeyframeTrackContentBuilder<V> content: () -> C) {} }
@resultBuilder struct KeyframeTrackContentBuilder<V> { static func buildBlock(_ c: Any...) -> [Any] { c }; static func buildExpression(_ c: CubicKeyframe<V>) -> Any { c }; static func buildExpression(_ c: LinearKeyframe<V>) -> Any { c }; static func buildExpression(_ c: SpringKeyframe<V>) -> Any { c }; static func buildExpression(_ c: MoveKeyframe<V>) -> Any { c }; static func buildArray(_ c: [[Any]]) -> [Any] { c }; static func buildOptional(_ c: [Any]?) -> [Any] { no() }; static func buildEither(first c: [Any]) -> [Any] { c }; static func buildEither(second c: [Any]) -> [Any] { c } }
struct CubicKeyframe<V> { init(_ v: V, duration: TimeInterval) {} }
struct LinearKeyframe<V> { init(_ v: V, duration: TimeInterval, timingCurve: UnitCurve = .linear) {} }
struct SpringKeyframe<V> { init(_ v: V, duration: TimeInterval? = nil, spring: Spring = Spring()) {} }
struct MoveKeyframe<V> { init(_ v: V) {} }
@resultBuilder struct KeyframesBuilder<R> { static func buildExpression<V, C>(_ k: KeyframeTrack<R, V, C>) -> any Keyframes { k }; static func buildBlock(_ c: any Keyframes...) -> [any Keyframes] { c } }
struct KeyframeAnimator<R, C: View>: _Plain { init(initialValue: R, repeating: Bool = true, @ViewBuilder content: @escaping (R) -> C, @KeyframesBuilder<R> keyframes: @escaping (R) -> [any Keyframes]) {}; init<T: Equatable>(initialValue: R, trigger: T, @ViewBuilder content: @escaping (R) -> C, @KeyframesBuilder<R> keyframes: @escaping (R) -> [any Keyframes]) {} }
struct PhaseAnimator<P: Equatable, C: View>: _Plain { init<S: Sequence>(_ p: S, @ViewBuilder content: @escaping (P) -> C, animation: @escaping (P) -> Animation? = { _ in .default }) where S.Element == P {} }

// MARK: Places and measures

enum Edge: Int8, CaseIterable, Sendable { case top, leading, bottom, trailing; struct Set: OptionSet, Sendable { let rawValue: Int8; init(rawValue: Int8) { self.rawValue = rawValue }; init(_ e: Edge) { rawValue = 0 }; static let top = Self(rawValue: 1), leading = Self(rawValue: 2), bottom = Self(rawValue: 4), trailing = Self(rawValue: 8), all = Self(rawValue: 15), horizontal = Self(rawValue: 10), vertical = Self(rawValue: 5) } }
enum HorizontalEdge: Int8, CaseIterable, Sendable { case leading, trailing; struct Set: OptionSet, Sendable { let rawValue: Int8; static let leading = Self(rawValue: 1), trailing = Self(rawValue: 2), all = Self(rawValue: 3) } }
enum VerticalEdge: Int8, CaseIterable, Sendable { case top, bottom; struct Set: OptionSet, Sendable { let rawValue: Int8; static let top = Self(rawValue: 1), bottom = Self(rawValue: 2), all = Self(rawValue: 3) } }
enum Axis: Int8, CaseIterable, Sendable { case horizontal, vertical; struct Set: OptionSet, Sendable { let rawValue: Int8; static let horizontal = Self(rawValue: 1), vertical = Self(rawValue: 2) } }
struct EdgeInsets: Equatable, Sendable { init() {}; init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {}; var top: CGFloat { get { 0 } set {} }; var leading: CGFloat { get { 0 } set {} }; var bottom: CGFloat { get { 0 } set {} }; var trailing: CGFloat { get { 0 } set {} } }
struct HorizontalAlignment: Equatable, Sendable { init() {}; init(_ t: any AlignmentID.Type) {}; static let leading = Self(), center = Self(), trailing = Self(), listRowSeparatorLeading = Self(), listRowSeparatorTrailing = Self() }
struct VerticalAlignment: Equatable, Sendable { init() {}; init(_ t: any AlignmentID.Type) {}; static let top = Self(), center = Self(), bottom = Self(), firstTextBaseline = Self(), lastTextBaseline = Self() }
protocol AlignmentID { static func defaultValue(in: ViewDimensions) -> CGFloat }
struct ViewDimensions: Equatable { var width: CGFloat { 0 }; var height: CGFloat { 0 }; subscript(a: HorizontalAlignment) -> CGFloat { 0 }; subscript(a: VerticalAlignment) -> CGFloat { 0 } }
struct Alignment: Equatable, Sendable { init() {}; init(horizontal: HorizontalAlignment, vertical: VerticalAlignment) {}; var horizontal: HorizontalAlignment { get { no() } set {} }; var vertical: VerticalAlignment { get { no() } set {} }; static let center = Self(), leading = Self(), trailing = Self(), top = Self(), bottom = Self(), topLeading = Self(), topTrailing = Self(), bottomLeading = Self(), bottomTrailing = Self(), centerFirstTextBaseline = Self(), leadingFirstTextBaseline = Self(), trailingFirstTextBaseline = Self(), leadingLastTextBaseline = Self(), trailingLastTextBaseline = Self() }
enum TextAlignment: Hashable, CaseIterable, Sendable { case leading, center, trailing }
enum ContentMode: Hashable, CaseIterable, Sendable { case fit, fill }
struct Angle: Hashable, Sendable { init() {}; init(radians: Double) {}; init(degrees: Double) {}; static func degrees(_ d: Double) -> Self { no() }; static func radians(_ d: Double) -> Self { no() }; var degrees: Double { get { 0 } set {} }; var radians: Double { get { 0 } set {} }; static let zero = Self() }
struct ProposedViewSize: Equatable, Sendable { init(_ s: CGSize) {}; init(width: CGFloat?, height: CGFloat?) {}; var width: CGFloat? { get { nil } set {} }; var height: CGFloat? { get { nil } set {} }; static let zero = Self(.zero), unspecified = Self(.zero), infinity = Self(.zero); func replacingUnspecifiedDimensions(by: CGSize = .zero) -> CGSize { no() } }
struct LayoutSubview: Equatable { func sizeThatFits(_ p: ProposedViewSize) -> CGSize { no() }; func dimensions(in: ProposedViewSize) -> ViewDimensions { no() }; func place(at: CGPoint, anchor: UnitPoint = .topLeading, proposal: ProposedViewSize) {}; var priority: Double { 0 }; var spacing: ViewSpacing { no() }; subscript<K: LayoutValueKey>(k: K.Type) -> K.Value { no() }; var containerValues: ContainerValues { no() } }
struct ViewSpacing { func distance(to: ViewSpacing, along: Axis) -> CGFloat { 0 } }
struct LayoutSubviews: RandomAccessCollection, Equatable { var startIndex: Int { 0 }; var endIndex: Int { 0 }; subscript(i: Int) -> LayoutSubview { no() }; var layoutDirection: LayoutDirection { get { no() } set {} } }
protocol LayoutValueKey { associatedtype Value; static var defaultValue: Value { get } }
struct LayoutProperties { var stackOrientation: Axis? }
protocol Layout: Animatable { associatedtype Cache = Void; typealias Subviews = LayoutSubviews; static var layoutProperties: LayoutProperties { get }; func makeCache(subviews: Subviews) -> Cache; func updateCache(_ c: inout Cache, subviews: Subviews); func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize; func placeSubviews(in: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) }
extension Layout { static var layoutProperties: LayoutProperties { no() }; func updateCache(_ c: inout Cache, subviews: Subviews) {}; @preconcurrency @MainActor func callAsFunction<V: View>(@ViewBuilder _ c: () -> V) -> some View { c() } }
extension Layout where Cache == Void { func makeCache(subviews: Subviews) {} }
struct AnyLayout: Layout { init<L: Layout>(_ l: L) {}; func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { no() }; func placeSubviews(in: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {} }
struct HStackLayout: Layout { init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {}; func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { no() }; func placeSubviews(in: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {} }
struct VStackLayout: Layout { init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {}; func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { no() }; func placeSubviews(in: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {} }
struct ZStackLayout: Layout { init(alignment: Alignment = .center) {}; func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { no() }; func placeSubviews(in: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {} }
protocol CoordinateSpaceProtocol {}
struct NamedCoordinateSpace: CoordinateSpaceProtocol {}
struct GlobalCoordinateSpace: CoordinateSpaceProtocol {}
struct LocalCoordinateSpace: CoordinateSpaceProtocol {}
extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace { static func named(_ n: some Hashable) -> NamedCoordinateSpace { no() }; static func scrollView(axis: Axis) -> Self { no() }; static var scrollView: NamedCoordinateSpace { no() } }
extension CoordinateSpaceProtocol where Self == GlobalCoordinateSpace { static var global: GlobalCoordinateSpace { no() } }
extension CoordinateSpaceProtocol where Self == LocalCoordinateSpace { static var local: LocalCoordinateSpace { no() } }
struct Anchor<V> { struct Source { static var bounds: Anchor<CGRect>.Source { no() }; static func rect(_ r: CGRect) -> Anchor<CGRect>.Source { no() }; static var center: Anchor<CGPoint>.Source { no() } } }
extension Anchor: Sendable {}
struct GeometryProxy { var size: CGSize { no() }; var safeAreaInsets: EdgeInsets { no() }; func frame(in: some CoordinateSpaceProtocol) -> CGRect { no() }; func bounds(of: NamedCoordinateSpace) -> CGRect? { nil }; subscript<T>(a: Anchor<T>) -> T { no() }; var containerCornerInsets: RectangleCornerInsets { no() } }
struct RectangleCornerInsets: Equatable, Sendable { var topLeading: CGSize { no() }; var topTrailing: CGSize { no() }; var bottomLeading: CGSize { no() }; var bottomTrailing: CGSize { no() } }
struct ScrollGeometry: Equatable { var contentOffset: CGPoint { no() }; var contentSize: CGSize { no() }; var contentInsets: EdgeInsets { no() }; var containerSize: CGSize { no() }; var visibleRect: CGRect { no() }; var bounds: CGRect { no() } }
enum ScrollPhase: Equatable { case idle, tracking, interacting, decelerating, animating; var isScrolling: Bool { no() } }
struct ScrollPhaseChangeContext { var geometry: ScrollGeometry { no() }; var velocity: CGVector? { nil } }
struct ScrollPosition: Equatable, Sendable { init(x: CGFloat) {}; init(point: CGPoint) {}; init() {}; init(edge: Edge) {}; init(id: some Hashable & Sendable, anchor: UnitPoint? = nil) {}; init(idType: (some Hashable & Sendable).Type) {}; init(x: CGFloat, y: CGFloat) {}; init(y: CGFloat) {}; mutating func scrollTo(edge: Edge) {}; mutating func scrollTo(id: some Hashable & Sendable, anchor: UnitPoint? = nil) {}; mutating func scrollTo(y: CGFloat) {}; mutating func scrollTo(x: CGFloat) {}; mutating func scrollTo(point: CGPoint) {}; mutating func scrollTo(x: CGFloat, y: CGFloat) {}; var isPositionedByUser: Bool { get { no() } set {} }; var edge: Edge? { nil } }
struct ScrollViewProxy { func scrollTo<I: Hashable>(_ i: I, anchor: UnitPoint? = nil) {} }

// MARK: Shapes and colours

enum RoundedCornerStyle: Sendable { case circular, continuous }
struct StrokeStyle: Equatable, Sendable { init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {} }
struct FillStyle: Equatable, Sendable { init(eoFill: Bool = false, antialiased: Bool = true) {} }
protocol ShapeStyle: Sendable {}
extension ShapeStyle { func opacity(_ o: Double) -> some ShapeStyle { self }; func shadow(_ s: ShadowStyle) -> some ShapeStyle { self }; func blendMode(_ m: BlendMode) -> some ShapeStyle { self } }
struct ShadowStyle: Equatable, Sendable { static func drop(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> Self { no() }; static func inner(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> Self { no() } }
struct AnyShapeStyle: ShapeStyle { init<S: ShapeStyle>(_ s: S) {} }
struct HierarchicalShapeStyle: ShapeStyle { static let primary = Self(), secondary = Self(), tertiary = Self(), quaternary = Self(), quinary = Self() }
struct TintShapeStyle: ShapeStyle { init() {} }
struct BackgroundStyle: ShapeStyle { init() {} }
struct SeparatorShapeStyle: ShapeStyle { init() {} }
struct SelectionShapeStyle: ShapeStyle { init() {} }
struct ForegroundStyle: ShapeStyle { init() {} }
struct FillShapeStyle: ShapeStyle { init() {}; var secondary: FillShapeStyle { self }; var tertiary: FillShapeStyle { self }; var quaternary: FillShapeStyle { self } }
struct Material: ShapeStyle { static let regular = Self(), thin = Self(), thick = Self(), ultraThin = Self(), ultraThick = Self(), bar = Self() }
extension ShapeStyle where Self == HierarchicalShapeStyle { static var primary: Self { no() }; static var secondary: Self { no() }; static var tertiary: Self { no() }; static var quaternary: Self { no() }; static var quinary: Self { no() } }
extension ShapeStyle where Self == TintShapeStyle { static var tint: Self { no() } }
extension ShapeStyle where Self == BackgroundStyle { static var background: Self { no() } }
extension ShapeStyle where Self == SeparatorShapeStyle { static var separator: Self { no() } }
extension ShapeStyle where Self == ForegroundStyle { static var foreground: Self { no() } }
extension ShapeStyle where Self == FillShapeStyle { static var fill: Self { no() } }
extension ShapeStyle where Self == Material { static var regularMaterial: Self { no() }; static var thinMaterial: Self { no() }; static var thickMaterial: Self { no() }; static var ultraThinMaterial: Self { no() }; static var ultraThickMaterial: Self { no() }; static var bar: Self { no() } }
extension ShapeStyle where Self == Color { static var red: Color { no() }; static var orange: Color { no() }; static var yellow: Color { no() }; static var green: Color { no() }; static var mint: Color { no() }; static var teal: Color { no() }; static var cyan: Color { no() }; static var blue: Color { no() }; static var indigo: Color { no() }; static var purple: Color { no() }; static var pink: Color { no() }; static var brown: Color { no() }; static var white: Color { no() }; static var gray: Color { no() }; static var black: Color { no() }; static var clear: Color { no() } }
struct Gradient: ShapeStyle, Equatable { struct Stop: Equatable { init(color: Color, location: CGFloat) {} }; init(colors: [Color]) {}; init(stops: [Stop]) {} }
struct LinearGradient: ShapeStyle, _Plain { nonisolated init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {}; nonisolated init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {}; nonisolated init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {} }
struct RadialGradient: ShapeStyle, _Plain { nonisolated init(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {} }
struct AngularGradient: ShapeStyle, _Plain { nonisolated init(colors: [Color], center: UnitPoint, angle: Angle = .zero) {} }
struct Color: Hashable, Sendable, ShapeStyle, _Plain {
    enum RGBColorSpace: Sendable { case sRGB, sRGBLinear, displayP3 }
    struct Resolved: Hashable, Sendable { var red: Float { 0 }; var green: Float { 0 }; var blue: Float { 0 }; var opacity: Float { 0 } }
    nonisolated init(_ s: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) {}
    nonisolated init(_ s: RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) {}
    nonisolated init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {}
    nonisolated init(_ n: String, bundle: Bundle? = nil) {}
    nonisolated init(uiColor: UIColor) {}
    nonisolated init(_ c: UIColor) {}
    nonisolated init(cgColor: CGColor) {}
    nonisolated func opacity(_ o: Double) -> Color { no() }
    nonisolated func mix(with: Color, by: Double) -> Color { no() }
    nonisolated func resolve(in: EnvironmentValues) -> Resolved { no() }
    nonisolated var cgColor: CGColor? { nil }
    nonisolated var gradient: AnyGradient { no() }
    nonisolated static let red = Color(white: 0), orange = red, yellow = red, green = red, mint = red, teal = red, cyan = red, blue = red, indigo = red, purple = red, pink = red, brown = red, white = red, gray = red, black = red, clear = red, primary = red, secondary = red, accentColor = red
}
struct AnyGradient: ShapeStyle {}
enum BlendMode: Hashable, Sendable { case normal, multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, softLight, hardLight, difference, exclusion, hue, saturation, color, luminosity, sourceAtop, destinationOver, destinationOut, plusDarker, plusLighter }
struct Path: Equatable, Sendable, Shape, LosslessStringConvertible {
    init() {}
    init(_ p: CGPath) {}
    init(_ r: CGRect) {}
    init(ellipseIn: CGRect) {}
    init(roundedRect: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}
    init(_ b: (inout Path) -> Void) {}
    init?(_ s: String) {}
    var description: String { "" }
    var cgPath: CGPath { no() }
    var boundingRect: CGRect { no() }
    var isEmpty: Bool { no() }
    var currentPoint: CGPoint? { nil }
    func contains(_ p: CGPoint, eoFill: Bool = false) -> Bool { no() }
    mutating func move(to: CGPoint) {}
    mutating func addLine(to: CGPoint) {}
    mutating func addLines(_ l: [CGPoint]) {}
    mutating func addQuadCurve(to: CGPoint, control: CGPoint) {}
    mutating func addCurve(to: CGPoint, control1: CGPoint, control2: CGPoint) {}
    mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool, transform: CGAffineTransform = .identity) {}
    mutating func addArc(tangent1End: CGPoint, tangent2End: CGPoint, radius: CGFloat, transform: CGAffineTransform = .identity) {}
    mutating func addRect(_ r: CGRect, transform: CGAffineTransform = .identity) {}
    mutating func addEllipse(in: CGRect, transform: CGAffineTransform = .identity) {}
    mutating func addRoundedRect(in: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous, transform: CGAffineTransform = .identity) {}
    mutating func addPath(_ p: Path, transform: CGAffineTransform = .identity) {}
    mutating func closeSubpath() {}
    func trimmedPath(from: CGFloat, to: CGFloat) -> Path { no() }
    func strokedPath(_ s: StrokeStyle) -> Path { no() }
    func applying(_ t: CGAffineTransform) -> Path { no() }
    func offsetBy(dx: CGFloat, dy: CGFloat) -> Path { no() }
    func path(in: CGRect) -> Path { no() }
}
protocol Shape: Sendable, Animatable, View { nonisolated func path(in: CGRect) -> Path; nonisolated func sizeThatFits(_ p: ProposedViewSize) -> CGSize }
extension Shape {
    var body: _ShapeView<Self, ForegroundStyle> { no() }
    nonisolated func sizeThatFits(_ p: ProposedViewSize) -> CGSize { no() }
    nonisolated func trim(from: CGFloat = 0, to: CGFloat = 1) -> some Shape { self }
    nonisolated func stroke<S: ShapeStyle>(_ s: S, style: StrokeStyle, antialiased: Bool = true) -> StrokeShapeView<Self, S, EmptyView> { no() }
    nonisolated func stroke<S: ShapeStyle>(_ s: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> StrokeShapeView<Self, S, EmptyView> { no() }
    nonisolated func stroke(style: StrokeStyle) -> some Shape { self }
    nonisolated func stroke(lineWidth: CGFloat = 1) -> some Shape { self }
    nonisolated func fill<S: ShapeStyle>(_ s: S = .foreground, style: FillStyle = FillStyle()) -> _ShapeView<Self, S> { no() }
    nonisolated func rotation(_ a: Angle, anchor: UnitPoint = .center) -> some Shape { self }
    nonisolated func offset(x: CGFloat = 0, y: CGFloat = 0) -> some Shape { self }
    nonisolated func scale(_ s: CGFloat, anchor: UnitPoint = .center) -> some Shape { self }
    nonisolated func size(width: CGFloat, height: CGFloat) -> some Shape { self }
    nonisolated func transform(_ t: CGAffineTransform) -> some Shape { self }
    nonisolated func union<T: Shape>(_ o: T, eoFill: Bool = false) -> some Shape { self }
    nonisolated func subtracting<T: Shape>(_ o: T, eoFill: Bool = false) -> some Shape { self }
}
struct _ShapeView<C: Shape, S: ShapeStyle>: _Plain { func strokeBorder<T: ShapeStyle>(_ s: T, style: StrokeStyle, antialiased: Bool = true) -> some View { self }; func stroke<T: ShapeStyle>(_ s: T, lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View { self }; func stroke<T: ShapeStyle>(_ s: T, style: StrokeStyle, antialiased: Bool = true) -> some View { self }; func strokeBorder<T: ShapeStyle>(_ s: T, lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View { self }; func fill<T: ShapeStyle>(_ s: T = .foreground, style: FillStyle = FillStyle()) -> some View { self } }
struct StrokeShapeView<C: Shape, S: ShapeStyle, B: View>: _Plain { func fill<T: ShapeStyle>(_ s: T = .foreground, style: FillStyle = FillStyle()) -> some View { self }; func stroke<T: ShapeStyle>(_ s: T, lineWidth: CGFloat = 1) -> some View { self } }
protocol InsettableShape: Shape { associatedtype InsetShape: InsettableShape; nonisolated func inset(by: CGFloat) -> InsetShape }
extension InsettableShape { nonisolated func strokeBorder<S: ShapeStyle>(_ s: S = .foreground, lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View { self }; nonisolated func strokeBorder<S: ShapeStyle>(_ s: S, style: StrokeStyle, antialiased: Bool = true) -> some View { self }; nonisolated func strokeBorder(style: StrokeStyle, antialiased: Bool = true) -> some View { self } }
struct Rectangle: InsettableShape { nonisolated init() {}; nonisolated func path(in: CGRect) -> Path { no() }; nonisolated func inset(by: CGFloat) -> Rectangle { no() } }
struct Circle: InsettableShape { nonisolated init() {}; nonisolated func path(in: CGRect) -> Path { no() }; nonisolated func inset(by: CGFloat) -> Circle { no() } }
struct Ellipse: InsettableShape { nonisolated init() {}; nonisolated func path(in: CGRect) -> Path { no() }; nonisolated func inset(by: CGFloat) -> Ellipse { no() } }
struct Capsule: InsettableShape { nonisolated init(style: RoundedCornerStyle = .continuous) {}; nonisolated func path(in: CGRect) -> Path { no() }; nonisolated func inset(by: CGFloat) -> Capsule { no() } }
struct RoundedRectangle: InsettableShape { nonisolated init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}; nonisolated init(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {}; nonisolated func path(in: CGRect) -> Path { no() }; nonisolated func inset(by: CGFloat) -> RoundedRectangle { no() } }
struct UnevenRoundedRectangle: InsettableShape { nonisolated init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {}; nonisolated init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) {}; nonisolated func path(in: CGRect) -> Path { no() }; nonisolated func inset(by: CGFloat) -> UnevenRoundedRectangle { no() } }
struct RectangleCornerRadii: Equatable, Sendable { init(topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0) {} }
struct ContainerRelativeShape: InsettableShape { nonisolated init() {}; nonisolated func path(in: CGRect) -> Path { no() }; nonisolated func inset(by: CGFloat) -> ContainerRelativeShape { no() } }
struct AnyShape: Shape { nonisolated init<S: Shape>(_ s: S) {}; nonisolated func path(in: CGRect) -> Path { no() } }
struct ConcentricRectangle: InsettableShape { nonisolated init() {}; nonisolated func path(in: CGRect) -> Path { no() }; nonisolated func inset(by: CGFloat) -> ConcentricRectangle { no() } }
extension Shape where Self == Rectangle { nonisolated static var rect: Rectangle { no() } }
extension Shape where Self == Circle { nonisolated static var circle: Circle { no() } }
extension Shape where Self == Capsule { nonisolated static var capsule: Capsule { no() } }
extension Shape where Self == RoundedRectangle { nonisolated static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle { no() } }
extension Shape where Self == UnevenRoundedRectangle { nonisolated static func rect(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) -> Self { no() } }
struct ContentShapeKinds: OptionSet, Sendable { let rawValue: Int; static let interaction = Self(rawValue: 1), dragPreview = Self(rawValue: 2), contextMenuPreview = Self(rawValue: 4), hoverEffect = Self(rawValue: 8), accessibility = Self(rawValue: 16) }
struct Font: Hashable, Sendable {
    enum TextStyle: CaseIterable, Hashable, Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2, extraLargeTitle }
    struct Weight: Hashable, Sendable { static let ultraLight = Self(), thin = Self(), light = Self(), regular = Self(), medium = Self(), semibold = Self(), bold = Self(), heavy = Self(), black = Self() }
    enum Design: Hashable, Sendable { case `default`, serif, rounded, monospaced }
    struct Width: Hashable, Sendable { static let condensed = Self(), compressed = Self(), standard = Self(), expanded = Self() }
    static let largeTitle = Self(), title = Self(), title2 = Self(), title3 = Self(), headline = Self(), subheadline = Self(), body = Self(), callout = Self(), footnote = Self(), caption = Self(), caption2 = Self()
    init() {}
    init(_ f: UIFont) {}
    init(_ f: CTFont) {}
    static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font { no() }
    static func system(_ s: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font { no() }
    static func custom(_ n: String, size: CGFloat) -> Font { no() }
    static func custom(_ n: String, size: CGFloat, relativeTo: TextStyle) -> Font { no() }
    static func custom(_ n: String, fixedSize: CGFloat) -> Font { no() }
    func weight(_ w: Weight) -> Font { no() }
    func bold() -> Font { no() }
    func italic() -> Font { no() }
    func monospaced() -> Font { no() }
    func monospacedDigit() -> Font { no() }
    func smallCaps() -> Font { no() }
    func width(_ w: Width) -> Font { no() }
    func leading(_ l: Leading) -> Font { no() }
    enum Leading: Hashable, Sendable { case standard, tight, loose }
}

extension EnvironmentValues { var backgroundMaterial: Material? { get { nil } set {} } }
