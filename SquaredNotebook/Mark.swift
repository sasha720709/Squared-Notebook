import SwiftUI

/// The sign of whoever answers, in the colour of the other buttons: the bot that the user gave for Claude, or Gemini's star.
struct Mark: View {
    @AppStorage("provider") private var provider = ""
    private static var name: String { Provider.current == .claude ? "Mark" : "Gemini" }
    var size = 26.0
    /// For menus of UIKit.
    static var image: UIImage? { UIImage(named: name) }

    var body: some View {
        // Without a key it is the AI on this device, which has no sign of its own.
        if Key.saved == nil, LocalAI.ready { Image(systemName: "sparkles").resizable().scaledToFit().padding(size * 0.1).frame(width: size, height: size) } else { sign }
    }

    private var sign: some View { Image(provider == Provider.gemini.rawValue ? "Gemini" : Self.name).resizable().scaledToFit().frame(width: size, height: size) }
}
