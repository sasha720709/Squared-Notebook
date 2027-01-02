import SwiftUI

/// The colours of the app: the ground, the menu, the folders, the signs and what can be tapped. Each one is there for
/// light and dark, except Cyberpunk, which is a night by itself. The pages stay white in all of them.
enum ColorTheme: String, CaseIterable, Identifiable {
    case classic, mint, blue, purple, orange, rose, sand, cyberpunk
    var id: String { rawValue }

    var name: String { String(localized: label) }
    private var label: LocalizedStringResource {
        switch self {
        case .classic: "Classic"
        case .mint: "Mint"
        case .blue: "Blue"
        case .purple: "Purple"
        case .orange: "Orange"
        case .rose: "Rose"
        case .sand: "Sand"
        case .cyberpunk: "Cyberpunk"
        }
    }

    /// It is always dark.
    var night: Bool { self == .cyberpunk }

    @MainActor static var now: ColorTheme { Themes.shared.now }
    @MainActor var shades: Shades { Shades.all[self] ?? Shades() }
}

/// The theme in use. Everything that shows one of its colours follows when another is chosen.
@MainActor @Observable
final class Themes {
    static let shared = Themes()
    static let key = "theme"

    var now: ColorTheme {
        didSet {
            UserDefaults.standard.set(now.rawValue, forKey: Self.key)
            Look.use()
        }
    }

    private init() { now = Self.kept }
    private static var kept: ColorTheme { UserDefaults.standard.string(forKey: key).flatMap(ColorTheme.init) ?? .classic }

    /// It was changed elsewhere than here.
    func read() { if now != Self.kept { now = Self.kept } }
}

/// What a theme colours. Without anything, these are the quiet grays that the app has always had.
struct Shades {
    /// The table the paper lies on.
    var desk = Shades.pair(UIColor(white: 0.965, alpha: 1), .black)
    /// The menu beside it.
    var menu = Shades.pair(UIColor(white: 0.925, alpha: 1), UIColor(white: 0.09, alpha: 1))
    /// What lies on the table and isn't paper.
    var card = Shades.pair(.white, UIColor(white: 0.13, alpha: 1))
    /// A folder: its front, and its back.
    var folder = Color(white: 0.8)
    var folderBack = Color(white: 0.69)
    /// What makes the bars lighter than the material they are of.
    var veil = Shades.pair(UIColor(white: 1, alpha: 0.55), UIColor(white: 0.1, alpha: 0.5))
    /// Signs in lines, such as those of the menu and the tools.
    var sign = Color.primary
    /// What is in use or open. It is shown only faintly.
    var lit = Color.primary
    /// What can be tapped, or is chosen.
    var accent = UIColor(named: "AccentColor") ?? .systemBlue
    /// Words on it.
    var onAccent = Color.white
    /// The same on paper, which is white also when everything else is dark.
    var onPaper = UIColor(red: 0.137, green: 0.22, blue: 0.722, alpha: 1)

    /// Made once: two dynamic colours are never equal, so new ones would have everything drawn again.
    @MainActor static let all: [ColorTheme: Shades] = [
        .classic: Shades(),
        .mint: Shades(desk: (0xEDF8F4, 0x06120F), menu: (0xD9F0E7, 0x0C1E19), card: 0x153028, folder: (0x8FDCC4, 0x4FB79A), back: (0x5CBFA3, 0x2F8A72), sign: (0x0F5C4C, 0xB9F0DF), accent: (0x007F69, 0x45D6B2)),
        .blue: Shades(desk: (0xEDF3FD, 0x060C18), menu: (0xD9E6FA, 0x0D1629), card: 0x172540, folder: (0x93BBF7, 0x5586D9), back: (0x6496E6, 0x3862AC), sign: (0x1D3F86, 0xC6DAFF), accent: (0x1F5FE0, 0x6FA3FF)),
        .purple: Shades(desk: (0xF5F0FD, 0x0D0818), menu: (0xE8DDFA, 0x180F29), card: 0x281C3E, folder: (0xC0A3F5, 0x8B66D6), back: (0x9A77E0, 0x6443AA), sign: (0x4B2A91, 0xDFD0FF), accent: (0x7A3FE0, 0xB08CFF)),
        .orange: Shades(desk: (0xFEF4EA, 0x140B04), menu: (0xFCE4CD, 0x21130A), card: 0x362112, folder: (0xFFB870, 0xD98142), back: (0xF0954A, 0xA95C27), sign: (0x8A3A08, 0xFFDCC0), accent: (0xC24A06, 0xFF9A4D)),
        .rose: Shades(desk: (0xFDF0F4, 0x16080E), menu: (0xFADCE6, 0x241019), card: 0x3A1B29, folder: (0xF7A8C2, 0xCF5F88), back: (0xE27FA1, 0x9D3F63), sign: (0x8A1D47, 0xFFD0DF), accent: (0xCC2A64, 0xFF7FA8)),
        .sand: Shades(desk: (0xFBF4EC, 0x120E0A), menu: (0xF2E4D4, 0x1D1711), card: 0x30271D, folder: (0xDCBFA0, 0xA98863), back: (0xC09F7C, 0x7F6446), sign: (0x5E3B20, 0xF0DDC8), accent: (0x91542A, 0xE3B183)),
        // Neon at night: pink folders, signs in cyan.
        .cyberpunk: Shades(desk: (0x0A0614, 0x0A0614), menu: (0x140A26, 0x140A26), card: 0x21133C, folder: (0xFF3DA5, 0xFF3DA5), back: (0x8B2BE2, 0x8B2BE2), sign: (0x4DF0FF, 0x4DF0FF), accent: (0xFF4DAE, 0xFF4DAE), onPaper: 0xD4147E),
    ]

    init() {}

