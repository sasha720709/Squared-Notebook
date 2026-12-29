import SwiftUI

/// The sign of whoever answers, in the colour of the other buttons: the bot that the user gave for Claude, or Gemini's star.
struct Mark: View {
    @AppStorage("provider") private var provider = ""
    private static var name: String { Provider.current == .claude ? "Mark" : "Gemini" }
    /// For menus of UIKit.
    static var image: UIImage? { UIImage(named: name) }

    var body: some View { Image(provider == Provider.gemini.rawValue ? "Gemini" : Self.name).resizable().scaledToFit().frame(width: 26, height: 26) }
}
