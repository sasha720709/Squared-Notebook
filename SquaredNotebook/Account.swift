import AuthenticationServices
import CryptoKit
import StoreKit
import SwiftUI

/// Who somebody is in our cloud. Apple or Google says so: we ask for no name and no address, and get only a number that
/// means nothing anywhere else. What comes back is the key that all their notebooks are locked with, and a pass for this device.
@MainActor @Observable
final class Account {
    static let shared = Account()

    struct Pass: Codable {
        var account: String
        /// 32 bytes, for everything that goes into the cloud.
        var key: String
        var token: String
        /// Who it is to Apple, for who came in that way.
        var user: String?
    }

    enum Way: String, CaseIterable, Identifiable {
        case apple, google
        var id: String { rawValue }
        var name: String { self == .apple ? "Apple" : "Google" }
    }

    /// It stays in the Keychain when the app is deleted: installed again, the notebooks come back by themselves.
    private(set) var pass = Account.secret.saved.flatMap { try? JSONDecoder().decode(Pass.self, from: Data($0.utf8)) }
    private(set) var busy = false
    private(set) var trouble: String?
    /// How one can come into this account.
    private(set) var ways: Set<Way> = []
    @ObservationIgnored private var nonce = ""

    private static let secret = Secret(name: "account", whenLocked: true)

    // MARK: Signing in

    /// Apple and Google put the hash of it into their answer: an answer that somebody else got is of no use here.
    private func fresh() -> String {
        nonce = (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
        return SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = []
        request.nonce = fresh()
    }

    func finish(_ result: Result<ASAuthorization, any Error>) async {
        switch result {
        case .failure(let error):
            guard (error as? ASAuthorizationError)?.code != .canceled else { return }
            trouble = error.localizedDescription
        case .success(let answer):
            guard let who = answer.credential as? ASAuthorizationAppleIDCredential, let token = who.identityToken else { return }
            await enter(.apple, String(decoding: token, as: UTF8.self), nonce, who.user, code: who.authorizationCode.map { String(decoding: $0, as: UTF8.self) })
        }
    }

    func google(_ web: WebAuthenticationSession) async {
        trouble = nil
        do {
            let start = Google.start(scope: "openid", nonce: fresh())
            let back = try await web.authenticate(using: start.url, callbackURLScheme: Google.scheme, preferredBrowserSession: .shared)
            await enter(.google, try await Google.identity(back, start), nonce, nil)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {} catch { trouble = error.localizedDescription }
    }

    /// Who is signed in already gets another way into the same account. With Apple's `code` our cloud can end the sign-in
    /// there when the account is deleted.
    func enter(_ way: Way, _ token: String, _ nonce: String, _ user: String?, code: String? = nil) async {
        guard !busy else { return }
        (busy, trouble) = (true, nil)
        defer { busy = false }
        do {
            // Claude may be connected to this device already: it stays so, and belongs to the account from then on.
            let new = pass == nil, answer = try await Remote.shared.ask("/app/account", "POST", [way.rawValue: ["token": token, "nonce": nonce, "code": code].compactMapValues { $0 }])
            guard let account = answer["account"] as? String, let key = answer["key"] as? String, let token = answer["token"] as? String else { throw Trouble(text: "This didn’t work. Try again.") }
            keep(Pass(account: account, key: key, token: token, user: user ?? pass?.user))
            ways.insert(way)
            guard new else { return }
            Remote.shared.moved()
            Keeping.shared.choose(.cloud)
        } catch let error as Remote.Refused where error.status == 501 {
            trouble = String(localized: "The Open Write cloud isn’t open yet. Try again later.")
        } catch let error as Remote.Refused where error.status == 409 {
            trouble = String(localized: "There is another Open Write account with this sign-in already. Delete that one first, or go on using it.")
        } catch { trouble = error.localizedDescription }
    }

    func look() async {
        guard pass != nil, let all = try? await Remote.shared.ask("/app/state", "GET")["ways"] as? [String] else { return }
        ways = Set(all.compactMap(Way.init))
    }

    private func keep(_ new: Pass?) {
        pass = new
        Self.secret.save(new.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) })
    }

    // MARK: Leaving

    /// Only this device. The notebooks stay, here and there.
    func signOut(_ why: String? = nil) {
        guard pass != nil else { return }
        keep(nil)
        (trouble, ways) = (why, [])
        Vault.shared.stop()
        Remote.shared.moved(out: true)
        Keeping.shared.left()
    }

    /// Everything in the cloud goes, for all devices. What is on them stays.
    func delete() async {
        guard !busy else { return }
        (busy, trouble) = (true, nil)
        defer { busy = false }
        do {
            try await Remote.shared.ask("/app/cloud", "DELETE")
            signOut()
        } catch let error as Remote.Refused where error.status == 401 { signOut() } catch { trouble = error.localizedDescription }
    }

