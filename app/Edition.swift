import Foundation

/// The app in the App Store, or the one that testers get.
enum Edition {
    /// Built from the branch `store`: Apple's build machine writes it into the app (`ci_scripts`). What isn't meant for
    /// everybody yet is left out there. It doesn't ask whether this is TestFlight, because Apple's reviewers would see
    /// what testers see.
    static let store = Bundle.main.object(forInfoDictionaryKey: "AppStoreEdition") as? Bool ?? CommandLine.arguments.contains("edition")
}
