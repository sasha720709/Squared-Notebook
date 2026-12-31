import AuthenticationServices
import Observation
import SwiftUI

/// Somewhere the notebooks can be kept beside this device.
@MainActor
protocol Kept: AnyObject {
    var on: Bool { get }
    /// Everything that is on this device is there too.
    var whole: Bool { get }
    /// Called when that is so.
    var arrived: () -> Void { get set }
    func turn(_ on: Bool)
    @discardableResult func sync() -> Task<Void, Never>?
    func finish()
}

extension Keeper: Kept {}

/// Where the notebooks are kept. It is one place at a time, so that nobody pays for two and two clouds never have
/// to agree. After a change, the place before stays on until everything has arrived in the new one, and what is
/// there is never deleted.
@MainActor @Observable
final class Keeping {
    static let shared = Keeping()

    enum Place: String, CaseIterable, Identifiable {
        case icloud, drive, device
        var id: String { rawValue }
        var name: LocalizedStringKey {
            switch self {
            case .icloud: "iCloud"
            case .drive: "Google Drive"
            case .device: "Only on this device"
            }
        }
        var sign: String {
            switch self {
            case .icloud: "icloud"
            case .drive: "externaldrive.badge.icloud"
            case .device: "ipad"
            }
        }
    }

    private(set) var now = Place.icloud
    /// It stays on until everything is in the new place.
    private(set) var before: Place?
    @ObservationIgnored private var places: [Place: any Kept] = [:]

    func begin(_ places: [Place: any Kept]) {
        self.places = places
        let kept = UserDefaults.standard
        now = kept.string(forKey: "keeping").flatMap(Place.init) ?? (places[.icloud]?.on == false ? .device : .icloud)
        before = kept.string(forKey: "keeping.before").flatMap(Place.init)
        for (place, one) in places { one.arrived = { [weak self] in self?.arrived(place) } }
    }

    /// The one that is used now, with what it says about itself.
    var keeper: Keeper? { places[now] as? Keeper }

    /// Drive only where the app has an ID to sign in with.
    static var all: [Place] { Place.allCases.filter { $0 != .drive || Google.ready } }

    func choose(_ place: Place) {
        guard place != now else { return }
        let old = now
        now = place
        // Of three places, only the last two are left on.
        before = place == .device || places[old]?.on != true ? nil : old
        keep()
        for (other, one) in places where other != place && other != before && one.on { off(other) }
        if places[place]?.on == false { places[place]?.turn(true) } else { sync() }
    }

    private func arrived(_ place: Place) {
        guard place == now, let old = before else { return }
        before = nil
        keep()
        off(old)
    }

    private func off(_ place: Place) {
        if let drive = places[place] as? OnDrive { drive.leave() } else { places[place]?.turn(false) }
    }

    private func keep() {
        UserDefaults.standard.set(now.rawValue, forKey: "keeping")
        UserDefaults.standard.set(before?.rawValue, forKey: "keeping.before")
    }

    @discardableResult func sync() -> Task<Void, Never>? {
        let all = places.values.compactMap { $0.sync() }
        return all.isEmpty ? nil : Task { for one in all { await one.value } }
    }

    func finish() { for one in places.values { one.finish() } }
}

/// In the settings: the place, and how it is going there.
struct KeepingRow: View {
    var body: some View {
        Section {
            NavigationLink { KeepingPage() } label: {
                LabeledContent { Text(Keeping.shared.now.name) } label: { Label("Your notebooks", systemImage: Keeping.shared.now.sign) }
            }
        } footer: { if let trouble = Keeping.shared.keeper?.trouble { Text(trouble).foregroundStyle(.red) } }
    }
}

struct KeepingPage: View {
    @Environment(Cloud.self) private var cloud
    @Environment(\.webAuthenticationSession) private var web
    @State private var busy = false
    @State private var trouble: String?
    @State private var asking = false

    var body: some View {
        let keeping = Keeping.shared
        Sheeted {
            Section {
                ForEach(Keeping.all) { place in
                    Button { choose(place) } label: {
                        HStack {
                            Label(place.name, systemImage: place.sign)
                            Spacer()
                            if place == keeping.now { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(place == keeping.now ? .isSelected : [])
                }
            } footer: { note(keeping.now) }
            .disabled(busy)
            if let keeper = keeping.keeper { Section { state(keeper) } }
            if keeping.before != nil {
                Section { Text("Your notebooks are being copied to the new place. Until all of them have arrived, they are saved in the old one too. What is there then stays there, and you can delete it yourself.").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Your notebooks").navigationBarTitleDisplayMode(.inline)
        .alert("Keep them only on this device?", isPresented: $asking) {
            Button("Only on this device") { Keeping.shared.choose(.device) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("If you delete the app or lose this device, what you write from now on can't come back.") }
        .alert("You aren't signed in", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
            Button("OK") {}
        } message: { Text(trouble ?? "") }
    }

    @ViewBuilder private func note(_ place: Keeping.Place) -> some View {
        switch place {
        case .icloud: Text("Your folders, notebooks and files come back if you delete the app and install it again, and are on your other devices. They are in your own iCloud, not on a server of ours. Your colours and the way you arranged the buttons come back too, but not what is in the trash.")
        case .drive: Text("They are in the folder “Open Write” on your own Google Drive, not on a server of ours. The app sees only the files it has put there itself. On your other devices, and after you install the app again, choose Google Drive here too, with the same account. Please don't change these files on Drive.")
        case .device: Text("If you delete the app or lose this device, your notebooks can't come back.")
        }
    }

    @ViewBuilder private func state(_ keeper: Keeper) -> some View {
        let drive = keeper as? OnDrive
        if let person = drive?.person, keeper.reachable != false { LabeledContent("Account") { Text(verbatim: person) } }
        if keeper.reachable == false {
            if drive != nil {
                Button("Sign in to Google") { signIn() }.disabled(busy)
            } else {
                Text("Sign in to iCloud in the Settings app of this device and switch on iCloud Drive. Until then your notebooks are only here.").foregroundStyle(.secondary)
            }
        } else {
            LabeledContent("Your notebooks") {
                if keeper.coming > 0 { Text("\(keeper.coming) on the way here") }
                else if keeper.trouble != nil { Text("Not all saved") }
                else if keeper.busy || !keeper.compared { ProgressView() }
                else if keeper.going > 0 { Text("Uploading") }
                else { Text("Saved") }
            }
        }
        if let trouble = keeper.trouble { Text(trouble).foregroundStyle(.red) }
    }

    private func choose(_ place: Keeping.Place) {
        guard place != Keeping.shared.now else { return }
        switch place {
        case .icloud: Keeping.shared.choose(.icloud)
        case .drive: signIn()
        case .device: asking = true
        }
    }

    private func signIn() {
        busy = true
        Task {
            do {
                let start = Google.start()
                let back = try await web.authenticate(using: start.url, callbackURLScheme: Google.scheme, preferredBrowserSession: .shared)
                try await Google.shared.finish(back, start)
                Keeping.shared.choose(.drive)
                Keeping.shared.sync()
                cloud.leaving.signedInNow()
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            } catch { trouble = error.localizedDescription }
            busy = false
        }
    }
}
