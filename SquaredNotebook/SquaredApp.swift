import SwiftUI

@main
struct SquaredApp: App {
    @State private var store: Store
    @State private var cloud: Cloud
    @State private var reading: Reading
    @Environment(\.scenePhase) private var phase

    init() {
        Pencil.setUp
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
                cloud.sync()
                Task { await reading.read() }
            case .background:
                cloud.finish()
            default:
                break
            }
        }
    }
}

extension Color {
    /// The table the paper lies on.
    static let desk = Color(red: 0.863, green: 0.847, blue: 0.816)
}
