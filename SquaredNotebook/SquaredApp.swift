import SwiftUI

@main
struct SquaredApp: App {
    @State private var store: Store
    @State private var cloud: Cloud
    @State private var icloud: ICloud
    @State private var reading: Reading
    @Environment(\.scenePhase) private var phase

    init() {
        Steps.start()
        Handed.listen()
        URLSession.tidy()
        AppSign.follow()
        _ = LocalAI.shared
        let store = Store(), cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        First.shared.begin(store)
        Guide.begin(store, icloud)
        cloud.leaving.fetched = { reading.load() }
        cloud.also = { icloud.sync() }
        Remote.shared.begin(store, cloud, reading)
        let vault = Vault.shared
        vault.begin(store, cloud, reading)
        // What one of the two has brought, the other one hears.
        icloud.fetched = { [weak vault] in
            reading.load()
            vault?.later()
        }
        vault.fetched = { [weak icloud] in
            reading.load()
            icloud?.sync()
        }
        // Once everything is in our cloud, the user's own isn't filled any more.
        vault.settled = { [weak icloud] in icloud?.rest() }
        Account.shared.left = { [weak icloud] in icloud?.wake() }
        _store = State(initialValue: store)
        _cloud = State(initialValue: cloud)
        _icloud = State(initialValue: icloud)
        _reading = State(initialValue: reading)
    }

    var body: some Scene {
        WindowGroup {
            LibraryView().environment(store).environment(cloud).environment(icloud).environment(reading)
        }
        .onChange(of: phase) {
            switch phase {
            case .active:
                Look.use()
                cloud.sync()
                Remote.shared.arrive()
                Account.shared.check()
                Vault.shared.sync()
                Task {
                    // A note that waits for its name doesn't wait for the whole library.
                    Task { await Organizer.tidy(store, reading) }
                    await reading.read()
                }
            case .background:
                icloud.finish()
                Vault.shared.finish()
                Remote.shared.leave()
            default:
                break
            }
        }
    }
}

extension URLSession {
    /// For everything the user is signed in to. It keeps nothing on the disk.
    static let own: URLSession = {
        let way = URLSessionConfiguration.ephemeral
        way.urlCache = nil
        way.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: way)
    }()

    /// Takes away what earlier versions kept. Before anything is loaded, while nothing has these files open.
    static func tidy() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let folder = URL.cachesDirectory.appending(path: id)
        for name in ["Cache.db", "Cache.db-wal", "Cache.db-shm", "fsCachedData"] { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
    }
}
