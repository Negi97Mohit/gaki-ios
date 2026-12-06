import Foundation

/// Pure helpers for the Google OAuth code + PKCE flow. No UI and no networking, so they are unit tested.
enum GoogleOAuth {
    static let authorizationEndpoint = "https://accounts.google.com/o/oauth2/v2/auth"
    static let tokenEndpoint = "https://oauth2.googleapis.com/token"
    static let scope = "openid email profile"

    /// `com.googleusercontent.apps.123-abc:/oauth2redirect`
    static func redirectURI(scheme: String) -> String {
        "\(scheme):/oauth2redirect"
    }

    static func authorizationURL(clientID: String, redirectURI: String, codeChallenge: String, state: String) -> URL? {
        var components = URLComponents(string: authorizationEndpoint)
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "prompt", value: "select_account")
        ]
        return components?.url
    }

    /// Extracts the authorization code from the redirect URL, or throws a specific `AuthError`.
    static func authorizationCode(from callback: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }

        if let error = value("error") {
            if error == "access_denied" { throw AuthError.cancelled }
            throw AuthError.googleRejected(error)
        }
        guard value("state") == expectedState else {
            throw AuthError.server("Google sign-in response could not be verified. Please try again.")
        }
        guard let code = value("code"), !code.isEmpty else {
            throw AuthError.server("Google did not return a sign-in code. Please try again.")
        }
        return code
    }

    /// Maps a failed token-endpoint response to an `AuthError`.
    static func tokenFailure(statusCode: Int, body: Data) -> AuthError {
        struct Body: Decodable {
            let error: String?
            let error_description: String?
        }
        let decoded = try? JSONDecoder().decode(Body.self, from: body)
        let code = decoded?.error ?? "http_\(statusCode)"
        let description = (decoded?.error_description ?? "").lowercased()

        switch code {
        case "invalid_client", "unauthorized_client", "redirect_uri_mismatch", "invalid_request":
            return .googleRejected(code)
        case "invalid_grant":
            if description.contains("redirect") { return .googleRejected(code) }
            return .server("Google sign-in expired. Please try again.")
        default:
            return .server("Google sign-in failed (\(code)).")
        }
    }
}