    /// Who takes the app out of their Apple Account doesn't want to be signed in any more.
    func check() {
        guard let user = pass?.user else { return }
        Task {
            guard try await ASAuthorizationAppleIDProvider().credentialState(forUserID: user) == .revoked, pass?.user == user else { return }
            signOut()
        }
    }
}

/// The ways into an account, or those that it doesn't have yet.
struct Doors: View {
    var ways = Account.Way.allCases
    @Environment(\.colorScheme) private var scheme
    @Environment(\.webAuthenticationSession) private var web
    private var account: Account { .shared }

    var body: some View {
        VStack(spacing: 10) {
            if ways.contains(.apple) {
                SignInWithAppleButton(.continue) { account.prepare($0) } onCompletion: { result in Task { await account.finish(result) } }
                    .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
                    .frame(height: 46).clipShape(.capsule)
                    // The button doesn't follow when the screen turns dark.
                    .id(scheme)
            }
            if ways.contains(.google), Google.ready {
                Button { Task { await account.google(web) } } label: {
                    HStack(spacing: 7) {
                        GoogleSign().frame(width: 17, height: 17)
                        Text("Continue with Google").font(.system(size: 18, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .foregroundStyle(scheme == .dark ? .white : Color(white: 0.12))
                    .background(scheme == .dark ? Color(white: 0.075) : .white, in: .capsule)
                    .overlay { Capsule().strokeBorder(Color(white: scheme == .dark ? 0.56 : 0.46)) }
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: 380).frame(maxWidth: .infinity)
        .disabled(account.busy).opacity(account.busy ? 0.5 : 1)
        .overlay { if account.busy { ProgressView() } }
    }
}

/// Google's G in its four colours, as Google wants it on such a button.
private struct GoogleSign: View {
    var body: some View {
        SwiftUI.Canvas { context, size in
            let side = min(size.width, size.height), line = side * 0.2, middle = CGPoint(x: side / 2, y: side / 2), radius = (side - line) / 2
            func arc(_ from: Double, _ to: Double, _ color: Color) {
                context.stroke(Path { $0.addArc(center: middle, radius: radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false) }, with: .color(color), lineWidth: line)
            }
            arc(-153, -45, Color(red: 0.918, green: 0.263, blue: 0.208))
            arc(153, 207, Color(red: 0.984, green: 0.737, blue: 0.02))
            arc(47, 153, Color(red: 0.204, green: 0.659, blue: 0.325))
            arc(0, 47, Color(red: 0.259, green: 0.522, blue: 0.957))
            context.fill(Path(CGRect(x: side * 0.5, y: side * 0.4, width: side * 0.49, height: line)), with: .color(Color(red: 0.259, green: 0.522, blue: 0.957)))
        }
        .accessibilityHidden(true)
    }
}

struct AccountPage: View {
    @Environment(\.dismiss) private var dismiss
    @State private var leaving = false
    @State private var deleting = false
    @State private var managing = false
    private var account: Account { .shared }
    private var more: [Account.Way] { Account.Way.allCases.filter { !account.ways.contains($0) && ($0 != .google || Google.ready) } }

    var body: some View {
        Sheeted {
            Section {
                ForEach(Account.Way.allCases.filter(account.ways.contains)) { way in LabeledContent { Image(systemName: "checkmark") } label: { Text(verbatim: way.name) } }
                if !account.ways.isEmpty, !more.isEmpty { Doors(ways: more) }
                if let trouble = account.trouble { Text(trouble).foregroundStyle(.red) }
            } header: { Text("Ways to sign in") } footer: {
                if account.ways.count > 1 || !more.isEmpty { Text("With a second way you also get in on a device that doesn’t have the first one.") }
            }
            Section { Button("Sign out") { leaving = true } } footer: {
                Text("Your notebooks stay on this device and in the cloud.")
            }
            Section { Button("Delete account", role: .destructive) { deleting = true }.disabled(account.busy) } footer: {
                Text("Everything in the Open Write cloud is deleted at once. The notebooks on your devices and in your iCloud stay.")
            }
        }
        .navigationTitle("Account").navigationBarTitleDisplayMode(.inline)
        .task { await account.look() }
        .confirmationDialog("Sign out?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Sign out") {
                account.signOut()
                dismiss()
            }
        }
        .alert("Delete your account?", isPresented: $deleting) {
            Button("Delete", role: .destructive) {
                Task {
                    await account.delete()
                    if account.pass == nil { dismiss() }
                }
            }
            if Subscription.shared.paid { Button("Manage subscription") { managing = true } }
            Button("Cancel", role: .cancel) {}
        } message: {
            let gone = String(localized: "This can’t be taken back. Notebooks that are only in the cloud are gone then.")
            // Apple takes the money, and only there it can be stopped.
            Text(verbatim: Subscription.shared.paid ? gone + "\n\n" + String(localized: "Your subscription goes on until you cancel it at Apple.") : gone)
        }
        .manageSubscriptionsSheet(isPresented: $managing)
    }
}
