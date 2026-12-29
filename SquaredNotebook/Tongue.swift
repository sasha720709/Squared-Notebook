import SwiftUI

/// The language of the app. It is that of the device, until another one is chosen in the settings.
/// The words are in Localizable.xcstrings.
enum Tongue {
    static let all = ["en", "ru", "he", "ar", "de", "fr", "es", "it"]
    /// Where iPadOS itself looks for the languages of an app when it opens.
    private static let key = "AppleLanguages"

    /// The one that the app is in now.
    static let now = Bundle.main.preferredLocalizations.first ?? "en"
    /// What the AI is told.
    static var english: String { Locale(identifier: "en").localizedString(forLanguageCode: now) ?? "English" }
    /// Hebrew and Arabic are read from the right.
    static let backwards = Locale.Language(identifier: now).characterDirection == .rightToLeft

    /// Only what was chosen for this app. Empty is the language of the device.
    static var chosen: String {
        get {
            let own = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) }?[key] as? [String]
            return own?.first.flatMap { one in all.first { Locale.Language(identifier: one).languageCode == Locale.Language(identifier: $0).languageCode } } ?? ""
        }
        set { if newValue.isEmpty { UserDefaults.standard.removeObject(forKey: key) } else { UserDefaults.standard.set([newValue], forKey: key) } }
    }

    /// Each in its own words, so that it is found by whoever reads it.
    static func name(_ language: String) -> String {
        let own = Locale(identifier: language)
        return own.localizedString(forLanguageCode: language)?.capitalized(with: own) ?? language
    }
}

extension View {
    /// Words among things that keep their left and right in every language.
    func asRead() -> some View { environment(\.layoutDirection, Tongue.backwards ? .rightToLeft : .leftToRight) }
}

struct LanguageSection: View {
    @State private var chosen = Tongue.chosen
    @State private var changed = false

    var body: some View {
        Section {
            Picker(selection: $chosen) {
                Text("Automatic").tag("")
                ForEach(Tongue.all, id: \.self) { Text(verbatim: Tongue.name($0)).tag($0) }
            } label: { Label("Language", systemImage: "globe") }
            .pickerStyle(.menu)
            .accessibilityIdentifier("language")
        } footer: {
            if changed { Text("Close Open Write and open it again to see it in the new language.") }
        }
        .onChange(of: chosen) {
            Tongue.chosen = chosen
            changed = true
        }
    }
}
