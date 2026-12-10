import AuthenticationServices
import XCTest
@testable import GAKI

final class AuthErrorTests: XCTestCase {
    func testFirebaseCodesMapToFriendlyErrors() {
        XCTAssertEqual(AuthError.from(firebaseCode: "EMAIL_EXISTS"), .emailInUse)
        XCTAssertEqual(AuthError.from(firebaseCode: "INVALID_LOGIN_CREDENTIALS"), .invalidCredentials)
        XCTAssertEqual(AuthError.from(firebaseCode: "INVALID_PASSWORD"), .invalidCredentials)
        XCTAssertEqual(AuthError.from(firebaseCode: "EMAIL_NOT_FOUND"), .invalidCredentials)
        XCTAssertEqual(AuthError.from(firebaseCode: "WEAK_PASSWORD : Password should be at least 6 characters"), .weakPassword)
        XCTAssertEqual(AuthError.from(firebaseCode: "INVALID_EMAIL"), .invalidEmail)
        XCTAssertEqual(AuthError.from(firebaseCode: "TOO_MANY_ATTEMPTS_TRY_LATER"), .tooManyAttempts)
        XCTAssertEqual(AuthError.from(firebaseCode: "CREDENTIAL_TOO_OLD_LOGIN_AGAIN"), .requiresRecentLogin)
    }

    func testUnknownCodeBecomesServerError() {
        if case .server(let message) = AuthError.from(firebaseCode: "SOMETHING_NEW") {
            XCTAssertTrue(message.contains("SOMETHING_NEW"))
        } else {
            XCTFail("Expected a server error")
        }
    }

    func testSessionExpiry() {
        let fresh = AuthSession(uid: "u", email: "a@b.c", displayName: nil, photoURL: nil,
                                idToken: "t", refreshToken: "r", expiresAt: Date().addingTimeInterval(3600))
        let stale = AuthSession(uid: "u", email: "a@b.c", displayName: nil, photoURL: nil,
                                idToken: "t", refreshToken: "r", expiresAt: Date().addingTimeInterval(30))
        XCTAssertFalse(fresh.isExpiringSoon)
        XCTAssertTrue(stale.isExpiringSoon)
    }
}

