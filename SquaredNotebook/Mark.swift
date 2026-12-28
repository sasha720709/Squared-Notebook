import SwiftUI

/// The app's own sign, for everything that Claude does here.
struct Mark: View {
    /// For menus of UIKit.
    static let image = UIImage(named: "Mark")

    var body: some View { Image("Mark").resizable().scaledToFit().frame(width: 26, height: 26) }
}
