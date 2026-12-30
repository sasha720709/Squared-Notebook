import SwiftUI

/// Light, dark, or as the device is.
enum Look: String, CaseIterable, Identifiable {
    case device, light, dark
    static let key = "look"
    var id: String { rawValue }

    var name: String { String(localized: label) }
    private var label: LocalizedStringResource {
        switch self {
        case .device: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// On the windows, so that everything that opens over them follows.
    @MainActor static func use() {
        let look = UserDefaults.standard.string(forKey: key).flatMap(Look.init) ?? .device
        for scene in UIApplication.shared.connectedScenes {
            for window in (scene as? UIWindowScene)?.windows ?? [] {
                window.overrideUserInterfaceStyle = look == .dark ? .dark : look == .light ? .light : .unspecified
            }
        }
    }
}

/// The icon on the home screen is the app's own: Apple allows no other company's sign there. Who had one of the
/// earlier ones gets it back.
enum AppSign {
    @MainActor static func follow() {
        guard UIApplication.shared.supportsAlternateIcons, UIApplication.shared.alternateIconName != nil else { return }
        UIApplication.shared.setAlternateIconName(nil)
    }
}

extension Color {
    private static func pair(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    /// The table the paper lies on.
    static let desk = pair(UIColor(white: 0.965, alpha: 1), .black)
    /// The ground of the welcome: the light skin of the icon, or the night of the pictures in the App Store.
    static let welcome = pair(UIColor(red: 0.969, green: 0.914, blue: 0.863, alpha: 1), UIColor(red: 0.102, green: 0.094, blue: 0.082, alpha: 1))
    /// The menu beside it.
    static let menu = pair(UIColor(white: 0.925, alpha: 1), UIColor(white: 0.09, alpha: 1))
    /// What lies on the table and isn't paper.
    static let card = pair(.white, UIColor(white: 0.13, alpha: 1))
    /// A folder: its back, and its front.
    static let folderBack = Color(white: 0.69)
    static let folder = Color(white: 0.8)
    /// What makes the bars lighter than the material they are of.
    static let veil = pair(UIColor(white: 1, alpha: 0.55), UIColor(white: 0.1, alpha: 0.5))
}

/// Gives way under the finger, and springs back.
struct Springy: ButtonStyle {
    var depth = 0.94
    /// How much closer it comes to a Pencil above it.
    var lift = 1.05

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? depth : 1)
            .animation(configuration.isPressed ? .spring(duration: 0.16) : .spring(duration: 0.45, bounce: 0.5), value: configuration.isPressed)
            .modifier(Near(lift: lift))
    }
}

extension Animation {
    /// How the menu and what is beside it move.
    static let glide = Animation.smooth(duration: 0.45)
}
