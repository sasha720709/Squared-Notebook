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

/// The few calls to Google Drive that the app needs. Nothing here deletes for good:
/// what goes, goes to Drive's bin.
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
            let page = try JSONDecoder().decode(Page.self, from: await call("GET", files, items))
            all += page.files
            next = page.nextPageToken
        } while next != nil
        return all
    }

    /// The file if it still exists outside the bin. A new file can take a moment to show up
    /// in lists, so nothing counts as gone before it was asked for by its id.
    static func look(_ id: String?) async throws -> DriveFile? {
        guard let id else { return nil }
        do {
            let file = try JSONDecoder().decode(DriveFile.self, from: await call("GET", files + "/" + id, ["fields": DriveFile.fields]))
            return file.trashed == true ? nil : file
        } catch let error as Refused where error.status == 404 {
            return nil
        }
    }

    static func download(_ id: String) async throws -> Data { try await call("GET", files + "/" + id, ["alt": "media"]) }

    /// A Google Doc, Sheet or Slides in another format.
    static func export(_ id: String, as type: String) async throws -> Data {
        try await call("GET", files + "/" + id + "/export", ["mimeType": type])
    }

    // MARK: Changing

    static func makeFolder(_ name: String, in parent: String?, _ properties: [String: String]) async throws -> DriveFile {
        var about: [String: Any] = ["name": name, "mimeType": DriveFile.folderType, "appProperties": properties]
        if let parent { about["parents"] = [parent] }
        return try JSONDecoder().decode(DriveFile.self, from: await call("POST", files, ["fields": DriveFile.fields], json: about))
    }

    static func change(_ id: String, name: String? = nil, from: String? = nil, to: String? = nil, properties: [String: String]? = nil, trash: Bool = false) async throws -> DriveFile {
        var about: [String: Any] = [:], items = ["fields": DriveFile.fields]
        if let name { about["name"] = name }
        if let properties { about["appProperties"] = properties }
        if trash { about["trashed"] = true }
        if let to {
            items["addParents"] = to
            items["removeParents"] = from
        }
        return try JSONDecoder().decode(DriveFile.self, from: await call("PATCH", files + "/" + id, items, json: about))
    }

    /// A new file, or a new version of the file `over`.
    static func put(_ data: Data, name: String, type: String, in parent: String, over: String? = nil, _ properties: [String: String] = [:]) async throws -> DriveFile {
        var about: [String: Any] = ["name": name]
        if !properties.isEmpty { about["appProperties"] = properties }
        if over == nil {
            about["parents"] = [parent]
            about["mimeType"] = type
        }
        let (_, response) = try await send(over == nil ? "POST" : "PATCH", over.map { uploads + "/" + $0 } ?? uploads,
                                           ["uploadType": "resumable", "fields": DriveFile.fields], json: about,
                                           headers: ["X-Upload-Content-Type": type, "X-Upload-Content-Length": String(data.count)])
        guard let place = response.value(forHTTPHeaderField: "Location").flatMap(URL.init) else {
            throw Refused(status: response.statusCode, reason: "", message: "the upload didn't start.")
        }
        var request = URLRequest(url: place, timeoutInterval: 300)
        request.httpMethod = "PUT"
        request.setValue(type, forHTTPHeaderField: "Content-Type")
        let (answer, done) = try await URLSession.shared.upload(for: request, from: data)
        guard let done = done as? HTTPURLResponse, (200...201).contains(done.statusCode) else {
            throw refusal((done as? HTTPURLResponse)?.statusCode ?? 0, answer)
        }
        return try JSONDecoder().decode(DriveFile.self, from: answer)
    }

    // MARK: One call

    private static func call(_ method: String, _ address: String, _ items: [String: String?], json: [String: Any]? = nil) async throws -> Data {
        try await send(method, address, items, json: json).0
    }

    private static func send(_ method: String, _ address: String, _ items: [String: String?], json: [String: Any]? = nil, headers: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        var parts = URLComponents(string: address)!
        parts.queryItems = items.compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
        // A plus sign would arrive as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var request = URLRequest(url: parts.url!, timeoutInterval: 60)
        request.httpMethod = method
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        if let json {
            request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
        }
        for fresh in [false, true] {
            request.setValue("Bearer " + (try await Google.shared.token(fresh: fresh)), forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: request)
            let http = response as! HTTPURLResponse
            if (200...299).contains(http.statusCode) { return (data, http) }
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
