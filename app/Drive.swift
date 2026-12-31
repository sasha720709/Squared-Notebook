import Foundation

/// A file or folder on Google Drive.
struct DriveFile: Codable, Hashable {
    var id: String
    var name: String
    var mimeType: String
    var modifiedTime: String?
    var md5Checksum: String?
    var size: String?
    var parents: [String]?
    var trashed: Bool?
    /// Notes that only this app sees: what the file is to it.
    var appProperties: [String: String]?
    var createdTime: String?
    /// The version of its bytes that counts.
    var headRevisionId: String?

    static let fields = "id,name,mimeType,createdTime,modifiedTime,md5Checksum,size,parents,trashed,appProperties,headRevisionId"
    static let folderType = "application/vnd.google-apps.folder"

    var isFolder: Bool { mimeType == Self.folderType }
    var parent: String? { parents?.first }
    var kind: String? { appProperties?["squared"] }
    var book: UUID? { appProperties?["book"].flatMap(UUID.init) }
    var stamp: Double? { appProperties?["stamp"].flatMap(Double.init) }
    var version: String { md5Checksum ?? modifiedTime ?? "" }
    /// A notebook's name without the ending of its PDF.
    var title: String { name.lowercased().hasSuffix(".pdf") ? String(name.dropLast(4)) : name }
}

/// The few calls to Google Drive that the app needs. It sees only the files that it has made there itself.
enum Drive {
    struct Refused: LocalizedError {
        let status: Int
        let reason: String
        let message: String
        var busy: Bool { status == 429 || status >= 500 || reason == "userRateLimitExceeded" || reason == "rateLimitExceeded" }
        var errorDescription: String? {
            switch (status, reason) {
            case (_, "accessNotConfigured"), (_, "SERVICE_DISABLED"): String(localized: "Switch on the Google Drive API for your Google project, then try again.")
            case (_, "storageQuotaExceeded"): String(localized: "Your Google Drive is full.")
            case (401, _): String(localized: "Sign in to Google again in Settings.")
            case _ where busy: String(localized: "Google Drive is busy. It will try again.")
            default: "Google Drive: " + message
            }
        }
    }

    private static let home = "https://www.googleapis.com/drive/v3/"
    static let files = home + "files"
    private static let uploads = "https://www.googleapis.com/upload/drive/v3/files"

    // MARK: Looking

    static func list(_ query: String) async throws -> [DriveFile] {
        struct Page: Decodable {
            let files: [DriveFile]
            let nextPageToken: String?
        }
        var all: [DriveFile] = [], next: String?
        repeat {
            var items = ["q": query + " and trashed = false", "fields": "nextPageToken,files(\(DriveFile.fields))", "pageSize": "1000", "spaces": "drive"]
            items["pageToken"] = next
            let page = try JSONDecoder().decode(Page.self, from: await call(files, items))
            all += page.files
            next = page.nextPageToken
        } while next != nil
        return all
    }

    /// The file if it still exists outside the bin. A new file can take a moment to show up
    /// in lists, so nothing counts as gone before it was asked for by its id.
    static func look(_ id: String?) async throws -> DriveFile? {
        guard let id, let file = try await find(id), file.trashed != true else { return nil }
        return file
    }

    /// The same, in the bin too. Nil if this account can't see it: it is gone for good, or in another account.
    static func find(_ id: String) async throws -> DriveFile? {
        do {
            return try JSONDecoder().decode(DriveFile.self, from: await call(files + "/" + id, ["fields": DriveFile.fields]))
        } catch let error as Refused where error.status == 404 {
            return nil
        }
    }

    static func download(_ id: String) async throws -> Data { try await call(files + "/" + id, ["alt": "media"]) }

    /// A Google Doc, Sheet or Slides in another format.
    static func export(_ id: String, as type: String) async throws -> Data {
        try await call(files + "/" + id + "/export", ["mimeType": type])
    }

    /// Whose Drive it is.
    static func who() async throws -> (id: String, name: String) {
        struct About: Decodable {
            struct User: Decodable {
                let permissionId: String
                let emailAddress: String?
                let displayName: String?
            }
            let user: User
        }
        let user = try JSONDecoder().decode(About.self, from: await call(home + "about", ["fields": "user(permissionId,emailAddress,displayName)"])).user
        return (user.permissionId, user.emailAddress ?? user.displayName ?? "")
    }

    /// The versions of a file, the oldest first.
    static func versions(_ id: String) async throws -> [String] {
        struct Page: Decodable {
            struct Version: Decodable { let id: String }
            let revisions: [Version]
            let nextPageToken: String?
        }
        var all: [String] = [], next: String?
        repeat {
            let page = try JSONDecoder().decode(Page.self, from: await call(files + "/" + id + "/revisions", ["fields": "nextPageToken,revisions(id)", "pageSize": "1000", "pageToken": next]))
            all += page.revisions.map(\.id)
            next = page.nextPageToken
        } while next != nil
        return all
    }

    static func download(_ id: String, version: String) async throws -> Data { try await call(files + "/" + id + "/revisions/" + version, ["alt": "media"]) }

