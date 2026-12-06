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
    func testBootstrapWithoutConfigurationIsSignedOut() async {
        let model = AuthModel(config: AppConfig())
        await model.bootstrap()
        XCTAssertEqual(model.phase, .signedOut)
        XCTAssertFalse(model.isSignedIn)
    }

    func testRequireSignInPresentsSheetWhenSignedOut() {
        let model = AuthModel(config: AppConfig())
        XCTAssertFalse(model.requireSignIn())
        XCTAssertTrue(model.isAuthSheetPresented)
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
