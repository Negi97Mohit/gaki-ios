import SwiftUI
import DesignSystem

/// Shown after first sign-in when no Firestore profile exists yet (same step as web's "profile-setup").
struct ProfileSetupView: View {
    let auth: AuthModel
    @State private var username = ""
    @State private var displayName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: GakiSpacing.l) {
            Text("Set up your profile").font(.largeTitle.weight(.bold))
            Text("Pick a username so creators and friends can find you.")
                .foregroundStyle(.secondary)

            TextField("Username", text: $username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: username) { _, newValue in
                    let cleaned = UsernameRules.sanitized(newValue)
                    if cleaned != newValue { username = cleaned }
                }
                .padding(GakiSpacing.l)
                .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m))
            TextField("Display name", text: $displayName)
                .padding(GakiSpacing.l)
                .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m))

            if let message = auth.errorMessage {
                ErrorDiagnosticView(message: message, detail: auth.diagnostic)
            }

            GakiButton(auth.isBusy ? "Saving…" : "Continue") {
                Task { _ = await auth.completeProfile(username: username, displayName: displayName) }
            }
            .disabled(auth.isBusy)

            Button("Sign out") { Task { await auth.signOut() } }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
            Spacer()
        }
        .padding(GakiSpacing.xl)
        .background(GakiColor.background.ignoresSafeArea())
        .onAppear {
            let seed = auth.session?.email.split(separator: "@").first.map(String.init) ?? ""
            if username.isEmpty { username = UsernameRules.sanitized(seed) }
            if displayName.isEmpty { displayName = auth.session?.displayName ?? seed }
        }
    }
}
