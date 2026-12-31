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
    /// Nil until it is known whether it can be used on this device.
    var reachable: Bool? { get }
    var busy: Bool { get }
    /// Everything has been compared at least once since the app was opened.
    var compared: Bool { get }
    /// So many are still on the way here, and there.
    var coming: Int { get }
    var going: Int { get }
    var trouble: String? { get }
    func turn(_ on: Bool)
    @discardableResult func sync() -> Task<Void, Never>?
    func finish()
}

extension Keeper: Kept {}
extension Vault: Kept {}

/// Where the notebooks are kept. It is one place at a time, so that nobody pays for two and two clouds never have
/// to agree. After a change, the place before stays on until everything has arrived in the new one, and what is
/// there is never deleted.
@MainActor @Observable
final class Keeping {
    static let shared = Keeping()

    enum Place: String, CaseIterable, Identifiable {
        case icloud, drive, cloud, device
        var id: String { rawValue }
        var name: LocalizedStringKey {
            switch self {
            case .icloud: "iCloud"
            case .drive: "Google Drive"
            case .cloud: "Open Write cloud"
            case .device: "Only on this device"
            }
        }
        var sign: String {
            switch self {
            case .icloud: "icloud"
            case .drive: "externaldrive.badge.icloud"
            case .cloud: "lock.icloud"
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
        for (place, one) in places { one.arrived = { [weak self] in self?.arrived(place) } }
        // The app was deleted and installed again, and this device is still signed in to our cloud.
        if kept.string(forKey: "keeping") == nil, places[.cloud]?.on == true {
            now = .cloud
            keep()
            return off(.icloud)
        }
        now = kept.string(forKey: "keeping").flatMap(Place.init) ?? (places[.icloud]?.on == false ? .device : .icloud)
        before = kept.string(forKey: "keeping.before").flatMap(Place.init)
        // On a new device the settings came along, but not who is signed in.
        if now == .cloud, places[.cloud]?.on == false { left() }
    }

    /// The one that is used now, with what it says about itself.
    var keeper: (any Kept)? { places[now] }
    /// Some may still come from there, but nobody knows yet.
    var looks: Bool { places.values.contains { $0.on && $0.reachable != false && !$0.compared } }
    var coming: Int { places.values.reduce(0) { $0 + $1.coming } }

    /// Drive only where the app has an ID to sign in with.
    static var all: [Place] { Place.allCases.filter { $0 == .drive ? Google.ready : $0 == .cloud ? Remote.home != nil : true } }

    /// `decided` if somebody has tapped it, and it didn't just come about.
    func choose(_ place: Place, decided: Bool = false) {
        guard place != now else { return }
        let old = now
        now = place
        if place == .cloud { UserDefaults.standard.set(old == .device, forKey: "keeping.alone") }
        // Of three places, only the last two are left on.
        before = place == .device || places[old]?.on != true ? nil : old
        keep()
        for (other, one) in places where other != place && other != before && one.on { off(other) }
        (places[place] as? ICloud)?.welcome(decided: decided)
        if places[place]?.on == false { places[place]?.turn(true) } else { sync() }
    }

    private func arrived(_ place: Place) {
        guard place == now, let old = before else { return }
        before = nil
        keep()
        // The user's other devices may still look for them there. If it isn't known yet where that is, it stays on a bit.
        if let icloud = places[old] as? ICloud {
            if icloud.reachable == nil { before = old } else { icloud.leave(for: place.rawValue) }
            return keep()
        }
        off(old)
    }

    /// Signed out of our cloud, here or because the account is gone. The user's iCloud goes on, unless they had said no to it.
    func left() {
        if before == .cloud { before = nil }
        guard now == .cloud else { return keep() }
        choose(before ?? (UserDefaults.standard.bool(forKey: "keeping.alone") ? .device : .icloud))
    }

    /// Another device has left the place that this one uses, and keeps its notebooks there now.
    var moved: Place? { now == .icloud ? (places[.icloud] as? ICloud)?.moved.flatMap(Place.init) : nil }

    private func off(_ place: Place) {
        if let drive = places[place] as? OnDrive { drive.leave() } else if place == .cloud { Account.shared.signOut() } else { places[place]?.turn(false) }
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
        } footer: {
            if let trouble = Keeping.shared.keeper?.trouble { Text(trouble).foregroundStyle(.red) } else if Subscription.shared.waits { Unused() } else if Vault.shared.unpaid { Unpaid(way: Vault.shared.elsewhere) } else if let moved = Keeping.shared.moved { Elsewhere(place: moved) }
        }
    }
}

/// Somebody has paid and put off signing in.
struct Unused: View {
    var body: some View { Text("You have a subscription. Sign in, and your notebooks are saved in the Open Write cloud.") }
}

/// Signed in without a subscription, or with one that is used in another account, which one comes into by `way`.
struct Unpaid: View {
    let way: Account.Way?
    var body: some View {
        Group {
            if let way { Text("Your subscription belongs to another Open Write account. Sign out under “Account”, and sign in with \(way.name) as you did before.") }
            else { Text("This account has no subscription now. What is in the cloud stays there, but what you write is saved only on this device. Subscribe, or choose another place.") }
        }
        .foregroundStyle(.red)
    }
}

/// Two devices that keep their notebooks in different places don't hear of each other.
struct Elsewhere: View {
    let place: Keeping.Place
    var body: some View { Text("Your other device doesn't save to iCloud any more, but here: \(Text(place.name)). Choose the same place on this device too, or the two don't hear of each other.") }
}

struct KeepingPage: View {
    @Environment(Cloud.self) private var cloud
    @Environment(\.webAuthenticationSession) private var web
    @State private var busy = false
    @State private var trouble: String?
    @State private var asking = false
    /// Our cloud was chosen, and nobody is signed in yet.
    @State private var entering = doors
    /// It is for subscribers, and this isn't one yet, or one who hasn't signed in.
    @State private var offering = false
    /// Connecting Claude comes next: that is what most have paid for.
    @State private var connecting = false
    private var account: Account { .shared }

