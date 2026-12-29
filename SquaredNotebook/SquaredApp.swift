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
        AppSign.follow()
        _ = LocalAI.shared
        let store = Store(), cloud = Cloud(store), icloud = ICloud(store), reading = Reading(store)
        cloud.fetched = { reading.load() }
        icloud.fetched = { reading.load() }
        cloud.also = { icloud.sync() }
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
                Task {
                    await reading.read()
                    await Organizer.tidy(store, reading)
                }
            case .background:
                cloud.finish()
                icloud.finish()
            default:
                break
            }
        }
    }
}