    /// From where on to ask for news.
    static func now() async throws -> String {
        struct Start: Decodable { let startPageToken: String }
        return try JSONDecoder().decode(Start.self, from: await call(home + "changes/startPageToken", [:])).startPageToken
    }

    /// Whether anything has changed since then, and from where on to ask the next time.
    static func news(_ since: String) async throws -> (any: Bool, next: String) {
        struct Page: Decodable {
            struct Change: Decodable { let fileId: String? }
            let changes: [Change]
            let nextPageToken: String?
            let newStartPageToken: String?
        }
        var any = false, token = since
        while true {
            let page = try JSONDecoder().decode(Page.self, from: await call(home + "changes", ["pageToken": token, "pageSize": "1000", "fields": "nextPageToken,newStartPageToken,changes(fileId)"]))
            any = any || !page.changes.isEmpty
            guard let next = page.nextPageToken else { return (any, page.newStartPageToken ?? token) }
            token = next
        }
    }

    // MARK: Changing

    static func folder(_ name: String, _ notes: [String: String]) async throws -> DriveFile {
        let about = try JSONSerialization.data(withJSONObject: ["name": name, "mimeType": DriveFile.folderType, "appProperties": notes] as [String: Any])
        return try JSONDecoder().decode(DriveFile.self, from: await call(files, ["fields": DriveFile.fields], "POST", about, "application/json; charset=UTF-8"))
    }

    /// Makes a file, or gives the one with this id new bytes.
    static func save(_ data: Data, _ name: String, _ type: String, id: String? = nil, parent: String? = nil, notes: [String: String]? = nil) async throws -> DriveFile {
        var about: [String: Any] = ["name": name, "mimeType": type]
        if id == nil { (about["parents"], about["appProperties"]) = (parent.map { [$0] }, notes) }
        let words = try JSONSerialization.data(withJSONObject: about), address = uploads + (id.map { "/" + $0 } ?? ""), way = id == nil ? "POST" : "PATCH"
        // Google takes up to 5 MB in one go.
        if data.count < 4_000_000 {
            let line = "open-write-" + UUID().uuidString
            var body = Data("--\(line)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n".utf8)
            body += words + Data("\r\n--\(line)\r\nContent-Type: \(type)\r\n\r\n".utf8) + data + Data("\r\n--\(line)--\r\n".utf8)
            return try JSONDecoder().decode(DriveFile.self, from: await call(address, ["uploadType": "multipart", "fields": DriveFile.fields], way, body, "multipart/related; boundary=" + line))
        }
        let (_, start) = try await answer(address, ["uploadType": "resumable", "fields": DriveFile.fields], way, words, "application/json; charset=UTF-8", ["X-Upload-Content-Type": type, "X-Upload-Content-Length": String(data.count)])
        guard let place = start.value(forHTTPHeaderField: "Location") else { throw Refused(status: 500, reason: "", message: "") }
        return try JSONDecoder().decode(DriveFile.self, from: await call(place, [:], "PUT", data, type))
    }

    /// Into the bin on Drive, where the user can still find it for 30 days.
    static func bin(_ id: String) async throws {
        do {
            _ = try await call(files + "/" + id, ["fields": "id"], "PATCH", Data(#"{"trashed":true}"#.utf8), "application/json; charset=UTF-8")
        } catch let error as Refused where error.status == 404 {}
    }

    // MARK: One call

    private static func call(_ address: String, _ items: [String: String?], _ way: String = "GET", _ body: Data? = nil, _ type: String? = nil) async throws -> Data {
        try await answer(address, items, way, body, type).0
    }

    private static func answer(_ address: String, _ items: [String: String?], _ way: String, _ body: Data?, _ type: String?, _ heads: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        var parts = URLComponents(string: address)!
        // The address of an upload brings its own.
        if !items.isEmpty { parts.queryItems = items.compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } } }
        // A plus sign would arrive as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var request = URLRequest(url: parts.url!, timeoutInterval: 60)
        (request.httpMethod, request.httpBody) = (way, body)
        if let type { request.setValue(type, forHTTPHeaderField: "Content-Type") }
        for (name, value) in heads { request.setValue(value, forHTTPHeaderField: name) }
        var fresh = false, waits = [1.0, 3.0]
        while true {
            request.setValue("Bearer " + (try await Google.shared.token(fresh: fresh)), forHTTPHeaderField: "Authorization")
            let (data, response) = try await (CommandLine.arguments.contains("drive") ? Heaven.answer(request) : URLSession.own.data(for: request))
            let http = response as! HTTPURLResponse
            if (200...299).contains(http.statusCode) { return (data, http) }
            if http.statusCode == 401 {
                if fresh { throw Google.SignedOut() }
                fresh = true
                continue
            }
            let error = refusal(http.statusCode, data)
            guard error.busy, !waits.isEmpty else { throw error }
            try await Task.sleep(for: .seconds(waits.removeFirst()))
        }
    }

    private static func refusal(_ status: Int, _ body: Data) -> Refused {
        let error = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["error"] as? [String: Any]
        let reason = (error?["errors"] as? [[String: Any]])?.first?["reason"] as? String
        return Refused(status: status, reason: reason ?? "", message: error?["message"] as? String ?? "error \(status).")
    }
}
