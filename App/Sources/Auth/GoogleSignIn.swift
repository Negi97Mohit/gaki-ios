import AuthenticationServices
import Foundation
import os
import UIKit

private let googleLog = Logger(subsystem: "com.gaki.ios", category: "google-signin")

final class WebAuthPresenter: NSObject, ASWebAuthenticationPresentationContextProviding, @unchecked Sendable {
    nonisolated(unsafe) var window: ASPresentationAnchor!

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        window
    }
}

/// Native Google sign-in using OAuth 2.0 code flow with PKCE (no Google SDK).
/// Requires the iOS OAuth client ID (`CLIENT_ID` in the iOS app's GoogleService-Info.plist).
/// The resulting Google ID token is exchanged with Firebase, so the user lands on the same uid as web.
@MainActor
final class GoogleSignIn {
    private let config: AppConfig
    private let presenter = WebAuthPresenter()
    private var activeSession: ASWebAuthenticationSession?

    /// Short, secret-free description of the last failure, shown in the app so it can be pasted back.
    private(set) var lastDetail: String?

    init(config: AppConfig) {
        self.config = config
    }

    /// Returns a Google ID token to exchange with Firebase.
    func signIn() async throws -> String {
        lastDetail = nil
        guard config.isGoogleConfigured, let scheme = config.googleRedirectScheme else {
            let detail = "googleClientID empty=\(config.googleClientID.isEmpty) firebaseConfigured=\(config.isAuthConfigured)"
            lastDetail = detail
            googleLog.error("Google sign-in not configured. \(detail, privacy: .public)")
            throw config.isAuthConfigured ? AuthError.googleNotConfigured : AuthError.notConfigured
        }
        let verifier = OAuthHelpers.randomString(byteCount: 48)
        let state = OAuthHelpers.randomString(byteCount: 16)
        let redirect = GoogleOAuth.redirectURI(scheme: scheme)

        guard let authURL = GoogleOAuth.authorizationURL(
            clientID: config.googleClientID,
            redirectURI: redirect,
            codeChallenge: OAuthHelpers.pkceChallenge(for: verifier),
            state: state
        ) else {
            throw AuthError.googleNotConfigured
        }

        do {
            let callback = try await authenticate(url: authURL, scheme: scheme)
            let code = try GoogleOAuth.authorizationCode(from: callback, expectedState: state)
            return try await exchange(code: code, verifier: verifier, redirect: redirect)
        } catch let error as AuthError {
            if error != .cancelled {
                let detail = lastDetail ?? "google-signin: \(String(describing: error))"
                lastDetail = detail
                googleLog.error("Google sign-in failed. \(detail, privacy: .public)")
            }
            throw error
        }
    }

    private func authenticate(url: URL, scheme: String) async throws -> URL {
        presenter.window = Self.keyWindow()
        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { callbackURL, error in
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else if let authError = error as? ASWebAuthenticationSessionError, authError.code == .canceledLogin {
                    continuation.resume(throwing: AuthError.cancelled)
                } else {
                    let code = (error as NSError?)?.code ?? -1
                    continuation.resume(throwing: AuthError.server("Could not complete Google sign-in (session error \(code))."))
                }
            }
            session.presentationContextProvider = presenter
            session.prefersEphemeralWebBrowserSession = false
            activeSession = session
            if !session.start() {
                continuation.resume(throwing: AuthError.server("Could not open Google sign-in."))
            }
        }
    }

    private func exchange(code: String, verifier: String, redirect: String) async throws -> String {
        guard let url = URL(string: GoogleOAuth.tokenEndpoint) else { throw AuthError.googleNotConfigured }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let fields = [
            "code": code,
            "client_id": config.googleClientID,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirect
        ]
        request.httpBody = Data(
            fields.map { "\($0.key)=\(FirebaseAuthService.formEncode($0.value))" }.joined(separator: "&").utf8
        )
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw AuthError.network }
            guard (200..<300).contains(http.statusCode) else {
                let failure = GoogleOAuth.tokenFailure(statusCode: http.statusCode, body: data)
                lastDetail = "token endpoint HTTP \(http.statusCode): \(String(describing: failure))"
                throw failure
            }
            let decoded = try JSONDecoder().decode(GoogleTokenResponse.self, from: data)
            return decoded.id_token
        } catch let error as URLError {
            lastDetail = "network URLError \(error.code.rawValue)"
            throw AuthError.network
        } catch is DecodingError {
            lastDetail = "token response had no id_token"
            throw AuthError.server("Google returned an unexpected response.")
        }
    }

    private static func keyWindow() -> UIWindow {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first ?? UIWindow()
    }
}

private struct GoogleTokenResponse: Decodable {
    let id_token: String
}