    /// Each for light and dark. What lies on the table is white when it is light.
    private init(desk: (Int, Int), menu: (Int, Int), card: Int, folder: (Int, Int), back: (Int, Int), sign: (Int, Int), accent: (Int, Int), onPaper: Int? = nil) {
        func both(_ two: (Int, Int)) -> Color { Self.pair(Self.hex(two.0), Self.hex(two.1)) }
        self.desk = both(desk)
        self.menu = both(menu)
        self.card = Self.pair(.white, Self.hex(card))
        self.folder = both(folder)
        folderBack = both(back)
        veil = Self.pair(Self.hex(desk.0).withAlphaComponent(0.6), Self.hex(menu.1).withAlphaComponent(0.6))
        self.sign = both(sign)
        self.accent = Self.dynamic(Self.hex(accent.0), Self.hex(accent.1))
        lit = Color(uiColor: self.accent)
        // At night the accent is bright, and white would get lost on it.
        onAccent = Self.pair(.white, Self.hex(desk.1))
        self.onPaper = Self.hex(onPaper ?? accent.0)
    }

    private static func hex(_ value: Int) -> UIColor {
        UIColor(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255, alpha: 1)
    }
    private static func dynamic(_ light: UIColor, _ dark: UIColor) -> UIColor { UIColor { $0.userInterfaceStyle == .dark ? dark : light } }
    private static func pair(_ light: UIColor, _ dark: UIColor) -> Color { Color(uiColor: dynamic(light, dark)) }
}

@MainActor extension Color {
    static var desk: Color { ColorTheme.now.shades.desk }
    static var menu: Color { ColorTheme.now.shades.menu }
    static var card: Color { ColorTheme.now.shades.card }
    static var folder: Color { ColorTheme.now.shades.folder }
    static var folderBack: Color { ColorTheme.now.shades.folderBack }
    static var veil: Color { ColorTheme.now.shades.veil }
    static var sign: Color { ColorTheme.now.shades.sign }
    /// The same for a filled button. In a window of glass the system draws `.primary` so thin that the button looks switched off.
    static var filled: Color { sign == .primary ? Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .white : .black }) : sign }
    static var lit: Color { ColorTheme.now.shades.lit }
    /// In place of `accentColor`, which would stay blue. Xcode makes an `accent` of its own from the assets.
    static var vivid: Color { Color(uiColor: ColorTheme.now.shades.accent) }
    static var onAccent: Color { ColorTheme.now.shades.onAccent }
}

/// A form on the ground of the theme. Classic keeps the system's own.
struct Sheeted<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        let plain = ColorTheme.now == .classic
        Form { Group { content }.listRowBackground(plain ? nil : Color.card) }
            .scrollContentBackground(plain ? .automatic : .hidden)
            .background { if !plain { Color.desk.ignoresSafeArea() } }
            .background { SwipesBack(bar: true).accessibilityHidden(true) }
            // After typing with a keyboard iPadOS 26 looks for a place for its focus in a list that is just going away, and the
            // app closes (Apple's r. 154431813). Text is typed here as before.
            .focusable(false)
    }
}

/// The words on a button that is filled with the accent.
struct OnAccent: ViewModifier {
    @Environment(\.isEnabled) private var enabled
    func body(content: Content) -> some View {
        // Classic leaves them to the system, as well as a button that can't be tapped.
        if ColorTheme.now == .classic || !enabled { content } else { content.foregroundStyle(Color.onAccent) }
    }
}

/// The themes to choose from, and light or dark.
struct ThemeSettings: View {
    @AppStorage(Look.key) private var look = Look.device.rawValue
    private var themes: Themes { .shared }

    var body: some View {
        Section {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 4), spacing: 16) {
                ForEach(ColorTheme.allCases) { theme in
                    let on = themes.now == theme
                    Button { withAnimation(.smooth(duration: 0.35)) { themes.now = theme } } label: { Swatch(theme: theme, on: on) }
                        .buttonStyle(Springy())
                        .accessibilityLabel(theme.name).accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityIdentifier("theme-" + theme.rawValue)
                }
            }
            .padding(.vertical, 8)
            Picker("Light or dark", selection: Binding { themes.now.night ? Look.dark.rawValue : look } set: { look = $0 }) { ForEach(Look.allCases) { Text($0.name).tag($0.rawValue) } }
                .pickerStyle(.segmented).disabled(themes.now.night)
                .onChange(of: look) { Look.use() }
        } header: { Text("Theme") } footer: {
            Text(themes.now.night ? "This theme is always dark. The pages stay white, so that your colours look the same everywhere." : "The pages stay white, so that your colours look the same everywhere.")
        }
    }
}

/// A small home screen in the colours of a theme: the menu with its signs, and a folder.
private struct Swatch: View {
    let theme: ColorTheme
    let on: Bool

    var body: some View {
        let shades = theme.shades, shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        VStack(spacing: 7) {
            HStack(spacing: 0) {
                VStack(spacing: 6) {
                    Capsule().fill(Color(uiColor: shades.accent)).frame(width: 12, height: 5)
                    ForEach(0..<3) { _ in Capsule().fill(shades.sign.opacity(0.55)).frame(width: 12, height: 3) }
                }
                .frame(width: 24).frame(maxHeight: .infinity).background(shades.menu)
                ZStack {
                    FolderBack().fill(shades.folderBack)
                    FolderFront().fill(shades.folder)
                }
                .aspectRatio(1.2, contentMode: .fit).padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(shades.desk)
            }
            .frame(height: 58).clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.13), lineWidth: 0.5) }
            .padding(4)
            .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color(uiColor: shades.accent), lineWidth: on ? 2.5 : 0) }
            Text(theme.name).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .contentShape(Rectangle())
    }
}
