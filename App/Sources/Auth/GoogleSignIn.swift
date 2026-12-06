import AuthenticationServices
import Foundation
import UIKit

/// Native Google sign-in using the OAuth 2.0 code flow with PKCE (no Google SDK).
/// Requires an iOS OAuth client ID (the `CLIENT_ID` of the iOS app in Firebase).
final class WebAuthPresenter: NSObject, ASWebAuthenticationPresentationContextProviding, @unchecked Sendable {
    nonisolated(unsafe) var window: ASPresentationAnchor!

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        window
    }
}

@MainActor
final class GoogleSignIn {
    private let config: AppConfig
    private let presenter = WebAuthPresenter()
    private var activeSession: ASWebAuthenticationSession?

    init(config: AppConfig) {
        self.config = config
    }

    /// Returns a Google ID token to exchange with Firebase.
    func signIn() async throws -> String {
        guard config.isGoogleConfigured, let scheme = config.googleRedirectScheme else {
            throw AuthError.notConfigured
        }
        let verifier = OAuthHelpers.randomString(byteCount: 48)
        let redirect = "\(scheme):/oauth2redirect"

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: config.googleClientID),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: OAuthHelpers.pkceChallenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt", value: "select_account")
        ]
        guard let authURL = components?.url else { throw AuthError.notConfigured }

        let callback = try await authenticate(url: authURL, scheme: scheme)
        guard let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems,
              let code = items.first(where: { $0.name == "code" })?.value else {
            throw AuthError.server("Google did not return a sign-in code.")
        }
        return try await exchange(code: code, verifier: verifier, redirect: redirect)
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
                    continuation.resume(throwing: AuthError.server("Google sign-in failed."))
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
        guard let url = URL(string: "https://oauth2.googleapis.com/token") else { throw AuthError.notConfigured }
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
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw AuthError.server("Google sign-in was rejected. Check the iOS client ID.")
            }
            let decoded = try JSONDecoder().decode(GoogleTokenResponse.self, from: data)
            return decoded.id_token
        } catch is URLError {
            throw AuthError.network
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
