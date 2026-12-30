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

    static let fields = "id,name,mimeType,modifiedTime,md5Checksum,size,parents,trashed,appProperties"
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

/// The few calls to Google Drive that bringing everything over needs. They only look and download: nothing on Drive
/// is changed or deleted.
enum Drive {
    struct Refused: LocalizedError {
        let status: Int
        let reason: String
        let message: String
        var errorDescription: String? {
            switch (status, reason) {
            case (_, "accessNotConfigured"), (_, "SERVICE_DISABLED"): String(localized: "Switch on the Google Drive API for your Google project, then try again.")
            case (_, "storageQuotaExceeded"): String(localized: "Your Google Drive is full.")
            case (401, _): String(localized: "Sign in to Google again in Settings.")
            case (429, _), (403, "userRateLimitExceeded"), (403, "rateLimitExceeded"), (500..., _): String(localized: "Google Drive is busy. It will try again.")
            default: "Google Drive: " + message
            }
        }
    }

    private static let files = "https://www.googleapis.com/drive/v3/files"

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

    // MARK: One call

    private static func call(_ address: String, _ items: [String: String?]) async throws -> Data {
        var parts = URLComponents(string: address)!
        parts.queryItems = items.compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
        // A plus sign would arrive as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var request = URLRequest(url: parts.url!, timeoutInterval: 60)
        for fresh in [false, true] {
            request.setValue("Bearer " + (try await Google.shared.token(fresh: fresh)), forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.own.data(for: request)
            let http = response as! HTTPURLResponse
            if (200...299).contains(http.statusCode) { return data }
            if http.statusCode == 401, !fresh { continue }
            throw refusal(http.statusCode, data)
        }
        throw Google.SignedOut()
    }

    private static func refusal(_ status: Int, _ body: Data) -> Refused {
        let error = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["error"] as? [String: Any]
        let reason = (error?["errors"] as? [[String: Any]])?.first?["reason"] as? String
        return Refused(status: status, reason: reason ?? "", message: error?["message"] as? String ?? "error \(status).")
    }
}
