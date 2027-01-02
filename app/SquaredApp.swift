import SwiftUI

struct SquaredApp: App {
    @State private var store: Store
    @State private var cloud: Cloud
    @State private var icloud: ICloud
    @State private var reading: Reading
    @Environment(\.scenePhase) private var phase

    init() {
        Steps.start()
        Slim.listen()
        Nib.listen()
        Handed.listen()
        URLSession.tidy()
        AppSign.follow()
        _ = LocalAI.shared
        Countdown.wake()
        let store = Store(), cloud = Cloud(store), icloud = ICloud(store), drive = OnDrive(store), reading = Reading(store)
        First.shared.begin(store)
        Guide.begin(store)
        cloud.leaving.fetched = { reading.load() }
        let vault = Vault.shared
        vault.begin(store, cloud, reading)
        // What one place has brought, another one that is still on hears too.
        for one in [icloud, drive] {
            one.fetched = { [weak vault] in
                reading.load()
                vault?.later()
            }
        }
        vault.fetched = { [weak icloud, weak drive] in
            reading.load()
            icloud?.later(2)
            drive?.later(2)
        }
        Keeping.shared.begin([.icloud: icloud, .drive: drive, .cloud: vault])
        cloud.also = { Keeping.shared.sync() }
        Remote.shared.begin(store, cloud, reading)
        Subscription.shared.begin()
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
                Tally.opened()
                Account.shared.check()
                if !Phone.here { Task { await Moodle.shared.look() } }
                Task {
                    // A note that waits for its name doesn't wait for the whole library.
                    Task { await Organizer.tidy(store, reading) }
                    await reading.read()
                }
            case .background:
                Keeping.shared.finish()
                Remote.shared.leave()
                Tally.left()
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
        way.protocolClasses = [Campus.self, Cable.self, RambleNet.self] + (way.protocolClasses ?? [])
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
