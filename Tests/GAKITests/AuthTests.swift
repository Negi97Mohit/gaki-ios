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
