import SwiftUI

/// How somebody set up the app for themselves: where the buttons are, the colours, the pens. It is also kept in their
/// iCloud, so that nobody has to do it again after the app was deleted, or on a new iPad.
@MainActor
enum Setup {
    /// Where it is in iCloud. An iPhone has other things to set up than an iPad.
    static let place = "Setup/" + (Phone.here ? "iPhone" : "iPad")

    /// What belongs to it. Whatever else the app remembers is about this device, or is only what was used last.
    private static let keys: [String] = {
        let buttons = [TopBar.key, TopBar.boardKey, TopBar.canvasKey, TopBar.solidKey, TopBar.glassKey, TopBar.staysKey, Dock.key, Tabs.key, Tabs.lowKey, Tabs.sizeKey, Tabs.homeKey, Familiar.ownKey]
        let ways = [Themes.key, Look.key, Figure.key, "gestures", "palm", "pull.adds", "import.opens", "pen.feels", "pen.touch"]
        let tools = ["inks", "lights"] + [Tool.pen, .fountain, .liner, .pencil, .brush, .marker, .tape].map { $0.rawValue + ".width" }
        return buttons + ways + tools + tools.map { "canvas." + $0 }
    }()

    /// What was set up on this device. What is as it is from the start isn't there.
    static var here: [String: Any] {
        keys.reduce(into: [:]) { all, key in
            guard let value = UserDefaults.standard.object(forKey: key), (value as? Data)?.isEmpty != true else { return }
            all[key] = value
        }
    }

    /// The same words for the same setup, to see whether something has changed.
    static func print(_ all: [String: Any]) -> String { all.keys.sorted().map { $0 + "=" + words(all[$0]) }.joined(separator: "\n") }
    private static func words(_ value: Any?) -> String {
        if let data = value as? Data { return data.base64EncodedString() }
        if let list = value as? [String] { return list.joined(separator: " ") }
        if let some = value as? [String: Any] { return "{" + print(some) + "}" }
        return value.map { "\($0)" } ?? ""
    }

    static func pack(_ all: [String: Any]) throws -> Data { try PropertyListSerialization.data(fromPropertyList: all, format: .binary, options: 0) }
    static func unpack(_ data: Data) -> [String: Any] { (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] ?? [:] }

    /// Sets up what wasn't set up here yet. Nothing that was changes.
    static func take(_ all: [String: Any]) {
        let here = here, new = keys.filter { here[$0] == nil && all[$0] != nil }
        guard !new.isEmpty else { return }
        for key in new { UserDefaults.standard.set(all[key], forKey: key) }
        Themes.shared.read()
        Look.use()
    }
}

extension Setup {
    static let aiPlace = place + "-AI"
    static func here(_ place: String) -> [String: Any] { place == Self.place ? here : [:] }
}
