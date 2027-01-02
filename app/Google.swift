import CryptoKit
import Foundation

/// Signing in to Google the way it asks of an iPhone app: its own page in the system's
/// sheet, a code that only the asker can use (PKCE), and no secret in the app.
actor Google {
    static let shared = Google()

    /// Not a secret, but it comes from GitHub's settings and not from the code.
    static let client = (Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    static var ready: Bool { CommandLine.arguments.contains("doors") || CommandLine.arguments.contains("drive") || client.hasSuffix(".apps.googleusercontent.com") }
    /// Where Google sends the answer: the client's name, back to front.
    static var scheme: String { client.split(separator: ".").reversed().joined(separator: ".") }
    static var signedIn: Bool { CommandLine.arguments.contains("drive") || ready && ticket.saved != nil }

    private static let ticket = Secret(name: "google", whenLocked: true)
    /// Only the files that this app has made on the user's Drive.
    static let files = "https://www.googleapis.com/auth/drive.file"

    struct SignedOut: LocalizedError {
        var errorDescription: String? { String(localized: "Sign in to Google again in Settings.") }
    }

    struct Start {
        let url: URL
        let verifier: String
        let state: String
        let scope: String
    }

    /// `nonce` comes back inside of what Google says about who it is.
    static func start(scope: String = files, nonce: String? = nil) -> Start {
        let verifier = random(), state = random()
        var parts = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        parts.queryItems = [
            URLQueryItem(name: "client_id", value: client),
            URLQueryItem(name: "redirect_uri", value: scheme + ":/signedin"),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "code_challenge", value: base64(Data(SHA256.hash(data: Data(verifier.utf8))))),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            // Who has several accounts chooses each time: the files are in only one of them.
            URLQueryItem(name: "prompt", value: "select_account"),
        ] + (nonce.map { [URLQueryItem(name: "nonce", value: $0)] } ?? [])
        return Start(url: parts.url!, verifier: verifier, state: state, scope: scope)
    }

    /// Signs in to the user's Drive, and keeps that.
    func finish(_ callback: URL, _ start: Start) async throws {
        let answer = try await answer(callback, start)
        guard answer.scope?.split(separator: " ").contains(Substring(start.scope)) ?? true else {
            throw Trouble(text: "Sign in again and tick the box for Google Drive: without it the app can't save your notebooks there.")
        }
        guard let ticket = answer.refresh_token, Self.ticket.save(ticket) else { throw Trouble(text: "The sign-in couldn't be kept on this device. Try again.") }
        access = (answer.access_token, .now.addingTimeInterval(Double(answer.expires_in) - 120))
    }

    /// Only who it is, as a token that Google has signed. Nothing of it is kept.
    static func identity(_ callback: URL, _ start: Start) async throws -> String {
        guard let token = try await shared.answer(callback, start).id_token else { throw Trouble(text: "Google didn't finish the sign-in. Try again.") }
        return token
    }

    private func answer(_ callback: URL, _ start: Start) async throws -> Answer {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == start.state, let code = value("code") else {
            throw Trouble(text: value("error") == "access_denied" ? "Google didn't get your permission. Try again if you want to use it." : "Google didn't finish the sign-in. Try again.")
        }
        return try await exchange(["code": code, "code_verifier": start.verifier, "redirect_uri": Self.scheme + ":/signedin", "grant_type": "authorization_code"])
    }

    /// Forgets the sign-in on this device. It isn't revoked at Google: that would sign out the user's other devices too.
    func forget() {
        Self.ticket.save(nil)
        access = nil
    }

    // MARK: The pass for each call

    private var access: (token: String, until: Date)?
    private var renewing: Task<String, Error>?

    /// `fresh` after Google has turned the last one down.
    func token(fresh: Bool = false) async throws -> String {
        if CommandLine.arguments.contains("drive") { return "pass" }
        if fresh { access = nil }
        if let access, access.until > .now { return access.token }
        if let renewing { return try await renewing.value }
        let task = Task { try await renew() }
        renewing = task
        defer { renewing = nil }
        return try await task.value
    }

    private func renew() async throws -> String {
        guard let ticket = Self.ticket.saved else { throw SignedOut() }
        let answer = try await exchange(["refresh_token": ticket, "grant_type": "refresh_token"])
        access = (answer.access_token, .now.addingTimeInterval(Double(answer.expires_in) - 120))
        return answer.access_token
    }

    private struct Answer: Decodable {
        let access_token: String
        let expires_in: Int
        let refresh_token: String?
        let scope: String?
        let id_token: String?
    }

    private func exchange(_ fields: [String: String]) async throws -> Answer {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.form(fields.merging(["client_id": Self.client]) { $1 })
        let (data, response) = try await URLSession.own.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 200 { return try JSONDecoder().decode(Answer.self, from: data) }
        let error = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
        // The sign-in itself is over. Anything else is Google having a bad moment.
        if error == "invalid_grant", fields["refresh_token"] != nil {
            Self.ticket.save(nil)
            throw SignedOut()
        }
        throw Trouble(text: "Google didn't accept the sign-in (\(error ?? String(status))).")
    }

    private static func form(_ fields: [String: String]) -> Data? {
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return fields.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: plain) ?? "")" }.joined(separator: "&").data(using: .utf8)
    }

    private static func random() -> String {
        base64(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }))
    }

    private static func base64(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