final class OAuthHelpersTests: XCTestCase {
    func testPKCEChallengeMatchesRFC7636Vector() {
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        XCTAssertEqual(OAuthHelpers.pkceChallenge(for: verifier), "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testRandomStringIsURLSafeAndUnique() {
        let first = OAuthHelpers.randomString()
        let second = OAuthHelpers.randomString()
        XCTAssertNotEqual(first, second)
        XCTAssertFalse(first.contains("+") || first.contains("/") || first.contains("="))
    }

    func testSHA256Hex() {
        XCTAssertEqual(
            OAuthHelpers.sha256Hex("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }
}

final class AppConfigTests: XCTestCase {
    func testGoogleRedirectSchemeIsReversedClientID() {
        let config = AppConfig(firebaseAPIKey: "k", firebaseProjectID: "p",
                               googleClientID: "123-abc.apps.googleusercontent.com")
        XCTAssertEqual(config.googleRedirectScheme, "com.googleusercontent.apps.123-abc")
        XCTAssertTrue(config.isGoogleConfigured)
    }

    func testEmptyConfigIsNotConfigured() {
        let config = AppConfig()
        XCTAssertFalse(config.isAuthConfigured)
        XCTAssertFalse(config.isGoogleConfigured)
        XCTAssertNil(config.googleRedirectScheme)
    }
}

@MainActor
final class AuthModelTests: XCTestCase {
    private let testConfig = AppConfig(
        firebaseAPIKey: "test-api-key",
        firebaseProjectID: "gaki-test",
        googleClientID: "123-abc.apps.googleusercontent.com"
    )

    override func tearDown() {
        MockURLProtocol.setHandler(nil)
        super.tearDown()
    }

    func testBootstrapWithoutConfigurationIsSignedOut() async {
        let model = AuthModel(config: AppConfig(), urlSession: MockURLProtocol.makeSession(), sessionStorage: InMemorySessionStorage())
        await model.bootstrap()
        XCTAssertEqual(model.phase, .signedOut)
        XCTAssertFalse(model.isSignedIn)
    }

    func testRequireSignInPresentsSheetWhenSignedOut() {
        let model = AuthModel(config: AppConfig(), urlSession: MockURLProtocol.makeSession(), sessionStorage: InMemorySessionStorage())
        XCTAssertFalse(model.requireSignIn())
        XCTAssertTrue(model.isAuthSheetPresented)
    }

    func testLoadProfileFailureEntersExplicitRetryStateAndDoesNotMarkSignedIn() async {
        let session = AuthSession(
            uid: "uid-1",
            email: "mo@example.com",
            displayName: "Mo",
            photoURL: nil,
            idToken: "id-tok",
            refreshToken: "ref-tok",
            expiresAt: Date().addingTimeInterval(3600)
        )
        let storage = InMemorySessionStorage(session)
        let attempts = RequestRecorder()

        MockURLProtocol.setHandler { request in
            attempts.append(request)
            if attempts.count == 1 {
                return MockURLProtocol.response(
                    for: request,
                    statusCode: 503,
                    json: #"{"error":{"code":503,"message":"Unavailable","status":"UNAVAILABLE"}}"#
                )
            }
            return MockURLProtocol.response(
                for: request,
                statusCode: 200,
                json: #"{"name":"projects/gaki-test/databases/(default)/documents/users/uid-1","fields":{"id":{"stringValue":"uid-1"},"email":{"stringValue":"mo@example.com"},"username":{"stringValue":"mo"},"display_name":{"stringValue":"Mo"}}}"#
            )
        }

        let model = AuthModel(config: testConfig, urlSession: MockURLProtocol.makeSession(), sessionStorage: storage)
        await model.bootstrap()

        XCTAssertEqual(model.phase, .profileError)
        XCTAssertFalse(model.isSignedIn)
        XCTAssertNil(model.profile)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertTrue(model.diagnostic?.contains("UNAVAILABLE") == true)
        XCTAssertNotNil(storage.loadSession())

        await model.retryLoadProfile()

        XCTAssertEqual(model.phase, .signedIn)
        XCTAssertTrue(model.isSignedIn)
        XCTAssertEqual(model.profile?.username, "mo")
        XCTAssertNil(model.errorMessage)
        XCTAssertNil(model.diagnostic)
    }

    func testBootstrapSignsOutCleanlyWhenRefreshTokenIsInvalid() async {
        let expired = AuthSession(
            uid: "uid-1",
            email: "mo@example.com",
            displayName: "Mo",
            photoURL: nil,
            idToken: "old-id-tok",
            refreshToken: "bad-refresh-tok",
            expiresAt: Date().addingTimeInterval(-60)
        )
        let storage = InMemorySessionStorage(expired)

        MockURLProtocol.setHandler { request in
            XCTAssertEqual(request.url?.host, "securetoken.googleapis.com")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier"), AppConfig.iosBundleID)
            return MockURLProtocol.response(
                for: request,
                statusCode: 400,
                json: #"{"error":{"code":400,"message":"TOKEN_EXPIRED","status":"INVALID_ARGUMENT"}}"#
            )
        }

        let model = AuthModel(config: testConfig, urlSession: MockURLProtocol.makeSession(), sessionStorage: storage)
        await model.bootstrap()

        XCTAssertEqual(model.phase, .signedOut)
        XCTAssertFalse(model.isSignedIn)
        XCTAssertNil(model.session)
        XCTAssertNil(model.profile)
        XCTAssertNil(storage.loadSession())
        XCTAssertEqual(model.errorMessage, AuthError.sessionExpired.localizedDescription)
        XCTAssertTrue(model.diagnostic?.contains("TOKEN_EXPIRED") == true)
    }

    func testEmailSignInSetsDiagnosticWithFirebaseErrorCodeWithoutSecrets() async {
        let recorder = RequestRecorder()
        MockURLProtocol.setHandler { request in
            recorder.append(request)
            return MockURLProtocol.response(
                for: request,
                statusCode: 400,
                json: #"{"error":{"code":400,"message":"INVALID_LOGIN_CREDENTIALS"}}"#
            )
        }

        let model = AuthModel(config: testConfig, urlSession: MockURLProtocol.makeSession(), sessionStorage: InMemorySessionStorage())
        await model.bootstrap()
        await model.signIn(email: "user@example.com", password: "SuperSecretPassword!")

        XCTAssertEqual(model.phase, .signedOut)
        XCTAssertEqual(model.errorMessage, AuthError.invalidCredentials.localizedDescription)
        XCTAssertTrue(model.diagnostic?.contains("INVALID_LOGIN_CREDENTIALS") == true)
        XCTAssertTrue(model.diagnostic?.contains("accounts:signInWithPassword") == true)
        XCTAssertFalse(model.diagnostic?.contains("SuperSecretPassword!") == true)
        XCTAssertFalse(model.diagnostic?.contains("user@example.com") == true)
        XCTAssertFalse(model.diagnostic?.contains("test-api-key") == true)
        XCTAssertEqual(recorder.requests.first?.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier"), AppConfig.iosBundleID)
    }

    func testEmailSignUpSetsDiagnosticWithFirebaseErrorCodeWithoutSecrets() async {
        MockURLProtocol.setHandler { request in
            return MockURLProtocol.response(
                for: request,
                statusCode: 400,
                json: #"{"error":{"code":400,"message":"EMAIL_EXISTS"}}"#
            )
        }

        let model = AuthModel(config: testConfig, urlSession: MockURLProtocol.makeSession(), sessionStorage: InMemorySessionStorage())
        await model.bootstrap()
        await model.signUp(email: "user@example.com", password: "SuperSecretPassword!")

        XCTAssertEqual(model.phase, .signedOut)
        XCTAssertEqual(model.errorMessage, AuthError.emailInUse.localizedDescription)
        XCTAssertTrue(model.diagnostic?.contains("EMAIL_EXISTS") == true)
        XCTAssertTrue(model.diagnostic?.contains("accounts:signUp") == true)
        XCTAssertFalse(model.diagnostic?.contains("SuperSecretPassword!") == true)
    }

    func testGoogleSignInFirebaseExchangeSetsDiagnosticWithErrorCodeWithoutTokens() async {
        let googleSession = MockURLProtocol.makeSession()
        let google = GoogleSignIn(config: testConfig, urlSession: googleSession) { authURL, _, completion in
            let items = URLComponents(url: authURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let state = items.first(where: { $0.name == "state" })?.value ?? ""
            return FakeWebAuthSession {
                let callback = URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?state=\(state)&code=oauth-code")!
                DispatchQueue.global().async {
                    completion(callback, nil)
                }
                return true
            }
        }

        MockURLProtocol.setHandler { request in
            if request.url?.host == "oauth2.googleapis.com" {
                return MockURLProtocol.response(
                    for: request,
                    statusCode: 200,
                    json: #"{"id_token":"google-secret-id-token"}"#
                )
            }
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier"), AppConfig.iosBundleID)
            return MockURLProtocol.response(
                for: request,
                statusCode: 403,
                json: #"{"error":{"code":403,"message":"Requests from this ios client application com.gaki.ios are blocked.","status":"PERMISSION_DENIED","details":[{"reason":"API_KEY_IOS_APP_BLOCKED"}]}}"#
            )
        }

        let model = AuthModel(
            config: testConfig,
            urlSession: googleSession,
            sessionStorage: InMemorySessionStorage(),
            google: google
        )
        await model.bootstrap()
        await model.signInWithGoogle()

        XCTAssertEqual(model.phase, .signedOut)
        XCTAssertTrue(model.diagnostic?.contains("API_KEY_IOS_APP_BLOCKED") == true)
        XCTAssertFalse(model.diagnostic?.contains("google-secret-id-token") == true)
        XCTAssertFalse(model.diagnostic?.contains("oauth-code") == true)
    }
}

final class FirebaseAuthServiceTests: XCTestCase {
    private let testConfig = AppConfig(firebaseAPIKey: "test-key", firebaseProjectID: "gaki-test")

    override func tearDown() {
        MockURLProtocol.setHandler(nil)
        super.tearDown()
    }

    func testIdentityToolkitAndSecureTokenRequestsSendIOSBundleIdentifierHeader() async throws {
        let recorder = RequestRecorder()
        let storage = InMemorySessionStorage()
        let service = FirebaseAuthService(config: testConfig, urlSession: MockURLProtocol.makeSession(), storage: storage)

        MockURLProtocol.setHandler { request in
            recorder.append(request)
            if request.url?.host == "identitytoolkit.googleapis.com" {
                return MockURLProtocol.response(
                    for: request,
                    statusCode: 200,
                    json: #"{"idToken":"tok-1","refreshToken":"ref-1","expiresIn":"10","localId":"u1","email":"a@b.com"}"#
                )
            }
            return MockURLProtocol.response(
                for: request,
                statusCode: 200,
                json: #"{"id_token":"tok-2","refresh_token":"ref-2","expires_in":"3600"}"#
            )
        }

        let signedIn = try await service.signIn(email: "a@b.com", password: "password123")
        XCTAssertEqual(signedIn.uid, "u1")

        // Force token refresh on next idToken() call by storing an expiring session
        let expiring = AuthSession(
            uid: "u1",
            email: "a@b.com",
            displayName: nil,
            photoURL: nil,
            idToken: "tok-1",
            refreshToken: "ref-1",
            expiresAt: Date().addingTimeInterval(30)
        )
        let refreshingStorage = InMemorySessionStorage(expiring)
        let refreshingService = FirebaseAuthService(config: testConfig, urlSession: MockURLProtocol.makeSession(), storage: refreshingStorage)
        let freshToken = try await refreshingService.idToken()
        XCTAssertEqual(freshToken, "tok-2")

        XCTAssertEqual(recorder.requests.count, 2)
        for request in recorder.requests {
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier"), AppConfig.iosBundleID)
        }
        XCTAssertEqual(recorder.requests[0].url?.host, "identitytoolkit.googleapis.com")
        XCTAssertEqual(recorder.requests[1].url?.host, "securetoken.googleapis.com")
    }

    func testRefreshNetworkFailurePreservesStoredSession() async {
        let expiring = AuthSession(
            uid: "u1",
            email: "a@b.com",
            displayName: nil,
            photoURL: nil,
            idToken: "tok-1",
            refreshToken: "ref-1",
            expiresAt: Date().addingTimeInterval(30)
        )
        let storage = InMemorySessionStorage(expiring)
        let service = FirebaseAuthService(config: testConfig, urlSession: MockURLProtocol.makeSession(), storage: storage)

        MockURLProtocol.setHandler { _ in
            throw URLError(.notConnectedToInternet)
        }

        do {
            _ = try await service.idToken()
            XCTFail("Expected network error")
        } catch let error as AuthError {
            XCTAssertEqual(error, .network)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertNotNil(storage.loadSession())
    }
}

@MainActor
final class GoogleSignInConcurrencyTests: XCTestCase {
    private let testConfig = AppConfig(
        firebaseAPIKey: "test-key",
        firebaseProjectID: "gaki-test",
        googleClientID: "123-abc.apps.googleusercontent.com"
    )

    func testCompletionHandlerOffMainThreadSucceedsWithoutCrashing() async throws {
        let expected = URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?state=s1&code=c1")!
        let google = GoogleSignIn(config: testConfig) { _, _, completion in
            FakeWebAuthSession {
                DispatchQueue.global(qos: .userInitiated).async {
                    completion(expected, nil)
                }
                return true
            }
        }

        let callback = try await google.authenticate(url: URL(string: "https://accounts.google.com")!, scheme: "com.googleusercontent.apps.123-abc")
        XCTAssertEqual(callback, expected)
    }

    func testStartReturningFalseDoesNotDoubleResumeWhenCompletionAlsoFires() async {
        let expected = URL(string: "com.googleusercontent.apps.123-abc:/oauth2redirect?state=s1&code=c1")!
        let googleSyncBeforeReturn = GoogleSignIn(config: testConfig) { _, _, completion in
            FakeWebAuthSession {
                completion(expected, nil)
                return false
            }
        }

        do {
            let callback = try await googleSyncBeforeReturn.authenticate(
                url: URL(string: "https://accounts.google.com")!,
                scheme: "com.googleusercontent.apps.123-abc"
            )
            XCTAssertEqual(callback, expected)
        } catch {
            XCTFail("Expected completion result without double-resume crash, got: \(error)")
        }

        let googleStartFalseThenCompletion = GoogleSignIn(config: testConfig) { _, _, completion in
            FakeWebAuthSession {
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.02) {
                    completion(expected, nil)
                }
                return false
            }
        }

        do {
            _ = try await googleStartFalseThenCompletion.authenticate(
                url: URL(string: "https://accounts.google.com")!,
                scheme: "com.googleusercontent.apps.123-abc"
            )
            XCTFail("Expected error when start() returns false")
        } catch let error as AuthError {
            XCTAssertEqual(error, .server("Could not open Google sign-in."))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCompletionHandlerMapsCanceledLoginOffMainThread() async {
        let google = GoogleSignIn(config: testConfig) { _, _, completion in
            FakeWebAuthSession {
                DispatchQueue.global().async {
                    completion(nil, ASWebAuthenticationSessionError(.canceledLogin))
                }
                return true
            }
        }

        do {
            _ = try await google.authenticate(url: URL(string: "https://accounts.google.com")!, scheme: "com.googleusercontent.apps.123-abc")
            XCTFail("Expected cancelled")
        } catch let error as AuthError {
            XCTAssertEqual(error, .cancelled)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}

final class GoogleOAuthTests: XCTestCase {
    func testRedirectURIUsesReversedClientIDScheme() {
        XCTAssertEqual(
            GoogleOAuth.redirectURI(scheme: "com.googleusercontent.apps.123-abc"),
            "com.googleusercontent.apps.123-abc:/oauth2redirect"
        )
    }

    func testAuthorizationURLCarriesPKCEAndState() throws {
        let url = try XCTUnwrap(GoogleOAuth.authorizationURL(
            clientID: "123-abc.apps.googleusercontent.com",
            redirectURI: "com.googleusercontent.apps.123-abc:/oauth2redirect",
            codeChallenge: "challenge",
            state: "xyz"
        ))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        XCTAssertEqual(url.host, "accounts.google.com")
        XCTAssertEqual(value("client_id"), "123-abc.apps.googleusercontent.com")
        XCTAssertEqual(value("response_type"), "code")
        XCTAssertEqual(value("code_challenge"), "challenge")
        XCTAssertEqual(value("code_challenge_method"), "S256")
        XCTAssertEqual(value("state"), "xyz")
        XCTAssertEqual(value("redirect_uri"), "com.googleusercontent.apps.123-abc:/oauth2redirect")
    }

    func testAuthorizationCodeParsing() throws {
        let ok = try XCTUnwrap(URL(string: "com.googleusercontent.apps.1:/oauth2redirect?state=s1&code=abc"))
        XCTAssertEqual(try GoogleOAuth.authorizationCode(from: ok, expectedState: "s1"), "abc")
    }

    func testStateMismatchIsRejected() throws {
        let url = try XCTUnwrap(URL(string: "com.googleusercontent.apps.1:/oauth2redirect?state=other&code=abc"))
        XCTAssertThrowsError(try GoogleOAuth.authorizationCode(from: url, expectedState: "s1"))
    }

    func testAccessDeniedIsTreatedAsCancel() throws {
        let url = try XCTUnwrap(URL(string: "com.googleusercontent.apps.1:/oauth2redirect?error=access_denied&state=s1"))
        XCTAssertThrowsError(try GoogleOAuth.authorizationCode(from: url, expectedState: "s1")) { error in
            XCTAssertEqual(error as? AuthError, .cancelled)
        }
    }

    func testMissingCodeIsAnError() throws {
        let url = try XCTUnwrap(URL(string: "com.googleusercontent.apps.1:/oauth2redirect?state=s1"))
        XCTAssertThrowsError(try GoogleOAuth.authorizationCode(from: url, expectedState: "s1"))
    }

    func testTokenFailureMapping() {
        let invalidClient = Data(#"{"error":"invalid_client","error_description":"Unauthorized"}"#.utf8)
        XCTAssertEqual(GoogleOAuth.tokenFailure(statusCode: 401, body: invalidClient), .googleRejected("invalid_client"))

        let expired = Data(#"{"error":"invalid_grant","error_description":"Bad Request"}"#.utf8)
        if case .server = GoogleOAuth.tokenFailure(statusCode: 400, body: expired) {} else { XCTFail("Expected server error") }

        let mismatch = Data(#"{"error":"invalid_grant","error_description":"redirect_uri mismatch"}"#.utf8)
        XCTAssertEqual(GoogleOAuth.tokenFailure(statusCode: 400, body: mismatch), .googleRejected("invalid_grant"))

        if case .server(let message) = GoogleOAuth.tokenFailure(statusCode: 500, body: Data("oops".utf8)) {
            XCTAssertTrue(message.contains("http_500"))
        } else {
            XCTFail("Expected server error")
        }
    }

    func testFirebaseGoogleCodesMapToSpecificErrors() {
        XCTAssertEqual(AuthError.from(firebaseCode: "INVALID_IDP_RESPONSE : bad audience"), .googleRejected("INVALID_IDP_RESPONSE : bad audience"))
        XCTAssertEqual(AuthError.from(firebaseCode: "FEDERATED_USER_ID_ALREADY_LINKED"), .accountNeedsLinking)
    }

    func testGoogleMessagesAreSpecific() {
        XCTAssertTrue(AuthError.googleNotConfigured.localizedDescription.contains("GAKI_GOOGLE_CLIENT_ID"))
        XCTAssertTrue(AuthError.googleRejected("x").localizedDescription.contains("client ID"))
        XCTAssertTrue(AuthError.network.localizedDescription.contains("Network"))
        XCTAssertTrue(AuthError.cancelled.localizedDescription.contains("cancelled"))
    }
}
