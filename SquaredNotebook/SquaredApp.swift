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
        let store = Store(), cloud = Cloud(store), icloud = ICloud(store), drive = OnDrive(store), reading = Reading(store)
        First.shared.begin(store)
        Guide.begin(store, icloud)
        cloud.leaving.fetched = { reading.load() }
        icloud.fetched = { reading.load() }
        drive.fetched = { reading.load() }
        Keeping.shared.begin([.icloud: icloud, .drive: drive])
        cloud.also = { Keeping.shared.sync() }
        Remote.shared.begin(store, cloud, reading)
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
                Task {
                    // A note that waits for its name doesn't wait for the whole library.
                    Task { await Organizer.tidy(store, reading) }
                    await reading.read()
                }
            case .background:
                Keeping.shared.finish()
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
