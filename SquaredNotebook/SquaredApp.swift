import SwiftUI

@main
struct SquaredApp: App {
    @State private var store: Store
    @State private var cloud: Cloud
    @State private var reading: Reading
    @Environment(\.scenePhase) private var phase

    init() {
        Steps.start()
        AppSign.follow()
        _ = LocalAI.shared
        let store = Store(), cloud = Cloud(store), reading = Reading(store)
        cloud.fetched = { reading.load() }
        _store = State(initialValue: store)
        _cloud = State(initialValue: cloud)
        _reading = State(initialValue: reading)
    }

    var body: some Scene {
        WindowGroup {
            LibraryView().environment(store).environment(cloud).environment(reading)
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
            default:
                break
            }
        }
    }
}
