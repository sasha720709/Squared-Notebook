import SwiftUI

/// The sign on the button for Claude: the one that the user gave, in the colour of the other buttons.
struct Mark: View {
    /// For menus of UIKit.
    static let image = UIImage(named: "Mark")

    var body: some View { Image("Mark").resizable().scaledToFit().frame(width: 26, height: 26) }
}
