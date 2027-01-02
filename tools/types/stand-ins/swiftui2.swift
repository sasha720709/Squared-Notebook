// MARK: Words

struct LocalizedStringKey: Equatable, ExpressibleByStringInterpolation {
    init(_ v: String) {}
    init(stringLiteral: String) {}
    init(stringInterpolation: StringInterpolation) {}
    struct StringInterpolation: StringInterpolationProtocol {
        init(literalCapacity: Int, interpolationCount: Int) {}
        mutating func appendLiteral(_ l: String) {}
        mutating func appendInterpolation(_ s: String) {}
        mutating func appendInterpolation(_ s: Substring) {}
        mutating func appendInterpolation(_ s: LocalizedStringResource) {}
        mutating func appendInterpolation(_ i: Image) {}
        mutating func appendInterpolation(_ t: Text) {}
        mutating func appendInterpolation<T: _FormatSpecifiable>(_ v: T) {}
        mutating func appendInterpolation<T: _FormatSpecifiable>(_ v: T, specifier: String) {}
        mutating func appendInterpolation<F: FormatStyle>(_ v: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {}
        mutating func appendInterpolation(_ d: Date, style: Text.DateStyle) {}
    }
}
struct Text: Equatable, _Plain {
    enum Case: Hashable { case uppercase, lowercase }
    enum TruncationMode: Equatable { case head, tail, middle }
    struct DateStyle: Equatable { static let time = Self(), date = Self(), relative = Self(), offset = Self(), timer = Self() }
    nonisolated init(_ k: LocalizedStringKey, tableName: String? = nil, bundle: Bundle? = nil, comment: StaticString? = nil) {}
    @_disfavoredOverload nonisolated init<S: StringProtocol>(_ s: S) {}
    @_disfavoredOverload nonisolated init(_ r: LocalizedStringResource) {}
    nonisolated init(verbatim: String) {}
    nonisolated init(_ a: AttributedString) {}
    nonisolated init(_ d: Date, style: DateStyle) {}
    nonisolated init(_ i: Image) {}
    nonisolated init<F: FormatStyle>(_ v: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {}
    nonisolated init(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) {}
    nonisolated static func + (a: Text, b: Text) -> Text { no() }
    nonisolated func font(_ f: Font?) -> Text { no() }
    nonisolated func bold() -> Text { no() }
    nonisolated func bold(_ b: Bool) -> Text { no() }
    nonisolated func italic() -> Text { no() }
    nonisolated func italic(_ b: Bool) -> Text { no() }
    nonisolated func underline(_ b: Bool = true, color: Color? = nil) -> Text { no() }
    nonisolated func strikethrough(_ b: Bool = true, color: Color? = nil) -> Text { no() }
    nonisolated func fontWeight(_ w: Font.Weight?) -> Text { no() }
    nonisolated func fontDesign(_ w: Font.Design?) -> Text { no() }
    nonisolated func monospacedDigit() -> Text { no() }
    nonisolated func monospaced(_ b: Bool = true) -> Text { no() }
    nonisolated func kerning(_ k: CGFloat) -> Text { no() }
    nonisolated func tracking(_ k: CGFloat) -> Text { no() }
    nonisolated func baselineOffset(_ k: CGFloat) -> Text { no() }
    nonisolated func foregroundColor(_ c: Color?) -> Text { no() }
    nonisolated func foregroundStyle<S: ShapeStyle>(_ s: S) -> Text { no() }
}
struct ImageRenderer<C: View> { @MainActor init(content: C) {}; @preconcurrency @MainActor var scale: CGFloat { get { 0 } set {} }; @preconcurrency @MainActor var uiImage: UIImage? { nil } }
struct Image: Equatable, _Plain {
    enum ResizingMode { case tile, stretch }
    enum Scale { case small, medium, large }
    enum TemplateRenderingMode { case template, original }
    enum Interpolation { case none, low, medium, high }
    nonisolated init(_ n: String, bundle: Bundle? = nil) {}
    nonisolated init(systemName: String) {}
    nonisolated init(systemName: String, variableValue: Double?) {}
    nonisolated init(uiImage: UIImage) {}
    nonisolated init(decorative: String, bundle: Bundle? = nil) {}
    nonisolated init(_ c: CGImage, scale: CGFloat, label: Text) {}
    nonisolated init(decorative: CGImage, scale: CGFloat) {}
    nonisolated init(size: CGSize, label: Text? = nil, opaque: Bool = false, renderer: @escaping (inout GraphicsContext) -> Void) {}
    nonisolated func resizable(capInsets: EdgeInsets = EdgeInsets(), resizingMode: ResizingMode = .stretch) -> Image { no() }
    nonisolated func renderingMode(_ m: TemplateRenderingMode?) -> Image { no() }
    nonisolated func interpolation(_ i: Interpolation) -> Image { no() }
    nonisolated func antialiased(_ b: Bool) -> Image { no() }
    nonisolated func symbolRenderingMode(_ m: SymbolRenderingMode?) -> Image { no() }
}
struct SymbolRenderingMode: Sendable { static let monochrome = Self(), hierarchical = Self(), palette = Self(), multicolor = Self() }
struct Label<T: View, I: View>: _Plain { init(@ViewBuilder title: () -> T, @ViewBuilder icon: () -> I) {} }
extension Label where T == Text, I == Image { @_disfavoredOverload init<S: StringProtocol>(_ s: S, image: String) {}; init(_ k: LocalizedStringKey, systemImage: String) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, systemImage: String) {}; @_disfavoredOverload init(_ r: LocalizedStringResource, systemImage: String) {}; init(_ k: LocalizedStringKey, image: String) {} }
extension Label where T == LabelStyleConfiguration.Title, I == LabelStyleConfiguration.Icon { init(_ c: LabelStyleConfiguration) {} }

// MARK: Rows, columns and lists

struct HStack<C: View>: _Plain { init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
struct VStack<C: View>: _Plain { init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
struct ZStack<C: View>: _Plain { init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {} }
struct PinnedScrollableViews: OptionSet, Sendable { let rawValue: Int; static let sectionHeaders = Self(rawValue: 1), sectionFooters = Self(rawValue: 2) }
struct LazyHStack<C: View>: _Plain { init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> C) {} }
struct LazyVStack<C: View>: _Plain { init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> C) {} }
struct GridItem: Sendable { enum Size: Sendable { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }; init(_ s: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {} }
struct LazyVGrid<C: View>: _Plain { init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> C) {} }
struct LazyHGrid<C: View>: _Plain { init(rows: [GridItem], alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> C) {} }
struct Grid<C: View>: _Plain { init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
struct GridRow<C: View>: _Plain { init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> C) {} }
struct Spacer: _Plain { nonisolated init(minLength: CGFloat? = nil) {} }
struct Divider: _Plain { nonisolated init() {} }
struct Group<C> {}
extension Group: View where C: View { var body: Never { fatalError() }; init(@ViewBuilder content: () -> C) {}; init<B: View, R: View>(subviews: B, @ViewBuilder transform: @escaping (SubviewsCollection) -> R) where C == _Changed {} ; init<B: View, R: View>(sections: B, @ViewBuilder transform: @escaping (SubviewsCollection) -> R) where C == _Changed {} }
struct Subview: _Plain, Identifiable { struct ID: Hashable {}; nonisolated var id: ID { no() }; nonisolated var containerValues: ContainerValues { no() } }
struct SubviewsCollection: RandomAccessCollection, _Plain { nonisolated var startIndex: Int { 0 }; nonisolated var endIndex: Int { 0 }; nonisolated subscript(i: Int) -> Subview { no() } }
struct ForEach<D, I: Hashable, C> {}
extension ForEach: View where C: View { var body: Never { fatalError() } }
extension ForEach where D: RandomAccessCollection, I == D.Element.ID, C: View, D.Element: Identifiable { init(_ d: D, @ViewBuilder content: @escaping (D.Element) -> C) {} }
extension ForEach where D: RandomAccessCollection, C: View { init(_ d: D, id: KeyPath<D.Element, I>, @ViewBuilder content: @escaping (D.Element) -> C) {} }
extension ForEach where D == Range<Int>, I == Int, C: View { init(_ d: Range<Int>, @ViewBuilder content: @escaping (Int) -> C) {} }
extension ForEach where C: View { init<B: MutableCollection & RandomAccessCollection>(_ d: Binding<B>, editActions: EditActions<B> = .init(rawValue: 0), @ViewBuilder content: @escaping (Binding<B.Element>) -> C) where B.Element: Identifiable, I == B.Element.ID, D == [B.Element] {}; init<V: View>(subviews: V, @ViewBuilder content: @escaping (Subview) -> C) where D == SubviewsCollection, I == Subview.ID {} }
struct EditActions<D>: OptionSet { let rawValue: Int; static var move: Self { no() }; static var delete: Self { no() }; static var all: Self { no() } }
protocol DynamicViewContent: View {}
extension ForEach: DynamicViewContent where C: View {}
extension DynamicViewContent { nonisolated func onDelete(perform: ((IndexSet) -> Void)?) -> some DynamicViewContent { self }; nonisolated func onMove(perform: ((IndexSet, Int) -> Void)?) -> some DynamicViewContent { self } }
struct Section<P, C, F> {}
extension Section: View where P: View, C: View, F: View { var body: Never { fatalError() }; init(@ViewBuilder content: () -> C, @ViewBuilder header: () -> P, @ViewBuilder footer: () -> F) {} }
extension Section where P == EmptyView, C: View, F: View { init(@ViewBuilder content: () -> C, @ViewBuilder footer: () -> F) {} }
extension Section where P: View, C: View, F == EmptyView { init(@ViewBuilder content: () -> C, @ViewBuilder header: () -> P) {} }
extension Section where P == EmptyView, C: View, F == EmptyView { init(@ViewBuilder content: () -> C) {} }
extension Section where P == Text, C: View, F == EmptyView { init(_ k: LocalizedStringKey, @ViewBuilder content: () -> C) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, @ViewBuilder content: () -> C) {}; @_disfavoredOverload init(_ r: LocalizedStringResource, @ViewBuilder content: () -> C) {} }
struct List<S: Hashable, C: View>: _Plain {}
extension List where S == Never { init(@ViewBuilder content: () -> C) {}; init<D: RandomAccessCollection, R: View>(_ d: D, @ViewBuilder rowContent: @escaping (D.Element) -> R) where C == ForEach<D, D.Element.ID, R>, D.Element: Identifiable {}; init<D: RandomAccessCollection, I: Hashable, R: View>(_ d: D, id: KeyPath<D.Element, I>, @ViewBuilder rowContent: @escaping (D.Element) -> R) where C == ForEach<D, I, R> {} }
struct Form<C: View>: _Plain { init(@ViewBuilder content: () -> C) {} }
struct ScrollView<C: View>: _Plain { init(_ a: Axis.Set = .vertical, @ViewBuilder content: () -> C) {}; init(_ a: Axis.Set = .vertical, showsIndicators: Bool, @ViewBuilder content: () -> C) {} }
struct ScrollViewReader<C: View>: _Plain { init(@ViewBuilder content: @escaping (ScrollViewProxy) -> C) {} }
struct GeometryReader<C: View>: _Plain { init(@ViewBuilder content: @escaping (GeometryProxy) -> C) {} }
struct ViewThatFits<C: View>: _Plain { init(in: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> C) {} }
struct GlassEffectContainer<C: View>: _Plain { init(spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
struct Glass: Equatable, Sendable { static let regular = Self(), clear = Self(), identity = Self(); func tint(_ c: Color?) -> Self { no() }; func interactive(_ b: Bool = true) -> Self { no() } }
protocol TimelineSchedule { }
struct AnimationTimelineSchedule: TimelineSchedule {}
struct PeriodicTimelineSchedule: TimelineSchedule {}
extension TimelineSchedule where Self == AnimationTimelineSchedule { static var animation: Self { no() }; static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> Self { no() } }
extension TimelineSchedule where Self == PeriodicTimelineSchedule { static func periodic(from: Date, by: TimeInterval) -> Self { no() } }
struct TimelineViewContext { var date: Date { no() } }
struct TimelineView<S: TimelineSchedule, C: View>: _Plain { typealias Context = TimelineViewContext; init(_ s: S, @ViewBuilder content: @escaping (TimelineViewContext) -> C) {} }
struct GraphicsContext { struct Shading { static func color(_ c: Color) -> Self { no() }; static func style<S: ShapeStyle>(_ s: S) -> Self { no() }; static func linearGradient(_ g: Gradient, startPoint: CGPoint, endPoint: CGPoint) -> Self { no() } }; struct ResolvedText { func measure(in: CGSize) -> CGSize { no() } }; struct ResolvedImage { var size: CGSize { no() } }; var opacity: Double { get { 0 } set {} }; var transform: CGAffineTransform { get { no() } set {} }; var blendMode: BlendMode { get { no() } set {} }; func fill(_ p: Path, with: Shading, style: FillStyle = FillStyle()) {}; func stroke(_ p: Path, with: Shading, style: StrokeStyle) {}; func stroke(_ p: Path, with: Shading, lineWidth: CGFloat = 1) {}; func draw(_ i: Image, in: CGRect) {}; func draw(_ t: Text, at: CGPoint, anchor: UnitPoint = .center) {}; func draw(_ t: Text, in: CGRect) {}; func resolve(_ t: Text) -> ResolvedText { no() }; func resolve(_ t: Image) -> ResolvedImage { no() }; func draw(_ t: ResolvedText, at: CGPoint, anchor: UnitPoint = .center) {}; func draw(_ t: ResolvedText, in: CGRect) {}; func draw(_ t: ResolvedImage, in: CGRect) {}; mutating func translateBy(x: CGFloat, y: CGFloat) {}; mutating func scaleBy(x: CGFloat, y: CGFloat) {}; mutating func rotate(by: Angle) {}; mutating func clip(to: Path) {}; func drawLayer(content: (inout GraphicsContext) throws -> Void) rethrows {}; func withCGContext(content: (CGContext) throws -> Void) rethrows {}; var environment: EnvironmentValues { no() } }
struct Canvas<S>: _Plain { }
extension Canvas where S == EmptyView { nonisolated init(opaque: Bool = false, rendersAsynchronously: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {} }

// MARK: What can be touched

struct ButtonRole: Equatable, Sendable { static let destructive = Self(), cancel = Self(), confirm = Self(), close = Self() }
struct Button<L: View>: _Plain { init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}; init(role: ButtonRole?, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {} }
extension Button where L == Text {
    init(_ k: LocalizedStringKey, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload init<S: StringProtocol>(_ s: S, action: @escaping @MainActor () -> Void) {}
    init(_ k: LocalizedStringKey, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload init<S: StringProtocol>(_ s: S, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload init(_ r: LocalizedStringResource, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload init(_ r: LocalizedStringResource, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
}
extension Button where L == Label<Text, Image> {
    init(_ k: LocalizedStringKey, systemImage: String, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload init<S: StringProtocol>(_ s: S, systemImage: String, action: @escaping @MainActor () -> Void) {}
    init(_ k: LocalizedStringKey, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload init<S: StringProtocol>(_ s: S, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload init(_ r: LocalizedStringResource, systemImage: String, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload init(_ r: LocalizedStringResource, systemImage: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
}
extension Button where L == PrimitiveButtonStyleConfiguration.Label { init(_ c: PrimitiveButtonStyleConfiguration) {} }
struct ButtonStyleConfiguration { struct Label: _Plain {}; let role: ButtonRole?, label: Label, isPressed: Bool }
struct PrimitiveButtonStyleConfiguration { struct Label: _Plain {}; let role: ButtonRole?, label: Label; func trigger() {} }
@MainActor @preconcurrency protocol ButtonStyle { associatedtype Body: View; typealias Configuration = ButtonStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> Body }
@MainActor @preconcurrency protocol PrimitiveButtonStyle { associatedtype Body: View; typealias Configuration = PrimitiveButtonStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> Body }
struct _AnyButtonStyle: PrimitiveButtonStyle { nonisolated init() {}; func makeBody(configuration: Configuration) -> EmptyView { EmptyView() } }
extension PrimitiveButtonStyle where Self == _AnyButtonStyle { static var plain: Self { no() }; static var borderless: Self { no() }; static var bordered: Self { no() }; static var borderedProminent: Self { no() }; static var automatic: Self { no() }; static var glass: Self { no() }; static var glassProminent: Self { no() } }
struct LabelStyleConfiguration { struct Title: _Plain {}; struct Icon: _Plain {}; var title: Title { no() }; var icon: Icon { no() } }
@MainActor @preconcurrency protocol LabelStyle { associatedtype Body: View; typealias Configuration = LabelStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> Body }
struct _AnyLabelStyle: LabelStyle { func makeBody(configuration: Configuration) -> EmptyView { EmptyView() } }
extension LabelStyle where Self == _AnyLabelStyle { static var iconOnly: Self { no() }; static var titleOnly: Self { no() }; static var titleAndIcon: Self { no() }; static var automatic: Self { no() } }
struct ToggleStyleConfiguration { struct Label: _Plain {}; var label: Label { no() }; var isOn: Bool { get { no() } nonmutating set {} } }
@MainActor @preconcurrency protocol ToggleStyle { associatedtype Body: View; typealias Configuration = ToggleStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> Body }
struct _AnyToggleStyle: ToggleStyle { func makeBody(configuration: Configuration) -> EmptyView { EmptyView() } }
extension ToggleStyle where Self == _AnyToggleStyle { static var `switch`: Self { no() }; static var button: Self { no() }; static var automatic: Self { no() } }
struct Toggle<L: View>: _Plain { init(isOn: Binding<Bool>, @ViewBuilder label: () -> L) {} }
extension Toggle where L == Text { init(_ k: LocalizedStringKey, isOn: Binding<Bool>) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, isOn: Binding<Bool>) {}; @_disfavoredOverload init(_ r: LocalizedStringResource, isOn: Binding<Bool>) {} }
extension Toggle where L == Label<Text, Image> { init(_ k: LocalizedStringKey, systemImage: String, isOn: Binding<Bool>) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, systemImage: String, isOn: Binding<Bool>) {} }
struct Picker<L: View, S: Hashable, C: View>: _Plain { init(selection: Binding<S>, @ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }
extension Picker where L == Text { init(_ k: LocalizedStringKey, selection: Binding<S>, @ViewBuilder content: () -> C) {}; @_disfavoredOverload init<T: StringProtocol>(_ s: T, selection: Binding<S>, @ViewBuilder content: () -> C) {}; @_disfavoredOverload init(_ r: LocalizedStringResource, selection: Binding<S>, @ViewBuilder content: () -> C) {} }
extension Picker where L == Label<Text, Image> { init(_ k: LocalizedStringKey, systemImage: String, selection: Binding<S>, @ViewBuilder content: () -> C) {} }
protocol PickerStyle {}
struct _AnyPickerStyle: PickerStyle {}
extension PickerStyle where Self == _AnyPickerStyle { static var segmented: Self { no() }; static var menu: Self { no() }; static var inline: Self { no() }; static var wheel: Self { no() }; static var navigationLink: Self { no() }; static var palette: Self { no() }; static var automatic: Self { no() } }
struct Slider<L: View, V: View>: _Plain {}
extension Slider where L == EmptyView, V == EmptyView { init<N: BinaryFloatingPoint>(value: Binding<N>, in: ClosedRange<N> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {}; init<N: BinaryFloatingPoint>(value: Binding<N>, in: ClosedRange<N>, step: N, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {} }
extension Slider where V == EmptyView { init<N: BinaryFloatingPoint>(value: Binding<N>, in: ClosedRange<N> = 0...1, @ViewBuilder label: () -> L, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {}; init<N: BinaryFloatingPoint>(value: Binding<N>, in: ClosedRange<N>, step: N, @ViewBuilder label: () -> L, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {} }
extension Slider { init<N: BinaryFloatingPoint>(value: Binding<N>, in: ClosedRange<N> = 0...1, @ViewBuilder label: () -> L, @ViewBuilder minimumValueLabel: () -> V, @ViewBuilder maximumValueLabel: () -> V, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {}; init<N: BinaryFloatingPoint>(value: Binding<N>, in: ClosedRange<N>, step: N, @ViewBuilder label: () -> L, @ViewBuilder minimumValueLabel: () -> V, @ViewBuilder maximumValueLabel: () -> V, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {} }
struct Stepper<L: View>: _Plain { init<V: Strideable>(value: Binding<V>, in: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> L) {}; init(@ViewBuilder label: () -> L, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?) {} }
extension Stepper where L == Text { init<V: Strideable>(_ k: LocalizedStringKey, value: Binding<V>, in: ClosedRange<V>, step: V.Stride = 1) {} }
struct TextField<L: View>: _Plain {}
extension TextField where L == Text {
    init(_ k: LocalizedStringKey, text: Binding<String>) {}
    @_disfavoredOverload init<S: StringProtocol>(_ s: S, text: Binding<String>) {}
    init(_ k: LocalizedStringKey, text: Binding<String>, axis: Axis) {}
    @_disfavoredOverload init<S: StringProtocol>(_ s: S, text: Binding<String>, axis: Axis) {}
    init(_ k: LocalizedStringKey, text: Binding<String>, prompt: Text?, axis: Axis = .horizontal) {}
    @_disfavoredOverload init<S: StringProtocol>(_ s: S, text: Binding<String>, prompt: Text?, axis: Axis = .horizontal) {}
    init(_ k: LocalizedStringKey, text: Binding<String>, selection: Binding<TextSelection?>, prompt: Text? = nil, axis: Axis? = nil) {}
    @_disfavoredOverload init<S: StringProtocol>(_ s: S, text: Binding<String>, selection: Binding<TextSelection?>, prompt: Text? = nil, axis: Axis? = nil) {}
    @_disfavoredOverload init(_ r: LocalizedStringResource, text: Binding<String>) {}
}
struct TextSelection: Equatable, Hashable { init(range: Range<String.Index>) {}; init(insertionPoint: String.Index) {} }
struct SecureField<L: View>: _Plain {}
extension SecureField where L == Text { init(_ k: LocalizedStringKey, text: Binding<String>) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, text: Binding<String>) {}; init(_ k: LocalizedStringKey, text: Binding<String>, prompt: Text?) {} }
struct TextEditor: _Plain { init(text: Binding<String>) {} }
protocol TextFieldStyle {}
struct _AnyTextFieldStyle: TextFieldStyle {}
extension TextFieldStyle where Self == _AnyTextFieldStyle { static var plain: Self { no() }; static var roundedBorder: Self { no() }; static var automatic: Self { no() } }
struct DatePicker<L: View>: _Plain {}
struct ColorPicker<L: View>: _Plain {}
struct ProgressView<L: View, V: View>: _Plain {}
extension ProgressView where L == EmptyView, V == EmptyView { init() {}; init<N: BinaryFloatingPoint>(value: N?, total: N = 1.0) {} }
extension ProgressView where L == Text, V == EmptyView { init(_ k: LocalizedStringKey) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S) {}; init<N: BinaryFloatingPoint>(_ k: LocalizedStringKey, value: N?, total: N = 1.0) {} }
extension ProgressView where V == EmptyView { init(@ViewBuilder label: () -> L) {}; init<N: BinaryFloatingPoint>(value: N?, total: N = 1.0, @ViewBuilder label: () -> L) {} }
protocol ProgressViewStyle {}
struct _AnyProgressViewStyle: ProgressViewStyle {}
extension ProgressViewStyle where Self == _AnyProgressViewStyle { static var linear: Self { no() }; static var circular: Self { no() }; static var automatic: Self { no() } }
struct LabeledContent<L: View, C: View>: _Plain { init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }
extension LabeledContent where L == Text { init(_ k: LocalizedStringKey, @ViewBuilder content: () -> C) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, @ViewBuilder content: () -> C) {} }
extension LabeledContent where L == Text, C == Text { init<S: StringProtocol>(_ k: LocalizedStringKey, value: S) {}; @_disfavoredOverload init<S: StringProtocol, T: StringProtocol>(_ s: S, value: T) {}; init<F: FormatStyle>(_ k: LocalizedStringKey, value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {} }
struct Menu<L: View, C: View>: _Plain { init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {}; init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L, primaryAction: @escaping () -> Void) {} }
extension Menu where L == Text { init(_ k: LocalizedStringKey, @ViewBuilder content: () -> C) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, @ViewBuilder content: () -> C) {} }
extension Menu where L == Label<Text, Image> { init(_ k: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> C) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, systemImage: String, @ViewBuilder content: () -> C) {} }
struct Link<L: View>: _Plain { init(destination: URL, @ViewBuilder label: () -> L) {} }
extension Link where L == Text { init(_ k: LocalizedStringKey, destination: URL) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, destination: URL) {} }
struct DisclosureGroup<L: View, C: View>: _Plain { init(@ViewBuilder content: @escaping () -> C, @ViewBuilder label: () -> L) {}; init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> C, @ViewBuilder label: () -> L) {} }
extension DisclosureGroup where L == Text { init(_ k: LocalizedStringKey, @ViewBuilder content: @escaping () -> C) {}; init(_ k: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> C) {} }
struct ContentUnavailableView<L: View, D: View, A: View>: _Plain { init(@ViewBuilder label: () -> L, @ViewBuilder description: () -> D = { EmptyView() }, @ViewBuilder actions: () -> A = { EmptyView() }) {} }
extension ContentUnavailableView where L == Label<Text, Image>, D == Text?, A == EmptyView { init(_ k: LocalizedStringKey, systemImage: String, description: Text? = nil) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, systemImage: String, description: Text? = nil) {} }
struct EditButton: _Plain { init() {} }
protocol Transferable {}
extension URL: Transferable {}
extension String: Transferable {}
extension Data: Transferable {}
extension Image: Transferable {}
struct SharePreview<I, C> {}
extension SharePreview where I == Never, C == Never { init(_ k: LocalizedStringKey) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S) {} }
struct ShareLink<D, I, C, L: View>: _Plain {}
extension ShareLink where I == Never, C == Never, D == CollectionOfOne<URL> { init(item: URL, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> L) {} }
extension ShareLink where I == Never, C == Never, D == CollectionOfOne<URL>, L == DefaultShareLinkLabel { init(item: URL, subject: Text? = nil, message: Text? = nil) {}; init(_ k: LocalizedStringKey, item: URL, subject: Text? = nil, message: Text? = nil) {} }
extension ShareLink where I == Never, C == Never, D == [URL] { init(items: [URL], subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> L) {} }
struct DefaultShareLinkLabel: _Plain {}

// MARK: Moving between pages

struct NavigationPath: Equatable { init() {}; var count: Int { 0 }; var isEmpty: Bool { no() }; mutating func append<V: Hashable>(_ v: V) {}; mutating func removeLast(_ n: Int = 1) {} }
struct NavigationStack<D, R: View>: _Plain {}
extension NavigationStack where D == NavigationPath { init(@ViewBuilder root: () -> R) {}; init(path: Binding<NavigationPath>, @ViewBuilder root: () -> R) {} }
extension NavigationStack { init(path: Binding<D>, @ViewBuilder root: () -> R) where D: MutableCollection, D: RandomAccessCollection, D: RangeReplaceableCollection, D.Element: Hashable {} }
struct NavigationSplitView<S: View, C: View, D: View>: _Plain {}
struct NavigationLink<L: View, D: View>: _Plain { init(@ViewBuilder destination: () -> D, @ViewBuilder label: () -> L) {}; init(destination: D, @ViewBuilder label: () -> L) {} }
extension NavigationLink where L == Text { init(_ k: LocalizedStringKey, @ViewBuilder destination: () -> D) {}; @_disfavoredOverload init<S: StringProtocol>(_ s: S, @ViewBuilder destination: () -> D) {}; init(_ k: LocalizedStringKey, destination: D) {}; @_disfavoredOverload init(_ r: LocalizedStringResource, @ViewBuilder destination: () -> D) {} }
extension NavigationLink where D == Never { init<P: Hashable>(value: P?, @ViewBuilder label: () -> L) {} }
extension NavigationLink where L == Text, D == Never { init<P: Hashable>(_ k: LocalizedStringKey, value: P?) {}; @_disfavoredOverload init<S: StringProtocol, P: Hashable>(_ s: S, value: P?) {} }
@MainActor @preconcurrency protocol ToolbarContent { associatedtype Body: ToolbarContent; @ToolbarContentBuilder var body: Body { get } }
extension Never: ToolbarContent {}
protocol _PlainBar: ToolbarContent where Body == Never {}
extension _PlainBar { var body: Never { fatalError() } }
struct _BarOf<T>: _PlainBar {}
@resultBuilder struct ToolbarContentBuilder {
    static func buildExpression<C: ToolbarContent>(_ c: C) -> C { c }
    static func buildBlock<C: ToolbarContent>(_ c: C) -> C { c }
    static func buildBlock<each C: ToolbarContent>(_ c: repeat each C) -> _BarOf<(repeat each C)> { no() }
    static func buildIf<C: ToolbarContent>(_ c: C?) -> _BarOf<C> { no() }
    static func buildEither<A: ToolbarContent, B: ToolbarContent>(first: A) -> _BarOf<(A, B)> { no() }
    static func buildEither<A: ToolbarContent, B: ToolbarContent>(second: B) -> _BarOf<(A, B)> { no() }
    static func buildLimitedAvailability<C: ToolbarContent>(_ c: C) -> _BarOf<C> { no() }
}
struct ToolbarItemPlacement { static let automatic = Self(), topBarLeading = Self(), topBarTrailing = Self(), bottomBar = Self(), principal = Self(), cancellationAction = Self(), confirmationAction = Self(), primaryAction = Self(), secondaryAction = Self(), keyboard = Self(), navigation = Self(), destructiveAction = Self(), topBarLeadingOnly = Self(), status = Self(), title = Self(), subtitle = Self() }
struct ToolbarItem<I, C: View>: _PlainBar {}
extension ToolbarItem where I == Void { init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C) {} }
struct ToolbarItemGroup<C: View>: _PlainBar { init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C) {} }
struct ToolbarSpacer: _PlainBar { init(_ s: SpacerSizing = .flexible, placement: ToolbarItemPlacement = .automatic) {} }
struct SpacerSizing { static let flexible = Self(), fixed = Self() }
extension ToolbarContent { func sharedBackgroundVisibility(_ v: Visibility) -> some ToolbarContent { self } }
struct ToolbarPlacement { static let navigationBar = Self(), bottomBar = Self(), tabBar = Self(), automatic = Self() }
enum Visibility: Hashable, CaseIterable, Sendable { case automatic, visible, hidden }
enum NavigationBarItem { enum TitleDisplayMode: Sendable { case automatic, inline, large } }
struct PresentationDetent: Hashable, Sendable { static let medium = Self(), large = Self(); static func height(_ h: CGFloat) -> Self { no() }; static func fraction(_ h: CGFloat) -> Self { no() } }
struct PresentationAdaptation: Sendable { static let automatic = Self(), none = Self(), popover = Self(), sheet = Self(), fullScreenCover = Self() }
enum PopoverAttachmentAnchor { case rect(Anchor<CGRect>.Source), point(UnitPoint) }
@preconcurrency @MainActor protocol Scene { associatedtype Body: Scene; @SceneBuilder var body: Body { get } }
extension Never: Scene {}
@resultBuilder struct SceneBuilder { static func buildBlock<C: Scene>(_ c: C) -> C { c }; static func buildExpression<C: Scene>(_ c: C) -> C { c } }
struct WindowGroup<C: View>: Scene { init(@ViewBuilder content: @escaping () -> C) {}; var body: Never { fatalError() } }
extension Scene { func commands<C>(@ViewBuilder content: () -> C) -> some Scene { self }; func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping (V, V) -> Void) -> some Scene { self }; func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping () -> Void) -> some Scene { self }; func handlesExternalEvents(matching: Set<String>) -> some Scene { self } }
@preconcurrency @MainActor protocol App { associatedtype Body: Scene; @SceneBuilder var body: Body { get }; init() }
extension App { static func main() {} }
@propertyWrapper struct UIApplicationDelegateAdaptor<D: NSObject> { init(_ t: D.Type = D.self) {}; var wrappedValue: D { no() } }

// MARK: Gestures

@MainActor @preconcurrency protocol Gesture<Value> { associatedtype Value; associatedtype Body: Gesture; var body: Body { get } }
extension Never: Gesture { typealias Value = Never }
protocol _PlainGesture: Gesture where Body == Never {}
extension _PlainGesture { var body: Never { fatalError() } }
struct _Heard<V>: _PlainGesture { typealias Value = V }
extension Gesture {
    func onEnded(_ a: @escaping (Value) -> Void) -> _Heard<Value> { no() }
    func updating<S>(_ s: GestureState<S>, body: @escaping (Value, inout S, inout Transaction) -> Void) -> _Heard<Value> { no() }
    func simultaneously<O: Gesture>(with: O) -> SimultaneousGesture<Self, O> { no() }
    func sequenced<O: Gesture>(before: O) -> SequenceGesture<Self, O> { no() }
    func exclusively<O: Gesture>(before: O) -> ExclusiveGesture<Self, O> { no() }
    func map<T>(_ b: @escaping (Value) -> T) -> _Heard<T> { no() }
}
extension Gesture where Value: Equatable { func onChanged(_ a: @escaping (Value) -> Void) -> _Heard<Value> { no() } }
struct SimultaneousGesture<A: Gesture, B: Gesture>: _PlainGesture { struct Value { var first: A.Value?, second: B.Value? }; init(_ a: A, _ b: B) {} }
struct SequenceGesture<A: Gesture, B: Gesture>: _PlainGesture { enum Value { case first(A.Value), second(A.Value, B.Value?) }; init(_ a: A, _ b: B) {} }
struct ExclusiveGesture<A: Gesture, B: Gesture>: _PlainGesture { enum Value { case first(A.Value), second(B.Value) }; init(_ a: A, _ b: B) {} }
struct DragGesture: _PlainGesture { struct Value: Equatable, Sendable { var time: Date { no() }; var location: CGPoint { no() }; var startLocation: CGPoint { no() }; var translation: CGSize { no() }; var velocity: CGSize { no() }; var predictedEndLocation: CGPoint { no() }; var predictedEndTranslation: CGSize { no() } }; nonisolated init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol = .local) {} }
struct TapGesture: _PlainGesture { typealias Value = Void; nonisolated init(count: Int = 1) {} }
struct SpatialTapGesture: _PlainGesture { struct Value: Equatable, Sendable { var location: CGPoint { no() } }; nonisolated init(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local) {} }
struct LongPressGesture: _PlainGesture { typealias Value = Bool; nonisolated init(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10) {} }
struct MagnifyGesture: _PlainGesture { struct Value: Equatable, Sendable { var magnification: CGFloat { 0 }; var velocity: CGFloat { 0 }; var startAnchor: UnitPoint { no() }; var startLocation: CGPoint { no() } }; nonisolated init(minimumScaleDelta: CGFloat = 0.01) {} }
struct RotateGesture: _PlainGesture { struct Value: Equatable, Sendable { var rotation: Angle { no() } }; nonisolated init(minimumAngleDelta: Angle = .degrees(1)) {} }
struct GestureMask: OptionSet, Sendable { let rawValue: UInt32; static let none = Self([]), gesture = Self(rawValue: 1), subviews = Self(rawValue: 2), all = Self(rawValue: 3) }
enum HoverPhase: Equatable, Sendable { case active(CGPoint), ended }
struct HoverEffect { static let automatic = Self(), highlight = Self(), lift = Self() }

// MARK: Views of UIKit in it

struct UIViewRepresentableContext<R: UIViewRepresentable> { var coordinator: R.Coordinator { no() }; var transaction: Transaction { no() }; var environment: EnvironmentValues { no() }; @preconcurrency @MainActor func animate(changes: () -> Void, completion: (() -> Void)? = nil) {} }
@MainActor @preconcurrency protocol UIViewRepresentable: View where Body == Never { associatedtype UIViewType: UIView; associatedtype Coordinator = Void; typealias Context = UIViewRepresentableContext<Self>; func makeUIView(context: Context) -> UIViewType; func updateUIView(_ v: UIViewType, context: Context); static func dismantleUIView(_ v: UIViewType, coordinator: Coordinator); func makeCoordinator() -> Coordinator; func sizeThatFits(_ p: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize? }
extension UIViewRepresentable { var body: Never { fatalError() }; static func dismantleUIView(_ v: UIViewType, coordinator: Coordinator) {}; func sizeThatFits(_ p: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize? { nil } }
extension UIViewRepresentable where Coordinator == Void { func makeCoordinator() {} }
struct UIViewControllerRepresentableContext<R: UIViewControllerRepresentable> { var coordinator: R.Coordinator { no() }; var transaction: Transaction { no() }; var environment: EnvironmentValues { no() } }
@MainActor @preconcurrency protocol UIViewControllerRepresentable: View where Body == Never { associatedtype UIViewControllerType: UIViewController; associatedtype Coordinator = Void; typealias Context = UIViewControllerRepresentableContext<Self>; func makeUIViewController(context: Context) -> UIViewControllerType; func updateUIViewController(_ v: UIViewControllerType, context: Context); static func dismantleUIViewController(_ v: UIViewControllerType, coordinator: Coordinator); func makeCoordinator() -> Coordinator; func sizeThatFits(_ p: ProposedViewSize, uiViewController: UIViewControllerType, context: Context) -> CGSize? }
extension UIViewControllerRepresentable { var body: Never { fatalError() }; static func dismantleUIViewController(_ v: UIViewControllerType, coordinator: Coordinator) {}; func sizeThatFits(_ p: ProposedViewSize, uiViewController: UIViewControllerType, context: Context) -> CGSize? { nil } }
extension UIViewControllerRepresentable where Coordinator == Void { func makeCoordinator() {} }
struct CoordinateSpaceConverter { var localLocation: CGPoint { no() }; func location(in: some CoordinateSpaceProtocol) -> CGPoint { no() }; func translation(in: some CoordinateSpaceProtocol) -> CGPoint? { nil }; func velocity(in: some CoordinateSpaceProtocol) -> CGPoint? { nil }; var localTranslation: CGPoint? { nil }; var localVelocity: CGPoint? { nil } }
struct UIGestureRecognizerRepresentableContext<R: UIGestureRecognizerRepresentable> { var coordinator: R.Coordinator { no() }; var converter: CoordinateSpaceConverter { no() }; var environment: EnvironmentValues { no() } }
@MainActor @preconcurrency protocol UIGestureRecognizerRepresentable: Gesture where Body == Never, Value == Void { associatedtype UIGestureRecognizerType: UIGestureRecognizer; associatedtype Coordinator = Void; typealias Context = UIGestureRecognizerRepresentableContext<Self>; func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizerType; func updateUIGestureRecognizer(_ g: UIGestureRecognizerType, context: Context); func handleUIGestureRecognizerAction(_ g: UIGestureRecognizerType, context: Context); func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator }
extension UIGestureRecognizerRepresentable { var body: Never { fatalError() }; func updateUIGestureRecognizer(_ g: UIGestureRecognizerType, context: Context) {}; func handleUIGestureRecognizerAction(_ g: UIGestureRecognizerType, context: Context) {} }
extension UIGestureRecognizerRepresentable where Coordinator == Void { func makeCoordinator(converter: CoordinateSpaceConverter) {} }
class UIHostingController<C: View>: UIViewController { init(rootView: C) { super.init(nibName: nil, bundle: nil) }; required init?(coder: NSCoder) { nil }; var rootView: C { get { no() } set {} }; var sizingOptions: UIHostingControllerSizingOptions = []; var safeAreaRegions: SafeAreaRegions = []; func sizeThatFits(in: CGSize) -> CGSize { no() } }
struct UIHostingControllerSizingOptions: OptionSet { let rawValue: Int; static let intrinsicContentSize = Self(rawValue: 1), preferredContentSize = Self(rawValue: 2) }
struct UIHostingConfiguration<C: View>: UIContentConfiguration { init(@ViewBuilder content: () -> C) {}; func margins(_ e: Edge.Set = .all, _ l: CGFloat) -> Self { self }; func background<S: ShapeStyle>(_ s: S) -> Self { self } }
struct SafeAreaRegions: OptionSet, Sendable { let rawValue: UInt; static let all = Self(rawValue: 7), container = Self(rawValue: 1), keyboard = Self(rawValue: 2) }
struct PhotosPickerItem: Equatable, Hashable, Sendable { func loadTransferable<T>(type: T.Type) async throws -> T? { nil }; var supportedContentTypes: [UTType] { no() }; var itemIdentifier: String? { nil } }
struct PHPickerFilter { static let images = Self(), videos = Self(); static func any(of: [PHPickerFilter]) -> Self { no() } }
enum PhotosPickerSelectionBehavior { case `default`, ordered, continuous, continuousAndOrdered }
struct SignInWithAppleButton: _Plain { struct Style { static let black = Self(), white = Self(), whiteOutline = Self() }; enum Label { case signIn, `continue`, signUp }; init(_ l: Label = .signIn, onRequest: @escaping (ASAuthorizationAppleIDRequest) -> Void, onCompletion: @escaping (Result<ASAuthorization, any Error>) -> Void) {} }

// MARK: What can be said of every view

struct AccessibilityTraits: OptionSet, Sendable { let rawValue: Int; static let isButton = Self(rawValue: 1), isHeader = Self(rawValue: 2), isSelected = Self(rawValue: 4), isImage = Self(rawValue: 8), isModal = Self(rawValue: 16), isLink = Self(rawValue: 32), isStaticText = Self(rawValue: 64), isToggle = Self(rawValue: 128), updatesFrequently = Self(rawValue: 256), playsSound = Self(rawValue: 512), isSearchField = Self(rawValue: 1024) }
struct AccessibilityChildBehavior: Hashable { static let ignore = Self(), contain = Self(), combine = Self() }
struct AccessibilityActionKind: Equatable { static let `default` = Self(), escape = Self(), magicTap = Self() }
enum AccessibilityAdjustmentDirection { case increment, decrement }
struct AccessibilityNotification { struct Announcement { init(_ s: String) {}; init(_ s: LocalizedStringKey) {}; func post() {} }; struct ScreenChanged { init() {}; func post() {} }; struct LayoutChanged { init() {}; func post() {} } }
struct ScrollDismissesKeyboardMode { static let automatic = Self(), immediately = Self(), interactively = Self(), never = Self() }
struct ScrollIndicatorVisibility { static let automatic = Self(), visible = Self(), hidden = Self(), never = Self() }
struct ScrollBounceBehavior { static let automatic = Self(), always = Self(), basedOnSize = Self() }
struct ContentMarginPlacement { static let automatic = Self(), scrollContent = Self(), scrollIndicators = Self() }
struct SubmitLabel { static let done = Self(), go = Self(), send = Self(), join = Self(), search = Self(), next = Self(), `return` = Self(), `continue` = Self() }
struct TextInputAutocapitalization { static let never = Self(), words = Self(), sentences = Self(), characters = Self() }
struct KeyEquivalent { init(_ c: Character) {}; static let `return` = Self("a"), escape = Self("a"), delete = Self("a"), space = Self("a"), tab = Self("a"), leftArrow = Self("a"), rightArrow = Self("a"), upArrow = Self("a"), downArrow = Self("a") }
extension KeyEquivalent: ExpressibleByExtendedGraphemeClusterLiteral { init(extendedGraphemeClusterLiteral: Character) {} }
struct EventModifiers: OptionSet, Sendable { let rawValue: Int; static let command = Self(rawValue: 1), shift = Self(rawValue: 2), option = Self(rawValue: 4), control = Self(rawValue: 8), all = Self(rawValue: 15) }
struct KeyboardShortcut: Hashable { static let defaultAction = Self(), cancelAction = Self() }
struct KeyPress { enum Result { case handled, ignored }; var key: KeyEquivalent { no() } }
struct MatchedGeometryProperties: OptionSet, Sendable { let rawValue: UInt32; static let frame = Self(rawValue: 3), position = Self(rawValue: 1), size = Self(rawValue: 2) }
struct NavigationTransition { static func zoom(sourceID: some Hashable, in: Namespace.ID) -> Self { no() }; static let automatic = Self() }
struct SearchFieldPlacement { static let automatic = Self(), toolbar = Self(), sidebar = Self(); struct NavigationBarDrawerDisplayMode { static let always = Self(), automatic = Self() }; static func navigationBarDrawer(displayMode: NavigationBarDrawerDisplayMode) -> Self { no() } }
protocol ListStyle {}
struct _AnyListStyle: ListStyle {}
extension ListStyle where Self == _AnyListStyle { static var plain: Self { no() }; static var insetGrouped: Self { no() }; static var grouped: Self { no() }; static var inset: Self { no() }; static var sidebar: Self { no() }; static var automatic: Self { no() } }
protocol FormStyle {}
struct _AnyFormStyle: FormStyle {}
extension FormStyle where Self == _AnyFormStyle { static var grouped: Self { no() }; static var columns: Self { no() } }
struct ListSectionSpacing { static let `default` = Self(), compact = Self(); static func custom(_ s: CGFloat) -> Self { no() } }
struct ContentTransition: Equatable, Sendable { static let identity = Self(), opacity = Self(), interpolate = Self(), symbolEffect = Self(); static func numericText(countsDown: Bool = false) -> Self { no() }; static func numericText(value: Double) -> Self { no() } }
struct SymbolEffectOptions { static let `default` = Self(), repeating = Self(), nonRepeating = Self(); static func `repeat`(_ n: Int) -> Self { no() } }
struct _Symbol { static let pulse = Self(), bounce = Self(), variableColor = Self(), scale = Self(), replace = Self(), rotate = Self(), breathe = Self(), wiggle = Self() }
struct AnyPublisherOf<T> {}
extension NotificationCenter { func publisher(for: Notification.Name, object: AnyObject? = nil) -> AnyPublisherOf<Notification> { no() } }
struct ScrollTargetBehaviorAny { static let paging = Self(), viewAligned = Self() }
struct ScrollTransitionPhase { var value: Double { 0 }; var isIdentity: Bool { no() } }
struct EmptyVisualEffect {}
protocol VisualEffect {}
extension EmptyVisualEffect: VisualEffect {}
extension VisualEffect { func offset(x: CGFloat = 0, y: CGFloat = 0) -> some VisualEffect { self }; func offset(_ s: CGSize) -> some VisualEffect { self }; func opacity(_ o: Double) -> some VisualEffect { self }; func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some VisualEffect { self }; func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some VisualEffect { self }; func blur(radius: CGFloat, opaque: Bool = false) -> some VisualEffect { self }; func rotationEffect(_ a: Angle, anchor: UnitPoint = .center) -> some VisualEffect { self } }
extension View {
    nonisolated func modifier<T: ViewModifier>(_ m: T) -> ModifiedContent<Self, T> { no() }
    nonisolated func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    nonisolated func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    nonisolated func padding(_ i: EdgeInsets) -> some View { self }
    nonisolated func padding(_ e: Edge.Set = .all, _ l: CGFloat? = nil) -> some View { self }
    nonisolated func padding(_ l: CGFloat) -> some View { self }
    nonisolated func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
    @_disfavoredOverload nonisolated func overlay<V: View>(_ v: V, alignment: Alignment = .center) -> some View { self }
    nonisolated func overlay<S: ShapeStyle>(_ s: S, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { self }
    nonisolated func overlay<S: ShapeStyle, T: Shape>(_ s: S, in: T, fillStyle: FillStyle = FillStyle()) -> some View { self }
    nonisolated func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
    @_disfavoredOverload nonisolated func background<V: View>(_ v: V, alignment: Alignment = .center) -> some View { self }
    nonisolated func background<S: ShapeStyle>(_ s: S, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { self }
    nonisolated func background<S: ShapeStyle, T: Shape>(_ s: S, in: T, fillStyle: FillStyle = FillStyle()) -> some View { self }
    nonisolated func background(ignoresSafeAreaEdges: Edge.Set = .all) -> some View { self }
    nonisolated func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping (V, V) -> Void) -> some View { self }
    nonisolated func onChange<V: Equatable>(of: V, initial: Bool = false, _ a: @escaping () -> Void) -> some View { self }
    nonisolated func onAppear(perform: (() -> Void)? = nil) -> some View { self }
    nonisolated func onDisappear(perform: (() -> Void)? = nil) -> some View { self }
    nonisolated func task(priority: TaskPriority = .userInitiated, @_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { self }
    nonisolated func task<T: Equatable>(id: T, priority: TaskPriority = .userInitiated, @_inheritActorContext _ a: @escaping @Sendable () async -> Void) -> some View { self }
    nonisolated func onReceive<T>(_ p: AnyPublisherOf<T>, perform: @escaping (T) -> Void) -> some View { self }
    nonisolated func onGeometryChange<T: Equatable & Sendable>(for: T.Type, of: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (T) -> Void) -> some View { self }
    nonisolated func onGeometryChange<T: Equatable & Sendable>(for: T.Type, of: @escaping @Sendable (GeometryProxy) -> T, action: @escaping (T, T) -> Void) -> some View { self }
    nonisolated func onScrollGeometryChange<T: Equatable>(for: T.Type, of: @escaping (ScrollGeometry) -> T, action: @escaping (T, T) -> Void) -> some View { self }
    nonisolated func onScrollPhaseChange(_ a: @escaping (ScrollPhase, ScrollPhase) -> Void) -> some View { self }
    nonisolated func onScrollPhaseChange(_ a: @escaping (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void) -> some View { self }
    nonisolated func onScrollVisibilityChange(threshold: Double = 0.5, _ a: @escaping (Bool) -> Void) -> some View { self }
    nonisolated func buttonStyle<S: ButtonStyle>(_ s: S) -> some View { self }
    nonisolated func buttonStyle<S: PrimitiveButtonStyle>(_ s: S) -> some View { self }
    nonisolated func labelStyle<S: LabelStyle>(_ s: S) -> some View { self }
    nonisolated func toggleStyle<S: ToggleStyle>(_ s: S) -> some View { self }
    nonisolated func pickerStyle<S: PickerStyle>(_ s: S) -> some View { self }
    nonisolated func textFieldStyle<S: TextFieldStyle>(_ s: S) -> some View { self }
    nonisolated func progressViewStyle<S: ProgressViewStyle>(_ s: S) -> some View { self }
    nonisolated func listStyle<S: ListStyle>(_ s: S) -> some View { self }
    nonisolated func formStyle<S: FormStyle>(_ s: S) -> some View { self }
    nonisolated func menuStyle(_ s: _AnyButtonStyle) -> some View { self }
    nonisolated func menuOrder(_ s: MenuOrder) -> some View { self }
    nonisolated func menuIndicator(_ s: Visibility) -> some View { self }
    nonisolated func menuActionDismissBehavior(_ s: MenuActionDismissBehavior) -> some View { self }
    nonisolated func contentShape<S: Shape>(_ s: S, eoFill: Bool = false) -> some View { self }
    nonisolated func contentShape<S: Shape>(_ k: ContentShapeKinds, _ s: S, eoFill: Bool = false) -> some View { self }
    nonisolated func clipShape<S: Shape>(_ s: S, style: FillStyle = FillStyle()) -> some View { self }
    nonisolated func clipped(antialiased: Bool = false) -> some View { self }
    nonisolated func cornerRadius(_ r: CGFloat) -> some View { self }
    nonisolated func mask<M: View>(alignment: Alignment = .center, @ViewBuilder _ m: () -> M) -> some View { self }
    nonisolated func mask<M: View>(_ m: M) -> some View { self }
    nonisolated func compositingGroup() -> some View { self }
    nonisolated func drawingGroup(opaque: Bool = false) -> some View { self }
    nonisolated func blendMode(_ m: BlendMode) -> some View { self }
    nonisolated func luminanceToAlpha() -> some View { self }
    nonisolated func colorMultiply(_ c: Color) -> some View { self }
    nonisolated func colorInvert() -> some View { self }
    nonisolated func saturation(_ a: Double) -> some View { self }
    nonisolated func brightness(_ a: Double) -> some View { self }
    nonisolated func contrast(_ a: Double) -> some View { self }
    nonisolated func blur(radius: CGFloat, opaque: Bool = false) -> some View { self }
    nonisolated func opacity(_ o: Double) -> some View { self }
    nonisolated func shadow(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    nonisolated func hidden() -> some View { self }
    nonisolated func offset(_ s: CGSize) -> some View { self }
    nonisolated func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    nonisolated func position(_ p: CGPoint) -> some View { self }
    nonisolated func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    nonisolated func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { self }
    nonisolated func scaleEffect(_ s: CGSize, anchor: UnitPoint = .center) -> some View { self }
    nonisolated func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { self }
    nonisolated func rotationEffect(_ a: Angle, anchor: UnitPoint = .center) -> some View { self }
    nonisolated func rotation3DEffect(_ a: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some View { self }
    nonisolated func transformEffect(_ t: CGAffineTransform) -> some View { self }
    nonisolated func flipsForRightToLeftLayoutDirection(_ b: Bool) -> some View { self }
    nonisolated func zIndex(_ z: Double) -> some View { self }
    nonisolated func layoutPriority(_ z: Double) -> some View { self }
    nonisolated func layoutValue<K: LayoutValueKey>(key: K.Type, value: K.Value) -> some View { self }
    nonisolated func containerValue<V>(_ k: WritableKeyPath<ContainerValues, V>, _ v: V) -> some View { self }
    nonisolated func containerRelativeFrame(_ a: Axis.Set, alignment: Alignment = .center) -> some View { self }
    nonisolated func containerShape<T: InsettableShape>(_ s: T) -> some View { self }
    nonisolated func alignmentGuide(_ g: HorizontalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View { self }
    nonisolated func alignmentGuide(_ g: VerticalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View { self }
    nonisolated func fixedSize() -> some View { self }
    nonisolated func fixedSize(horizontal: Bool, vertical: Bool) -> some View { self }
    nonisolated func aspectRatio(_ r: CGFloat? = nil, contentMode: ContentMode) -> some View { self }
    nonisolated func aspectRatio(_ r: CGSize, contentMode: ContentMode) -> some View { self }
    nonisolated func scaledToFit() -> some View { self }
    nonisolated func scaledToFill() -> some View { self }
    nonisolated func ignoresSafeArea(_ r: SafeAreaRegions = .all, edges: Edge.Set = .all) -> some View { self }
    nonisolated func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { self }
    nonisolated func safeAreaInset<V: View>(edge: HorizontalEdge, alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { self }
    nonisolated func safeAreaPadding(_ e: Edge.Set = .all, _ l: CGFloat? = nil) -> some View { self }
    nonisolated func safeAreaBar<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View { self }
    nonisolated func animation(_ a: Animation?, value: some Equatable) -> some View { self }
    nonisolated func animation<V: View>(_ a: Animation?, @ViewBuilder body: (_PlainContent) -> V) -> some View { self }
    nonisolated func transaction(_ t: @escaping (inout Transaction) -> Void) -> some View { self }
    nonisolated func transaction(value: some Equatable, _ t: @escaping (inout Transaction) -> Void) -> some View { self }
    nonisolated func transition(_ t: AnyTransition) -> some View { self }
    nonisolated func contentTransition(_ t: ContentTransition) -> some View { self }
    nonisolated func symbolEffect(_ e: _Symbol, options: SymbolEffectOptions = .default, isActive: Bool = true) -> some View { self }
    nonisolated func symbolEffect<V: Equatable>(_ e: _Symbol, options: SymbolEffectOptions = .default, value: V) -> some View { self }
    nonisolated func symbolVariant(_ v: SymbolVariants) -> some View { self }
    nonisolated func symbolRenderingMode(_ m: SymbolRenderingMode?) -> some View { self }
    nonisolated func matchedGeometryEffect<I: Hashable>(id: I, in: Namespace.ID, properties: MatchedGeometryProperties = .frame, anchor: UnitPoint = .center, isSource: Bool = true) -> some View { self }
    nonisolated func matchedTransitionSource(id: some Hashable, in: Namespace.ID) -> some View { self }
    nonisolated func navigationTransition(_ t: NavigationTransition) -> some View { self }
    nonisolated func geometryGroup() -> some View { self }
    nonisolated func visualEffect(_ e: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> some VisualEffect) -> some View { self }
    nonisolated func scrollTransition(_ e: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect) -> some View { self }
    nonisolated func keyframeAnimator<V>(initialValue: V, repeating: Bool = true, @ViewBuilder content: @escaping @Sendable (_PlainContent, V) -> some View, @KeyframesBuilder<V> keyframes: @escaping (V) -> [any Keyframes]) -> some View { self }
    nonisolated func keyframeAnimator<V>(initialValue: V, trigger: some Equatable, @ViewBuilder content: @escaping @Sendable (_PlainContent, V) -> some View, @KeyframesBuilder<V> keyframes: @escaping (V) -> [any Keyframes]) -> some View { self }
    nonisolated func phaseAnimator<P: Equatable>(_ p: some Sequence<P>, @ViewBuilder content: @escaping (_PlainContent, P) -> some View, animation: @escaping (P) -> Animation? = { _ in .default }) -> some View { self }
    nonisolated func phaseAnimator<P: Equatable>(_ p: some Sequence<P>, trigger: some Equatable, @ViewBuilder content: @escaping (_PlainContent, P) -> some View, animation: @escaping (P) -> Animation? = { _ in .default }) -> some View { self }
    nonisolated func font(_ f: Font?) -> some View { self }
    nonisolated func fontWeight(_ w: Font.Weight?) -> some View { self }
    nonisolated func fontDesign(_ w: Font.Design?) -> some View { self }
    nonisolated func bold(_ b: Bool = true) -> some View { self }
    nonisolated func italic(_ b: Bool = true) -> some View { self }
    nonisolated func underline(_ b: Bool = true, color: Color? = nil) -> some View { self }
    nonisolated func strikethrough(_ b: Bool = true, color: Color? = nil) -> some View { self }
    nonisolated func monospaced(_ b: Bool = true) -> some View { self }
    nonisolated func monospacedDigit() -> some View { self }
    nonisolated func kerning(_ k: CGFloat) -> some View { self }
    nonisolated func tracking(_ k: CGFloat) -> some View { self }
    nonisolated func textCase(_ c: Text.Case?) -> some View { self }
    nonisolated func textSelection(_ c: _TextSelectability) -> some View { self }
    nonisolated func lineLimit(_ n: Int?) -> some View { self }
    nonisolated func lineLimit(_ n: Int, reservesSpace: Bool) -> some View { self }
    nonisolated func lineLimit(_ n: ClosedRange<Int>) -> some View { self }
    nonisolated func lineLimit(_ n: PartialRangeFrom<Int>) -> some View { self }
    nonisolated func lineLimit(_ n: PartialRangeThrough<Int>) -> some View { self }
    nonisolated func lineSpacing(_ s: CGFloat) -> some View { self }
    nonisolated func truncationMode(_ m: Text.TruncationMode) -> some View { self }
    nonisolated func allowsTightening(_ b: Bool) -> some View { self }
    nonisolated func minimumScaleFactor(_ f: CGFloat) -> some View { self }
    nonisolated func multilineTextAlignment(_ a: TextAlignment) -> some View { self }
    nonisolated func foregroundStyle<S: ShapeStyle>(_ s: S) -> some View { self }
    nonisolated func foregroundStyle<S: ShapeStyle, T: ShapeStyle>(_ s: S, _ t: T) -> some View { self }
    nonisolated func foregroundColor(_ c: Color?) -> some View { self }
    nonisolated func backgroundStyle<S: ShapeStyle>(_ s: S) -> some View { self }
    nonisolated func tint(_ c: Color?) -> some View { self }
    nonisolated func tint<S: ShapeStyle>(_ c: S?) -> some View { self }
    nonisolated func accentColor(_ c: Color?) -> some View { self }
    nonisolated func imageScale(_ s: Image.Scale) -> some View { self }
    nonisolated func controlSize(_ s: ControlSize) -> some View { self }
    nonisolated func dynamicTypeSize(_ s: DynamicTypeSize) -> some View { self }
    nonisolated func dynamicTypeSize<R: RangeExpression>(_ s: R) -> some View where R.Bound == DynamicTypeSize { self }
    nonisolated func disabled(_ b: Bool) -> some View { self }
    nonisolated func buttonRepeatBehavior(_ b: ButtonRepeatBehavior) -> some View { self }
    nonisolated func allowsHitTesting(_ b: Bool) -> some View { self }
    nonisolated func id<I: Hashable>(_ i: I) -> some View { self }
    nonisolated func tag<V: Hashable>(_ v: V, includeOptional: Bool = true) -> some View { self }
    nonisolated func environment<V>(_ k: WritableKeyPath<EnvironmentValues, V>, _ v: V) -> some View { self }
    nonisolated func environment<T: AnyObject & Observable>(_ o: T?) -> some View { self }
    nonisolated func transformEnvironment<V>(_ k: WritableKeyPath<EnvironmentValues, V>, transform: @escaping (inout V) -> Void) -> some View { self }
    nonisolated func preference<K: PreferenceKey>(key: K.Type = K.self, value: K.Value) -> some View { self }
    nonisolated func onPreferenceChange<K: PreferenceKey>(_ k: K.Type = K.self, perform: @escaping @Sendable (K.Value) -> Void) -> some View where K.Value: Equatable { self }
    nonisolated func anchorPreference<A, K: PreferenceKey>(key: K.Type = K.self, value: Anchor<A>.Source, transform: @escaping (Anchor<A>) -> K.Value) -> some View { self }
    nonisolated func overlayPreferenceValue<K: PreferenceKey, V: View>(_ k: K.Type = K.self, alignment: Alignment = .center, @ViewBuilder _ t: @escaping (K.Value) -> V) -> some View { self }
    nonisolated func backgroundPreferenceValue<K: PreferenceKey, V: View>(_ k: K.Type = K.self, alignment: Alignment = .center, @ViewBuilder _ t: @escaping (K.Value) -> V) -> some View { self }
    nonisolated func coordinateSpace(_ n: NamedCoordinateSpace) -> some View { self }
    nonisolated func coordinateSpace<T: Hashable>(name: T) -> some View { self }
    nonisolated func gesture<G: Gesture>(_ g: G, including: GestureMask = .all) -> some View { self }
    nonisolated func gesture<G: Gesture>(_ g: G, isEnabled: Bool) -> some View { self }
    nonisolated func gesture<G: UIGestureRecognizerRepresentable>(_ g: G) -> some View { self }
    nonisolated func simultaneousGesture<G: Gesture>(_ g: G, including: GestureMask = .all) -> some View { self }
    nonisolated func simultaneousGesture<G: Gesture>(_ g: G, isEnabled: Bool) -> some View { self }
    nonisolated func highPriorityGesture<G: Gesture>(_ g: G, including: GestureMask = .all) -> some View { self }
    nonisolated func highPriorityGesture<G: Gesture>(_ g: G, isEnabled: Bool) -> some View { self }
    nonisolated func onTapGesture(count: Int = 1, perform: @escaping () -> Void) -> some View { self }
    nonisolated func onTapGesture(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol, perform: @escaping (CGPoint) -> Void) -> some View { self }
    nonisolated func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, perform: @escaping () -> Void, onPressingChanged: ((Bool) -> Void)? = nil) -> some View { self }
    nonisolated func onContinuousHover(coordinateSpace: some CoordinateSpaceProtocol = .local, perform: @escaping (HoverPhase) -> Void) -> some View { self }
    nonisolated func onHover(perform: @escaping (Bool) -> Void) -> some View { self }
    nonisolated func hoverEffect(_ e: HoverEffect = .automatic) -> some View { self }
    nonisolated func hoverEffect(_ e: HoverEffect = .automatic, isEnabled: Bool) -> some View { self }
    nonisolated func hoverEffectDisabled(_ b: Bool = true) -> some View { self }
    nonisolated func defersSystemGestures(on: Edge.Set) -> some View { self }
    nonisolated func persistentSystemOverlays(_ v: Visibility) -> some View { self }
    nonisolated func statusBarHidden(_ b: Bool = true) -> some View { self }
    nonisolated func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T) -> some View { self }
    nonisolated func sensoryFeedback<T: Equatable>(_ f: SensoryFeedback, trigger: T, condition: @escaping (T, T) -> Bool) -> some View { self }
    nonisolated func sensoryFeedback<T: Equatable>(trigger: T, _ f: @escaping (T, T) -> SensoryFeedback?) -> some View { self }
    nonisolated func sensoryFeedback<T: Equatable>(trigger: T, _ f: @escaping () -> SensoryFeedback?) -> some View { self }
    nonisolated func draggable<T: Transferable>(_ p: @autoclosure @escaping () -> T) -> some View { self }
    nonisolated func draggable<V: View, T: Transferable>(_ p: @autoclosure @escaping () -> T, @ViewBuilder preview: () -> V) -> some View { self }
    nonisolated func dropDestination<T: Transferable>(for: T.Type = T.self, action: @escaping ([T], CGPoint) -> Bool, isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View { self }
    nonisolated func onDrag(_ d: @escaping () -> NSItemProvider) -> some View { self }
    nonisolated func onDrop(of: [UTType], isTargeted: Binding<Bool>?, perform: @escaping ([NSItemProvider]) -> Bool) -> some View { self }
    nonisolated func onDrop(of: [UTType], isTargeted: Binding<Bool>?, perform: @escaping ([NSItemProvider], CGPoint) -> Bool) -> some View { self }
    nonisolated func focused<V: Hashable>(_ b: FocusState<V>.Binding, equals: V) -> some View { self }
    nonisolated func focused(_ b: FocusState<Bool>.Binding) -> some View { self }
    nonisolated func focusable(_ b: Bool = true) -> some View { self }
    nonisolated func focusSection() -> some View { self }
    nonisolated func defaultFocus<V: Hashable>(_ b: FocusState<V>.Binding, _ v: V) -> some View { self }
    nonisolated func onSubmit(of: SubmitTriggers = .text, _ a: @escaping () -> Void) -> some View { self }
    nonisolated func submitLabel(_ l: SubmitLabel) -> some View { self }
    nonisolated func onKeyPress(_ k: KeyEquivalent, action: @escaping () -> KeyPress.Result) -> some View { self }
    nonisolated func keyboardShortcut(_ k: KeyEquivalent, modifiers: EventModifiers = .command) -> some View { self }
    nonisolated func keyboardShortcut(_ k: KeyboardShortcut) -> some View { self }
    nonisolated func keyboardType(_ t: UIKeyboardType) -> some View { self }
    nonisolated func textContentType(_ t: UITextContentType?) -> some View { self }
    nonisolated func textInputAutocapitalization(_ t: TextInputAutocapitalization?) -> some View { self }
    nonisolated func autocorrectionDisabled(_ b: Bool = true) -> some View { self }
    nonisolated func writingToolsBehavior(_ b: WritingToolsBehavior) -> some View { self }
    nonisolated func scrollDismissesKeyboard(_ m: ScrollDismissesKeyboardMode) -> some View { self }
    nonisolated func scrollIndicators(_ v: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View { self }
    nonisolated func scrollIndicatorsFlash(trigger: some Equatable) -> some View { self }
    nonisolated func scrollBounceBehavior(_ b: ScrollBounceBehavior, axes: Axis.Set = [.vertical]) -> some View { self }
    nonisolated func scrollDisabled(_ b: Bool) -> some View { self }
    nonisolated func scrollClipDisabled(_ b: Bool = true) -> some View { self }
    nonisolated func scrollContentBackground(_ v: Visibility) -> some View { self }
    nonisolated func scrollPosition(_ p: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View { self }
    nonisolated func scrollPosition(id: Binding<(some Hashable)?>, anchor: UnitPoint? = nil) -> some View { self }
    nonisolated func scrollTargetLayout(isEnabled: Bool = true) -> some View { self }
    nonisolated func scrollTargetBehavior(_ b: ScrollTargetBehaviorAny) -> some View { self }
    nonisolated func scrollEdgeEffectHidden(_ b: Bool = true, for: Edge.Set = .all) -> some View { self }
    nonisolated func scrollEdgeEffectStyle(_ s: ScrollEdgeEffectStyle?, for: Edge.Set) -> some View { self }
    nonisolated func defaultScrollAnchor(_ a: UnitPoint?) -> some View { self }
    nonisolated func defaultScrollAnchor(_ a: UnitPoint?, for: ScrollAnchorRole) -> some View { self }
    nonisolated func contentMargins(_ e: Edge.Set = .all, _ l: CGFloat?, for: ContentMarginPlacement = .automatic) -> some View { self }
    nonisolated func contentMargins(_ l: CGFloat, for: ContentMarginPlacement = .automatic) -> some View { self }
    nonisolated func refreshable(action: @escaping @Sendable () async -> Void) -> some View { self }
    nonisolated func listRowBackground<V: View>(_ v: V?) -> some View { self }
    nonisolated func listRowInsets(_ i: EdgeInsets?) -> some View { self }
    nonisolated func listRowSeparator(_ v: Visibility, edges: VerticalEdge.Set = .all) -> some View { self }
    nonisolated func listRowSpacing(_ s: CGFloat?) -> some View { self }
    nonisolated func listSectionSpacing(_ s: ListSectionSpacing) -> some View { self }
    nonisolated func listSectionSpacing(_ s: CGFloat) -> some View { self }
    nonisolated func listSectionSeparator(_ v: Visibility, edges: VerticalEdge.Set = .all) -> some View { self }
    nonisolated func headerProminence(_ p: Prominence) -> some View { self }
    nonisolated func swipeActions<V: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> V) -> some View { self }
    nonisolated func deleteDisabled(_ b: Bool) -> some View { self }
    nonisolated func moveDisabled(_ b: Bool) -> some View { self }
    nonisolated func labelsHidden() -> some View { self }
    nonisolated func badge(_ n: Int) -> some View { self }
    nonisolated func gridCellColumns(_ n: Int) -> some View { self }
    nonisolated func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View { self }
    nonisolated func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View { self }
    nonisolated func sheet<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { self }
    nonisolated func sheet<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { self }
    nonisolated func fullScreenCover<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { self }
    nonisolated func fullScreenCover<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { self }
    nonisolated func popover<C: View>(isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil, @ViewBuilder content: @escaping () -> C) -> some View { self }
    nonisolated func popover<I: Identifiable, C: View>(item: Binding<I?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { self }
    nonisolated func alert<A: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View { self }
    @_disfavoredOverload nonisolated func alert<S: StringProtocol, A: View>(_ k: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View { self }
    nonisolated func alert<A: View>(_ k: Text, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View { self }
    nonisolated func alert<A: View, M: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
    @_disfavoredOverload nonisolated func alert<S: StringProtocol, A: View, M: View>(_ k: S, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
    nonisolated func alert<A: View, M: View>(_ k: Text, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
    nonisolated func alert<A: View, T>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A) -> some View { self }
    nonisolated func alert<A: View, M: View, T>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { self }
    nonisolated func alert<A: View, M: View, T>(_ k: Text, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { self }
    @_disfavoredOverload nonisolated func alert<S: StringProtocol, A: View, M: View, T>(_ k: S, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { self }
    nonisolated func confirmationDialog<A: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View { self }
    nonisolated func confirmationDialog<A: View>(_ k: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View { self }
    nonisolated func confirmationDialog<A: View, M: View>(_ k: Text, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
    @_disfavoredOverload nonisolated func confirmationDialog<S: StringProtocol, A: View>(_ k: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View { self }
    @_disfavoredOverload nonisolated func confirmationDialog<S: StringProtocol, A: View, M: View>(_ k: S, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
    nonisolated func alert<A: View, T>(_ k: Text, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A) -> some View { self }
    @_disfavoredOverload nonisolated func alert<S: StringProtocol, A: View, T>(_ k: S, isPresented: Binding<Bool>, presenting: T?, @ViewBuilder actions: (T) -> A) -> some View { self }
    nonisolated func presentationBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
    nonisolated func buttonBorderShape(_ s: ButtonBorderShape) -> some View { self }
    nonisolated func transformAnchorPreference<A, K: PreferenceKey>(key: K.Type = K.self, value: Anchor<A>.Source, transform: @escaping (inout K.Value, Anchor<A>) -> Void) -> some View { self }
    nonisolated func transformPreference<K: PreferenceKey>(_ k: K.Type = K.self, _ t: @escaping (inout K.Value) -> Void) -> some View { self }
    nonisolated func confirmationDialog<A: View, M: View>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { self }
    nonisolated func confirmationDialog<A: View, T>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting: T?, @ViewBuilder actions: (T) -> A) -> some View { self }
    nonisolated func confirmationDialog<A: View, M: View, T>(_ k: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, presenting: T?, @ViewBuilder actions: (T) -> A, @ViewBuilder message: (T) -> M) -> some View { self }
    nonisolated func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some View { self }
    nonisolated func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> some View { self }
    nonisolated func presentationDetents(_ d: Set<PresentationDetent>) -> some View { self }
    nonisolated func presentationDetents(_ d: Set<PresentationDetent>, selection: Binding<PresentationDetent>) -> some View { self }
    nonisolated func presentationDragIndicator(_ v: Visibility) -> some View { self }
    nonisolated func presentationBackground<S: ShapeStyle>(_ s: S) -> some View { self }
    nonisolated func presentationCornerRadius(_ r: CGFloat?) -> some View { self }
    nonisolated func presentationSizing(_ s: PresentationSizingAny) -> some View { self }
    nonisolated func presentationCompactAdaptation(_ a: PresentationAdaptation) -> some View { self }
    nonisolated func presentationCompactAdaptation(horizontal: PresentationAdaptation, vertical: PresentationAdaptation) -> some View { self }
    nonisolated func presentationBackgroundInteraction(_ a: PresentationBackgroundInteraction) -> some View { self }
    nonisolated func presentationContentInteraction(_ a: PresentationContentInteraction) -> some View { self }
    nonisolated func interactiveDismissDisabled(_ b: Bool = true) -> some View { self }
    nonisolated func navigationTitle(_ k: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload nonisolated func navigationTitle<S: StringProtocol>(_ k: S) -> some View { self }
    nonisolated func navigationTitle(_ k: Text) -> some View { self }
    @_disfavoredOverload nonisolated func navigationTitle(_ k: LocalizedStringResource) -> some View { self }
    nonisolated func navigationBarTitleDisplayMode(_ m: NavigationBarItem.TitleDisplayMode) -> some View { self }
    nonisolated func navigationBarBackButtonHidden(_ b: Bool = true) -> some View { self }
    nonisolated func navigationDestination<D: Hashable, C: View>(for: D.Type, @ViewBuilder destination: @escaping (D) -> C) -> some View { self }
    nonisolated func navigationDestination<C: View>(isPresented: Binding<Bool>, @ViewBuilder destination: () -> C) -> some View { self }
    nonisolated func navigationDestination<D: Hashable, C: View>(item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C) -> some View { self }
    @_disfavoredOverload nonisolated func toolbar<C: View>(@ViewBuilder content: () -> C) -> some View { self }
    nonisolated func toolbar<C: ToolbarContent>(@ToolbarContentBuilder content: () -> C) -> some View { self }
    nonisolated func toolbar(_ v: Visibility, for: ToolbarPlacement...) -> some View { self }
    nonisolated func toolbar(removing: ToolbarDefaultItemKind?) -> some View { self }
    nonisolated func toolbarVisibility(_ v: Visibility, for: ToolbarPlacement...) -> some View { self }
    nonisolated func toolbarBackground<S: ShapeStyle>(_ s: S, for: ToolbarPlacement...) -> some View { self }
    nonisolated func toolbarBackground(_ v: Visibility, for: ToolbarPlacement...) -> some View { self }
    nonisolated func toolbarBackgroundVisibility(_ v: Visibility, for: ToolbarPlacement...) -> some View { self }
    nonisolated func toolbarColorScheme(_ v: ColorScheme?, for: ToolbarPlacement...) -> some View { self }
    nonisolated func toolbarTitleDisplayMode(_ m: ToolbarTitleDisplayMode) -> some View { self }
    nonisolated func preferredColorScheme(_ c: ColorScheme?) -> some View { self }
    nonisolated func colorScheme(_ c: ColorScheme) -> some View { self }
    nonisolated func glassEffect(_ g: Glass = .regular, in: some Shape = Capsule()) -> some View { self }
    nonisolated func glassEffect(_ g: Glass = .regular, in: some Shape, isEnabled: Bool) -> some View { self }
    nonisolated func glassEffectID(_ i: (some Hashable & Sendable)?, in: Namespace.ID) -> some View { self }
    nonisolated func glassEffectTransition(_ t: GlassEffectTransition) -> some View { self }
    nonisolated func onOpenURL(perform: @escaping (URL) -> Void) -> some View { self }
    nonisolated func onContinueUserActivity(_ t: String, perform: @escaping (Int) -> Void) -> some View { self }
    nonisolated func handlesExternalEvents(preferring: Set<String>, allowing: Set<String>) -> some View { self }
    nonisolated func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], allowsMultipleSelection: Bool, onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View { self }
    nonisolated func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View { self }
    nonisolated func fileMover(isPresented: Binding<Bool>, file: URL?, onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View { self }
    nonisolated func fileMover(isPresented: Binding<Bool>, files: [URL], onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View { self }
    nonisolated func fileExporter<D>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String? = nil, onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View { self }
    nonisolated func quickLookPreview(_ u: Binding<URL?>) -> some View { self }
    nonisolated func quickLookPreview(_ u: Binding<URL?>, in: [URL]) -> some View { self }
    nonisolated func photosPicker(isPresented: Binding<Bool>, selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching: PHPickerFilter? = nil) -> some View { self }
    nonisolated func photosPicker(isPresented: Binding<Bool>, selection: Binding<PhotosPickerItem?>, matching: PHPickerFilter? = nil) -> some View { self }
    nonisolated func signInWithAppleButtonStyle(_ s: SignInWithAppleButton.Style) -> some View { self }
    nonisolated func help(_ k: LocalizedStringKey) -> some View { self }
    nonisolated func accessibilityLabel(_ k: LocalizedStringKey) -> ModifiedContent<Self, _Spoken> { no() }
    @_disfavoredOverload nonisolated func accessibilityLabel(_ k: LocalizedStringResource) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityLabel(_ k: Text) -> ModifiedContent<Self, _Spoken> { no() }
    @_disfavoredOverload nonisolated func accessibilityLabel<S: StringProtocol>(_ k: S) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityValue(_ k: LocalizedStringKey) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityValue(_ k: Text) -> ModifiedContent<Self, _Spoken> { no() }
    @_disfavoredOverload nonisolated func accessibilityValue<S: StringProtocol>(_ k: S) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityHint(_ k: LocalizedStringKey) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityHint(_ k: Text) -> ModifiedContent<Self, _Spoken> { no() }
    @_disfavoredOverload nonisolated func accessibilityHint<S: StringProtocol>(_ k: S) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityIdentifier(_ s: String) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityAddTraits(_ t: AccessibilityTraits) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityRemoveTraits(_ t: AccessibilityTraits) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { self }
    nonisolated func accessibilityHidden(_ b: Bool) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityAction(_ k: AccessibilityActionKind = .default, _ h: @escaping () -> Void) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityAction(named: LocalizedStringKey, _ h: @escaping () -> Void) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityAction(named: Text, _ h: @escaping () -> Void) -> ModifiedContent<Self, _Spoken> { no() }
    @_disfavoredOverload nonisolated func accessibilityAction<S: StringProtocol>(named: S, _ h: @escaping () -> Void) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityActions<V: View>(@ViewBuilder _ c: () -> V) -> some View { self }
    nonisolated func accessibilityAdjustableAction(_ h: @escaping (AccessibilityAdjustmentDirection) -> Void) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilitySortPriority(_ p: Double) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityInputLabels(_ l: [LocalizedStringKey]) -> ModifiedContent<Self, _Spoken> { no() }
    nonisolated func accessibilityRepresentation<V: View>(@ViewBuilder representation: () -> V) -> some View { self }
    nonisolated func accessibilityChildren<V: View>(@ViewBuilder children: () -> V) -> some View { self }
    nonisolated func accessibilityShowsLargeContentViewer() -> some View { self }
    nonisolated func accessibilityFocused(_ b: FocusState<Bool>.Binding) -> some View { self }
    nonisolated func accessibilityIgnoresInvertColors(_ b: Bool = true) -> some View { self }
    nonisolated func speechAnnouncementsQueued(_ b: Bool = true) -> some View { self }
    nonisolated func containerCornerOffset(_ e: Edge.Set, sizeToFit: Bool = false) -> some View { self }
    nonisolated func invalidatableContent(_ b: Bool = true) -> some View { self }
    nonisolated func redacted(reason: RedactionReasons) -> some View { self }
    nonisolated func unredacted() -> some View { self }
    nonisolated func exportsItemProviders(_ t: [UTType], onExport: @escaping () -> [NSItemProvider]) -> some View { self }
    nonisolated func typesettingLanguage(_ l: Locale.Language) -> some View { self }
    nonisolated func userActivity(_ s: String, isActive: Bool = true, _ u: @escaping (Int) -> Void) -> some View { self }
}
struct _Spoken: ViewModifier { func body(content: Content) -> some View { content } }
struct _PlainContent: _Plain {}
struct _TextSelectability { static let enabled = Self(), disabled = Self() }
struct MenuOrder { static let automatic = Self(), fixed = Self(), priority = Self() }
struct MenuActionDismissBehavior { static let automatic = Self(), enabled = Self(), disabled = Self() }
struct SymbolVariants { static let none = Self(), fill = Self(), circle = Self(), square = Self(), slash = Self() }
struct SubmitTriggers: OptionSet, Sendable { let rawValue: Int; static let text = Self(rawValue: 1), search = Self(rawValue: 2) }
struct UITextContentType { static let username = Self(), password = Self(), emailAddress = Self(), URL = Self(), oneTimeCode = Self(), name = Self() }
struct WritingToolsBehavior { static let automatic = Self(), complete = Self(), limited = Self(), disabled = Self() }
struct ScrollEdgeEffectStyle { static let automatic = Self(), hard = Self(), soft = Self() }
struct PresentationSizingAny { static let automatic = Self(), form = Self(), page = Self(), fitted = Self() }
struct PresentationBackgroundInteraction { static let automatic = Self(), enabled = Self(), disabled = Self(); static func enabled(upThrough: PresentationDetent) -> Self { no() } }
struct PresentationContentInteraction { static let automatic = Self(), resizes = Self(), scrolls = Self() }
struct ToolbarDefaultItemKind { static let title = Self(), sidebarToggle = Self() }
struct ToolbarTitleDisplayMode { static let automatic = Self(), large = Self(), inline = Self(), inlineLarge = Self() }
struct GlassEffectTransition { static let matchedGeometry = Self(), materialize = Self(), identity = Self() }
struct ButtonBorderShape { static let automatic = Self(), capsule = Self(), circle = Self(), roundedRectangle = Self(); static func roundedRectangle(radius: CGFloat) -> Self { no() } }
struct RedactionReasons: OptionSet, Sendable { let rawValue: Int; static let placeholder = Self(rawValue: 1) }
extension Slider {
    init<N: BinaryFloatingPoint, W: View>(value: Binding<N>, in: ClosedRange<N> = 0...1, step: N, @ViewBuilder label: () -> L, @ViewBuilder currentValueLabel: () -> W, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V == EmptyView {}
}
struct ScrollAnchorRole: Hashable, Sendable { static let initialOffset = Self(), sizeChanges = Self(), alignment = Self() }
extension Picker { init<W: View>(selection: Binding<S>, @ViewBuilder content: () -> C, @ViewBuilder label: () -> L, @ViewBuilder currentValueLabel: () -> W) {} }
struct ButtonRepeatBehavior: Hashable, Sendable { static let automatic = Self(), enabled = Self(), disabled = Self() }
