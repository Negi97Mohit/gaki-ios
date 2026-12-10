import Foundation

/// Runtime configuration injected at build time (see project.yml and the GitHub Actions workflows).
/// Nothing secret is committed: values come from GitHub Secrets and end up in Info.plist.
struct AppConfig: Sendable, Equatable {
    static let iosBundleID = "com.gaki.ios"

    var firebaseAPIKey: String
    var firebaseProjectID: String
    var googleClientID: String
    var handoffAPIURL: String
    var appleSignInEnabled: Bool
    var bundleIdentifier: String

    static let current = AppConfig(bundle: .main)

    init(
        firebaseAPIKey: String = "",
        firebaseProjectID: String = "",
        googleClientID: String = "",
        handoffAPIURL: String = "",
        appleSignInEnabled: Bool = false,
        bundleIdentifier: String = AppConfig.iosBundleID
    ) {
        self.firebaseAPIKey = firebaseAPIKey
        self.firebaseProjectID = firebaseProjectID
        self.googleClientID = googleClientID
        self.handoffAPIURL = handoffAPIURL
        self.appleSignInEnabled = appleSignInEnabled
        self.bundleIdentifier = bundleIdentifier
    }

    init(bundle: Bundle) {
        func value(_ key: String) -> String {
            let raw = (bundle.object(forInfoDictionaryKey: key) as? String) ?? ""
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.hasPrefix("$(") ? "" : trimmed
        }
        self.init(
            firebaseAPIKey: value("GAKIFirebaseAPIKey"),
            firebaseProjectID: value("GAKIFirebaseProjectID"),
            googleClientID: value("GAKIGoogleClientID"),
            handoffAPIURL: value("GAKIHandoffAPIURL"),
            appleSignInEnabled: value("GAKIAppleSignIn").uppercased() == "YES"
        )
    }

    var isAuthConfigured: Bool { !firebaseAPIKey.isEmpty && !firebaseProjectID.isEmpty }
    var isGoogleConfigured: Bool { isAuthConfigured && !googleClientID.isEmpty }

    /// Reversed client ID, e.g. `com.googleusercontent.apps.1234-abc`.
    var googleRedirectScheme: String? {
        guard !googleClientID.isEmpty else { return nil }
        let suffix = ".apps.googleusercontent.com"
        let core = googleClientID.hasSuffix(suffix) ? String(googleClientID.dropLast(suffix.count)) : googleClientID
        return "com.googleusercontent.apps.\(core)"
    }
}
