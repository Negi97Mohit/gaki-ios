import Foundation
import Observation

@MainActor
@Observable
final class AuthModel {
    enum Phase: Equatable {
        case loading
        case signedOut
        case needsProfile
        case signedIn
    }

    private(set) var phase: Phase = .loading
    private(set) var session: AuthSession?
    private(set) var profile: UserProfile?
    var isBusy = false
    var errorMessage: String?
    /// Secret-free technical detail for the last Google failure, so it can be copied and pasted back.
    var diagnostic: String?
    var hasChosenGuest = false
    var isAuthSheetPresented = false

    let config: AppConfig
    let profiles: ProfileRepository
    let follows: FollowRepository
    private let auth: FirebaseAuthService
    private let google: GoogleSignIn

    init(config: AppConfig = .current) {
        self.config = config
        let auth = FirebaseAuthService(config: config)
        self.auth = auth
        let client = FirestoreClient(projectID: config.firebaseProjectID) { [auth] in
            try? await auth.idToken()
        }
        self.profiles = ProfileRepository(client: client, projectID: config.firebaseProjectID)
        self.follows = FollowRepository(client: client)
        self.google = GoogleSignIn(config: config)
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
            if let found = try await profiles.fetch(uid: uid) {
                profile = found
                phase = .signedIn
            } else {
                phase = .needsProfile
            }
        } catch {
            // Keep the user signed in; the profile screen will retry.
            phase = .signedIn
            errorMessage = error.localizedDescription
        }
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
            diagnostic = google.lastDetail ?? "google-signin: \(String(describing: error))"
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

    private func finishSignIn(_ value: AuthSession) async {
        session = value
        isAuthSheetPresented = false
        await loadProfile()
    }

    private func run(_ work: @MainActor @escaping () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            try await work()
        } catch AuthError.cancelled {
            // User dismissed the sheet; no message.
        } catch {
            errorMessage = error.localizedDescription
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
        defer { isBusy = false }
        await follows.removeAll(for: uid)
        try? await profiles.delete(uid: uid)
        do {
            try await auth.deleteAccount()
            reset()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func reset() {
        session = nil
        profile = nil
        phase = .signedOut
        hasChosenGuest = false
    }

    /// Returns `true` when signed in; otherwise opens the sign-in sheet.
    func requireSignIn() -> Bool {
        if isSignedIn { return true }
        isAuthSheetPresented = true
        return false
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
