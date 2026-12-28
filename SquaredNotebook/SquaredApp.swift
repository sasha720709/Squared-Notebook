import SwiftUI

@main
struct SquaredApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            ShelfView().environment(store)
        }
    }
}

extension Color {
    /// The table the paper lies on.
    static let desk = Color(red: 0.863, green: 0.847, blue: 0.816)
}
