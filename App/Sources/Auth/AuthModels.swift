import Foundation

struct AuthSession: Codable, Sendable, Equatable {
    var uid: String
    var email: String
    var displayName: String?
    var photoURL: String?
    var idToken: String
    var refreshToken: String
    var expiresAt: Date

    var isExpiringSoon: Bool { expiresAt.timeIntervalSinceNow < 120 }
}

enum AuthError: LocalizedError, Equatable {
    case notConfigured
    case network
    case cancelled
    case invalidCredentials
    case emailInUse
    case weakPassword
    case invalidEmail
    case tooManyAttempts
    case requiresRecentLogin
    case notSignedIn
    case googleNotConfigured
    case googleRejected(String)
    case accountNeedsLinking
    case server(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Sign-in isn't configured in this build yet. Add the Firebase secrets and rebuild."
        case .network: "Network error. Check your connection and try again."
        case .cancelled: "Sign-in was cancelled."
        case .invalidCredentials: "Invalid email or password."
        case .emailInUse: "This email is already registered."
        case .weakPassword: "Password should be at least 8 characters."
        case .invalidEmail: "Please enter a valid email address."
        case .tooManyAttempts: "Too many failed attempts. Please try again later."
        case .requiresRecentLogin: "For security, please sign in again, then retry."
        case .notSignedIn: "You need to sign in first."
        case .googleNotConfigured:
            "Google sign-in isn't set up in this build. The iOS client ID (GAKI_GOOGLE_CLIENT_ID) is missing."
        case .googleRejected:
            "Google rejected this app's client ID. Check that GAKI_GOOGLE_CLIENT_ID is the iOS CLIENT_ID from GoogleService-Info.plist."
        case .accountNeedsLinking:
            "An account with this email already exists with a different sign-in method. Sign in with that method first."
        case .server(let message): message
        }
    }

    /// Maps a Firebase Identity Toolkit error code (e.g. `EMAIL_EXISTS`) to an `AuthError`.
    static func from(firebaseCode code: String) -> AuthError {
        let upper = code.uppercased()
        if upper.hasPrefix("EMAIL_EXISTS") { return .emailInUse }
        if upper.hasPrefix("WEAK_PASSWORD") { return .weakPassword }
        if upper.hasPrefix("INVALID_EMAIL") { return .invalidEmail }
        if upper.hasPrefix("TOO_MANY_ATTEMPTS") { return .tooManyAttempts }
        if upper.hasPrefix("CREDENTIAL_TOO_OLD") { return .requiresRecentLogin }
        if upper.hasPrefix("INVALID_LOGIN_CREDENTIALS")
            || upper.hasPrefix("INVALID_PASSWORD")
            || upper.hasPrefix("EMAIL_NOT_FOUND")
            || upper.hasPrefix("INVALID_CREDENTIAL") {
            return .invalidCredentials
        }
        if upper.hasPrefix("INVALID_IDP_RESPONSE") || upper.hasPrefix("MISSING_OR_INVALID_NONCE") {
            return .googleRejected(code)
        }
        if upper.hasPrefix("FEDERATED_USER_ID_ALREADY_LINKED") { return .accountNeedsLinking }
        if upper.hasPrefix("OPERATION_NOT_ALLOWED") {
            return .server("This sign-in method isn't enabled in Firebase Authentication.")
        }
        return .server("Authentication failed (\(code)).")
    }
}