    var body: some View {
        let keeping = Keeping.shared
        Sheeted {
            Section {
                ForEach(Keeping.all) { place in
                    Button { choose(place) } label: {
                        HStack {
                            Label(place.name, systemImage: place.sign)
                            Spacer()
                            if place == (entering ? .cloud : keeping.now) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(place == (entering ? .cloud : keeping.now) ? .isSelected : [])
                }
            } footer: { note(entering ? .cloud : keeping.now) }
            .disabled(busy || account.busy)
            if Subscription.shared.waits {
                Section { Button("Sign in") { offering = true } } footer: { Unused() }
            }
            if entering {
                Section { Doors().listRowBackground(Color.clear).listRowInsets(EdgeInsets()) } footer: {
                    if let trouble = account.trouble { Text(trouble).foregroundStyle(.red) }
                }
            } else {
                if let moved = keeping.moved { Section { Elsewhere(place: moved) } }
                if let keeper = keeping.keeper { Section { state(keeper) } }
            }
            if keeping.before != nil {
                Section { Text("Your notebooks are being copied to the new place. Until all of them have arrived, they are saved in the old one too. What is there then stays there, and you can delete it yourself.").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Your notebooks").navigationBarTitleDisplayMode(.inline)
        .onChange(of: account.pass?.account) { entering = false }
        .sheet(isPresented: $offering) { connecting = account.pass != nil && !Remote.shared.on && !Phone.here } content: { SubscriptionPage() }
        .navigationDestination(isPresented: $connecting) { RemoteSettings() }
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
        case .cloud: Text("Your folders, notebooks and files come back if you delete the app and install it again, and are on all your devices, also on those without iCloud. They take no space in your iCloud.\n\nThey are locked on this device before they are sent, and lie on servers in the European Union. The key lies there too, or you would need a password that nobody can bring back. If you connect Claude, it can also read them while the app is closed.")
        case .device: Text("If you delete the app or lose this device, your notebooks can't come back.")
        }
    }

    @ViewBuilder private func state(_ keeper: any Kept) -> some View {
        let drive = keeper as? OnDrive, vault = keeper as? Vault
        if let person = drive?.person, keeper.reachable != false { LabeledContent("Account") { Text(verbatim: person) } }
        if keeper.reachable == false {
            if drive != nil {
                Button("Sign in to Google") { signIn() }.disabled(busy)
            } else {
                Text("Sign in to iCloud in the Settings app of this device and switch on iCloud Drive. Until then your notebooks are only here.").foregroundStyle(.secondary)
            }
        } else {
            LabeledContent("Your notebooks") {
                if vault?.unpaid == true { Text("Not all saved") }
                else if vault?.full == true { Text("There is no more room") }
                else if keeper.coming > 0 { Text("\(keeper.coming) on the way here") }
                else if vault?.waits == true { Text("Waiting for Wi-Fi") }
                else if keeper.trouble != nil { Text("Not all saved") }
                else if keeper.busy || !keeper.compared { ProgressView() }
                else if keeper.going > 0 { Text("Uploading") }
                else { Text("Saved") }
            }
        }
        if let trouble = keeper.trouble { Text(trouble).foregroundStyle(.red) }
        if vault?.unpaid == true, let vault {
            Unpaid(way: vault.elsewhere)
            if vault.elsewhere == nil { Button("Subscribe") { offering = true } }
        }
        if vault != nil { NavigationLink("Account") { AccountPage() } }
    }

    private func choose(_ place: Keeping.Place) {
        entering = false
        guard place != Keeping.shared.now else { return }
        switch place {
        case .icloud: Keeping.shared.choose(.icloud, decided: true)
        case .drive: signIn()
        case .cloud: if account.pass != nil { Keeping.shared.choose(.cloud) } else if Subscription.sold { offering = true } else { entering = true }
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
