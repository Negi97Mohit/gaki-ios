import Foundation
import Observation

@MainActor
@Observable
final class AuthModel {
    enum Phase: Equatable {
        case loading
        case signedOut
        case needsProfile
        case profileError
        case signedIn
    }

    private(set) var phase: Phase = .loading
    private(set) var session: AuthSession?
    private(set) var profile: UserProfile?
    var isBusy = false
    var errorMessage: String?
    /// Secret-free technical detail for the last auth or profile failure, so it can be copied and pasted back.
    var diagnostic: String?
    var hasChosenGuest = false
    var isAuthSheetPresented = false

    let config: AppConfig
    let profiles: ProfileRepository
    let follows: FollowRepository
    private let auth: FirebaseAuthService
    private let firestoreClient: FirestoreClient
    private let google: GoogleSignIn

    init(
        config: AppConfig = .current,
        urlSession: URLSession = .shared,
        sessionStorage: any SessionStorage = KeychainSessionStorage(),
        google: GoogleSignIn? = nil
    ) {
        self.config = config
        let box = WeakAuthModelBox()
        let auth = FirebaseAuthService(config: config, urlSession: urlSession, storage: sessionStorage)
        self.auth = auth
        let client = FirestoreClient(
            projectID: config.firebaseProjectID,
            bundleIdentifier: config.bundleIdentifier,
            urlSession: urlSession
        ) { [auth, box] in
            do {
                return try await auth.idToken()
            } catch AuthError.sessionExpired {
                await box.handleSessionExpired()
                return nil
            } catch {
                return nil
            }
        }
        self.firestoreClient = client
        self.profiles = ProfileRepository(client: client, projectID: config.firebaseProjectID)
        self.follows = FollowRepository(client: client)
        self.google = google ?? GoogleSignIn(config: config, urlSession: urlSession)
        box.model = self
    }

    var isSignedIn: Bool { phase == .signedIn }
    var uid: String? { session?.uid }

    // MARK: Lifecycle

    func bootstrap() async {
        guard config.isAuthConfigured else {
            phase = .signedOut
            return
        }
        guard let existing = await auth.currentSession() else {
            phase = .signedOut
            return
        }
        session = existing
        await loadProfile()
    }

    private func loadProfile() async {
        guard let uid = session?.uid else {
            phase = .signedOut
            return
        }
        do {
            guard try await auth.idToken() != nil else {
                reset()
                return
            }
            if let found = try await profiles.fetch(uid: uid) {
                profile = found
                errorMessage = nil
                diagnostic = nil
                phase = .signedIn
            } else {
                errorMessage = nil
                diagnostic = nil
                phase = .needsProfile
            }
        } catch let error as AuthError where error == .sessionExpired {
            await handleSessionExpired(error)
        } catch {
            if await auth.currentSession() == nil {
                await handleSessionExpired(.sessionExpired)
                return
            }
            profile = nil
            phase = .profileError
            errorMessage = error.localizedDescription
            diagnostic = await lastFailureDiagnostic(for: error)
        }
    }

