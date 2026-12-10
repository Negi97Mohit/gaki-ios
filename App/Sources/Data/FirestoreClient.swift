import Foundation

struct FSValue: Codable, Sendable, Equatable {
    var stringValue: String?
    var integerValue: String?
    var booleanValue: Bool?
    var timestampValue: String?

    static func string(_ value: String) -> FSValue { FSValue(stringValue: value) }
}

struct FSDocument: Codable, Sendable, Equatable {
    var name: String
    var fields: [String: FSValue]?

    /// Last path component, i.e. the document ID.
    var id: String { name.split(separator: "/").last.map(String.init) ?? name }

    func string(_ key: String) -> String? { fields?[key]?.stringValue }

    func int(_ key: String) -> Int? {
        if let raw = fields?[key]?.integerValue { return Int(raw) }
        return nil
    }
}

struct FSFilter: Sendable {
    var field: String
    var op: String
    var value: String

    static func equal(_ field: String, _ value: String) -> FSFilter {
        FSFilter(field: field, op: "EQUAL", value: value)
    }
}

enum FirestoreError: LocalizedError, Equatable {
    case notConfigured
    case permissionDenied
    case network
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "The app isn't connected to Firebase yet."
        case .permissionDenied: "You don't have permission to see this. Try signing in."
        case .network: "Network error. Check your connection and try again."
        case .server(let code): "Server error (\(code))."
        }
    }
}

/// Firestore over its REST API, authorised with the Firebase ID token. Same database and collections as GAKI web.
actor FirestoreClient {
    typealias TokenProvider = @Sendable () async -> String?

    private let projectID: String
    private let bundleIdentifier: String
    private let tokenProvider: TokenProvider
    private let urlSession: URLSession

    /// Secret-free diagnostic for the most recent failed Firestore request.
    private(set) var lastDiagnostic: String?

    init(
        projectID: String,
        bundleIdentifier: String = AppConfig.iosBundleID,
        urlSession: URLSession = .shared,
        tokenProvider: @escaping TokenProvider
    ) {
        self.projectID = projectID
        self.bundleIdentifier = bundleIdentifier
        self.urlSession = urlSession
        self.tokenProvider = tokenProvider
    }

    private var documentsRoot: String {
        "https://firestore.googleapis.com/v1/projects/\(projectID)/databases/(default)/documents"
    }

    /// Returns `nil` when the document does not exist.
    func get(_ path: String) async throws -> FSDocument? {
        guard let url = URL(string: "\(documentsRoot)/\(path)") else { throw FirestoreError.notConfigured }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        let (data, status) = try await send(request, allowNotFound: true)
        if status == 404 { return nil }
        return try JSONDecoder().decode(FSDocument.self, from: data)
    }

    /// Creates the document or updates only the given fields.
    func upsert(_ path: String, fields: [String: FSValue]) async throws {
        guard var components = URLComponents(string: "\(documentsRoot)/\(path)") else { throw FirestoreError.notConfigured }
        components.queryItems = fields.keys.sorted().map { URLQueryItem(name: "updateMask.fieldPaths", value: $0) }
        guard let url = components.url else { throw FirestoreError.notConfigured }
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(FieldsBody(fields: fields))
        _ = try await send(request)
    }

    func create(collection: String, fields: [String: FSValue]) async throws -> FSDocument {
        guard let url = URL(string: "\(documentsRoot)/\(collection)") else { throw FirestoreError.notConfigured }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(FieldsBody(fields: fields))
        let (data, _) = try await send(request)
        return try JSONDecoder().decode(FSDocument.self, from: data)
    }

    /// `name` is the full resource name returned in `FSDocument.name`.
    func delete(name: String) async throws {
        guard let url = URL(string: "https://firestore.googleapis.com/v1/\(name)") else { throw FirestoreError.notConfigured }
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        _ = try await send(request, allowNotFound: true)
    }

    func query(
        collection: String,
        filters: [FSFilter] = [],
        orderBy: String? = nil,
        descending: Bool = false,
        limit: Int = 50
    ) async throws -> [FSDocument] {
        guard let url = URL(string: "\(documentsRoot):runQuery") else { throw FirestoreError.notConfigured }
        var structured: [String: Any] = [
            "from": [["collectionId": collection]],
            "limit": limit
        ]
        let nodes: [[String: Any]] = filters.map { filter in
            [
                "fieldFilter": [
                    "field": ["fieldPath": filter.field],
                    "op": filter.op,
                    "value": ["stringValue": filter.value]
                ] as [String: Any]
            ]
        }
        if nodes.count == 1, let only = nodes.first {
            structured["where"] = only
        } else if nodes.count > 1 {
            structured["where"] = ["compositeFilter": ["op": "AND", "filters": nodes] as [String: Any]]
        }
        if let orderBy {
            structured["orderBy"] = [[
                "field": ["fieldPath": orderBy],
                "direction": descending ? "DESCENDING" : "ASCENDING"
            ] as [String: Any]]
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["structuredQuery": structured])
        let (data, _) = try await send(request)
        let items = try JSONDecoder().decode([QueryItem].self, from: data)
        return items.compactMap(\.document)
    }

    private func send(_ request: URLRequest, allowNotFound: Bool = false) async throws -> (Data, Int) {
        var request = request
        request.setValue(bundleIdentifier, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        if let token = await tokenProvider() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        lastDiagnostic = nil
        let method = request.httpMethod ?? "GET"
        do {
            let (data, response) = try await urlSession.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                lastDiagnostic = "firestore[\(method)] non-HTTP response"
                throw FirestoreError.network
            }
            switch http.statusCode {
            case 200..<300: return (data, http.statusCode)
            case 404 where allowNotFound: return (data, 404)
            case 401, 403:
                let detail = Self.extractErrorDetail(from: data) ?? "PERMISSION_DENIED"
                lastDiagnostic = "firestore[\(method)] HTTP \(http.statusCode): \(detail)"
                throw FirestoreError.permissionDenied
            default:
                let detail = Self.extractErrorDetail(from: data)
                lastDiagnostic = detail.map { "firestore[\(method)] HTTP \(http.statusCode): \($0)" }
                    ?? "firestore[\(method)] HTTP \(http.statusCode)"
                throw FirestoreError.server(http.statusCode)
            }
        } catch let error as FirestoreError {
            throw error
        } catch let error as URLError {
            lastDiagnostic = "firestore[\(method)] network URLError \(error.code.rawValue)"
            throw FirestoreError.network
        }
    }

    private static func extractErrorDetail(from data: Data) -> String? {
        guard let body = try? JSONDecoder().decode(FirestoreErrorBody.self, from: data),
              let inner = body.error else { return nil }
        let reason = inner.details?.compactMap(\.reason).first(where: { !$0.isEmpty })
        return reason ?? inner.status ?? inner.message
    }
}

private struct FirestoreErrorBody: Decodable {
    struct Detail: Decodable { let reason: String? }
    struct Inner: Decodable {
        let message: String?
        let status: String?
        let details: [Detail]?
    }
    let error: Inner?
}

private struct FieldsBody: Encodable {
    let fields: [String: FSValue]
}

private struct QueryItem: Decodable {
    let document: FSDocument?
}
