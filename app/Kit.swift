import UIKit

/// Notebooks and whiteboards share their tools. A canvas has its own: which one was in the hand last, its colour, its
/// width, and the colours to choose from. So nothing in a notebook changes when something is sketched.
enum Kit {
    /// The notebook that is open is a canvas. `Desk` says so before anything is read.
    nonisolated(unsafe) static var canvas = false

    /// Where something about the tools is kept.
    static func key(_ name: String) -> String { canvas ? "canvas." + name : name }

    /// Reads or keeps something for the other of the two for a moment.
    @MainActor static func within<Value>(_ canvas: Bool, _ look: () -> Value) -> Value {
        let now = self.canvas
        self.canvas = canvas
        defer { self.canvas = now }
        return look()
    }

    /// What one begins to sketch with: also skin, wood, sky and shadow.
    static let inks = ["000000", "7D7D82", "2338B8", "5CB3E8", "1E8A4C", "F2C230", "E07A10", "C42B30", "8A5A3B", "F0C3A0"]

    /// A canvas lies the way the iPad is held when it is made.
    @MainActor static var lies: Bool {
        Front.window.map { $0.bounds.width > $0.bounds.height } ?? false
    }
}

/// On an iPhone notebooks are read and asked about, sorted, scanned and imported. They are written on an iPad.
@MainActor enum Phone {
    nonisolated(unsafe) static var here = CommandLine.arguments.contains("iphone")
}