    func retryLoadProfile() async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        diagnostic = nil
        defer { isBusy = false }
        await loadProfile()
    }

    // MARK: Sign in

    func signIn(email: String, password: String) async {
        await run {
            let value = try await self.auth.signIn(email: email.trimmed, password: password)
            await self.finishSignIn(value)
        }
    }

    func signUp(email: String, password: String) async {
        guard password.count >= 8 else {
            errorMessage = AuthError.weakPassword.localizedDescription
            diagnostic = nil
            return
        }
        await run {
            let value = try await self.auth.signUp(email: email.trimmed, password: password)
            await self.finishSignIn(value)
        }
    }

    func signInWithGoogle() async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        diagnostic = nil
        defer { isBusy = false }
        do {
            let idToken = try await google.signIn()
            let value = try await auth.signIn(providerID: "google.com", idToken: idToken, nonce: nil)
            await finishSignIn(value)
        } catch AuthError.cancelled {
            // User dismissed the sheet; no message.
        } catch {
            errorMessage = error.localizedDescription
            let authDiag = await auth.lastDiagnostic
            diagnostic = google.lastDetail ?? authDiag ?? "google-signin: \(String(describing: error))"
        }
    }

    func signInWithApple(idToken: String, nonce: String, fullName: String?) async {
        await run {
            let value = try await self.auth.signIn(providerID: "apple.com", idToken: idToken, nonce: nonce)
            var named = value
            if (named.displayName ?? "").isEmpty, let fullName, !fullName.isEmpty { named.displayName = fullName }
            await self.finishSignIn(named)
        }
    }

    func reportError(_ message: String) {
        errorMessage = message
    }

    func clearError() {
        errorMessage = nil
        diagnostic = nil
    }

    private func finishSignIn(_ value: AuthSession) async {
        session = value
        isAuthSheetPresented = false
        await loadProfile()
    }

    private func run(_ work: @MainActor @escaping () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        diagnostic = nil
        defer { isBusy = false }
        do {
            try await work()
        } catch AuthError.cancelled {
            // User dismissed the sheet; no message.
        } catch {
            errorMessage = error.localizedDescription
            if diagnostic == nil {
                diagnostic = await auth.lastDiagnostic ?? "auth: \(String(describing: error))"
            }
        }
    }

    // MARK: Profile setup

    /// Creates the Firestore profile the same way web does. Returns `true` on success.
    func completeProfile(username: String, displayName: String) async -> Bool {
        guard let session else { return false }
        let name = UsernameRules.normalized(username)
        if let message = UsernameRules.validationMessage(for: name) {
            errorMessage = message
            return false
        }
        isBusy = true
        errorMessage = nil
        diagnostic = nil
        defer { isBusy = false }
        do {
            if try await profiles.isUsernameTaken(name, excluding: session.uid) {
                errorMessage = "That username is taken."
                return false
            }
            let shown = displayName.trimmed.isEmpty ? name : displayName.trimmed
            let new = UserProfile(
                id: session.uid,
                email: session.email,
                username: name,
                displayName: shown,
                avatarURL: session.photoURL
            )
            try await profiles.save(new)
            profile = new
            phase = .signedIn
            return true
        } catch {
            errorMessage = error.localizedDescription
            diagnostic = await lastFailureDiagnostic(for: error)
            return false
        }
    }

    func updateProfile(displayName: String, bio: String) async -> Bool {
        guard let uid = session?.uid, var current = profile else { return false }
        do {
            try await profiles.updateDetails(uid: uid, displayName: displayName.trimmed, bio: bio.trimmed)
            current.displayName = displayName.trimmed
            current.bio = bio.trimmed
            profile = current
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: Sign out and deletion

    func signOut() async {
        await auth.signOut()
        reset()
    }

    /// Removes Firestore data, then the Firebase account (App Store requirement 5.1.1(v)).
    func deleteAccount() async -> Bool {
        guard let uid = session?.uid else { return false }
        isBusy = true
        errorMessage = nil
        diagnostic = nil
        defer { isBusy = false }
        await follows.removeAll(for: uid)
        try? await profiles.delete(uid: uid)
        do {
            try await auth.deleteAccount()
            reset()
            return true
        } catch {
            errorMessage = error.localizedDescription
            diagnostic = await auth.lastDiagnostic ?? "auth: \(String(describing: error))"
            return false
        }
    }

    fileprivate func handleSessionExpired(_ error: AuthError) async {
        let authDiag = await auth.lastDiagnostic
        await auth.signOut()
        reset()
        errorMessage = error.localizedDescription
        diagnostic = authDiag ?? "auth: session_expired"
    }

    private func lastFailureDiagnostic(for error: Error) async -> String {
        if error is AuthError {
            return await auth.lastDiagnostic ?? "auth: \(String(describing: error))"
        }
        if error is FirestoreError {
            return await firestoreClient.lastDiagnostic ?? "firestore: \(String(describing: error))"
        }
        return String(describing: error)
    }

    private func reset() {
        session = nil
        profile = nil
        phase = .signedOut
        hasChosenGuest = false
        errorMessage = nil
        diagnostic = nil
    }

    /// Returns `true` when signed in; otherwise opens the sign-in sheet.
    func requireSignIn() -> Bool {
        if isSignedIn { return true }
        isAuthSheetPresented = true
        return false
    }
}

private final class WeakAuthModelBox: @unchecked Sendable {
    @MainActor weak var model: AuthModel?

    @MainActor
    func handleSessionExpired() async {
        await model?.handleSessionExpired(.sessionExpired)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
