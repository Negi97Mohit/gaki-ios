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

enum AuthError: LocalizedError, Equatable, Sendable {
    case notConfigured
    case network
    case cancelled
    case invalidCredentials
    case emailInUse
    case weakPassword
    case invalidEmail
    case tooManyAttempts
    case requiresRecentLogin
    case sessionExpired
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
        case .sessionExpired: "Your session expired. Please sign in again."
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
        if upper.hasPrefix("USER_DISABLED") {
            return .server("This account has been disabled.")
        }
        if upper.contains("API_KEY_IOS_APP_BLOCKED") {
            return .server("Requests from this iOS app (\(AppConfig.iosBundleID)) are blocked by the Firebase API key.")
        }
        if upper.contains("API_KEY_INVALID") {
            return .server("The Firebase API key in this build is invalid.")
        }
        return .server("Authentication failed (\(code)).")
    }

    /// True when a Secure Token / refresh error means the stored refresh token is permanently invalid.
    static func isInvalidRefreshCode(_ code: String) -> Bool {
        let upper = code.uppercased()
        return upper.hasPrefix("TOKEN_EXPIRED")
            || upper.hasPrefix("INVALID_REFRESH_TOKEN")
            || upper.hasPrefix("USER_DISABLED")
            || upper.hasPrefix("USER_NOT_FOUND")
            || upper.hasPrefix("USER_TOKEN_REVOKED")
            || upper.hasPrefix("INVALID_GRANT")
    }
}

protocol SessionStorage: Sendable {
    func loadSession() -> AuthSession?
    func saveSession(_ session: AuthSession)
    func clearSession()
}

struct KeychainSessionStorage: SessionStorage {
    private let key: String

    init(key: String = "gaki.auth.session") {
        self.key = key
    }

    func loadSession() -> AuthSession? {
        guard let data = KeychainStore.get(key) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(AuthSession.self, from: data)
    }

    func saveSession(_ session: AuthSession) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(session) {
            KeychainStore.set(data, for: key)
        }
    }

    func clearSession() {
        KeychainStore.remove(key)
    }
}
