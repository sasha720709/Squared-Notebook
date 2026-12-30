import SwiftUI

/// A small window of Liquid Glass, only as large as what is in it: in the middle, or from below where it is narrow.
struct SmallWindow: ViewModifier {
    /// Nil in a narrow window, which it fills.
    let width: Double?
    @State private var tall = 300.0
    private static let round = 34.0

    func body(content: Content) -> some View {
        let whole = content.padding(20).frame(width: width.map { CGFloat($0) }).fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { tall = $0 }
        if width == nil {
            // From below, it is of glass by itself.
            whole.presentationDetents([.height(tall)])
        } else {
            whole.presentationSizing(.fitted).presentationCornerRadius(Self.round).presentationBackground { ground }
        }
    }

    @ViewBuilder private var ground: some View {
        if #available(iOS 26, *) {
            Color.clear.glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.round, style: .continuous))
        } else { Rectangle().fill(.regularMaterial) }
    }
}

/// The head of every small window: closing on the left, the name in the middle, what it is for on the right.
struct PaneHead: View {
    let title: LocalizedStringKey
    let action: LocalizedStringKey
    var ready = true
    let close: () -> Void
    let act: () -> Void

    var body: some View {
        ZStack {
            Text(title).font(.headline).lineLimit(1).accessibilityAddTraits(.isHeader)
            HStack {
                Button("Close", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly).font(.system(size: 17, weight: .medium)).buttonStyle(Round())
                    .modifier(Glass(shape: Circle(), lively: true))
                Spacer()
                Button(action: act) { Text(action).fontWeight(.semibold).modifier(OnAccent()).padding(.horizontal, 6).frame(minHeight: 30) }
                    .modifier(Prominent()).disabled(!ready)
            }
        }
    }
}

/// The button that does it, in tinted glass where there is glass.
private struct Prominent: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content.buttonStyle(.glassProminent).buttonBorderShape(.capsule) } else {
            content.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
    }
}

/// A field in a small window looks like the search on the home screen.
struct PaneField: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 16).padding(.vertical, 11).frame(minHeight: 44)
            .modifier(Glass(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), lively: true))
    }
}
