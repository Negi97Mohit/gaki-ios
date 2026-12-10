import XCTest
@testable import GAKI

final class DataTests: XCTestCase {
    override func tearDown() {
        MockURLProtocol.setHandler(nil)
        super.tearDown()
    }

    func testFirestoreRequestsIncludeIOSBundleIdentifierHeader() async throws {
        let recorder = RequestRecorder()
        MockURLProtocol.setHandler { request in
            recorder.append(request)
            if request.url?.absoluteString.contains(":runQuery") == true {
                return MockURLProtocol.response(for: request, statusCode: 200, json: "[]")
            }
            return MockURLProtocol.response(
                for: request,
                statusCode: 200,
                json: #"{"name":"projects/p/databases/(default)/documents/users/u1","fields":{"id":{"stringValue":"u1"}}}"#
            )
        }

        let client = FirestoreClient(projectID: "p", urlSession: MockURLProtocol.makeSession()) { "id-token" }
        _ = try await client.get("users/u1")
        try await client.upsert("users/u1", fields: ["bio": .string("hi")])
        _ = try await client.create(collection: "follows", fields: ["follower_id": .string("u1")])
        _ = try await client.query(collection: "users")
        try await client.delete(name: "projects/p/databases/(default)/documents/users/u1")

        XCTAssertEqual(recorder.requests.count, 5)
        for request in recorder.requests {
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier"), AppConfig.iosBundleID)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer id-token")
        }
    }

    func testFirestoreDocumentDecodingAndProfileMapping() throws {
        let json = """
        {
          "name": "projects/p/databases/(default)/documents/users/abc123",
          "fields": {
            "id": { "stringValue": "abc123" },
            "email": { "stringValue": "mo@example.com" },
            "username": { "stringValue": "mo" },
            "display_name": { "stringValue": "Mo" },
            "bio": { "stringValue": "Streams on weekends" },
            "followers": { "integerValue": "42" },
            "ignored": { "mapValue": { "fields": {} } }
          }
        }
        """
        let doc = try JSONDecoder().decode(FSDocument.self, from: Data(json.utf8))
        XCTAssertEqual(doc.id, "abc123")
        XCTAssertEqual(doc.int("followers"), 42)
        let profile = UserProfile(document: doc)
        XCTAssertEqual(profile.username, "mo")
        XCTAssertEqual(profile.displayName, "Mo")
        XCTAssertEqual(profile.bio, "Streams on weekends")
        XCTAssertEqual(profile.initials, "M")
    }

    func testProfileFallsBackToEmailPrefix() throws {
        let json = #"{ "name": "projects/p/databases/(default)/documents/users/u1", "fields": { "email": { "stringValue": "jane@example.com" } } }"#
        let doc = try JSONDecoder().decode(FSDocument.self, from: Data(json.utf8))
        let profile = UserProfile(document: doc)
        XCTAssertEqual(profile.username, "jane")
        XCTAssertEqual(profile.displayName, "jane")
    }

    func testUsernameRules() {
        XCTAssertNotNil(UsernameRules.validationMessage(for: "ab"))
        XCTAssertNotNil(UsernameRules.validationMessage(for: "has space"))
        XCTAssertNotNil(UsernameRules.validationMessage(for: String(repeating: "a", count: 30)))
        XCTAssertNil(UsernameRules.validationMessage(for: "Gaki_Fan-9"))
        XCTAssertNotNil(UsernameRules.validationMessage(for: "gaki.fan"))
        XCTAssertEqual(UsernameRules.sanitized("Mo.Hit+9@x"), "mohit9x")
        XCTAssertEqual(UsernameRules.normalized("  GAKI "), "gaki")
    }
}
