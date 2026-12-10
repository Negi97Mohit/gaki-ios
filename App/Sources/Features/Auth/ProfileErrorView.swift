import SwiftUI
import DesignSystem

/// Explicit retry/error screen when signed-in profile loading fails, so the user is never marked signed in with `profile == nil`.
struct ProfileErrorView: View {
    let auth: AuthModel

    var body: some View {
        VStack(spacing: GakiSpacing.l) {
            Spacer()

            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 38, weight: .semibold))
                .foregroundStyle(GakiColor.accent)

            VStack(spacing: GakiSpacing.s) {
                Text("Couldn't load your profile")
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                Text("Check your connection and try again, or sign out to switch accounts.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if let message = auth.errorMessage {
                ErrorDiagnosticView(message: message, detail: auth.diagnostic)
                    .padding(GakiSpacing.m)
                    .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m))
            }

            VStack(spacing: GakiSpacing.m) {
                GakiButton(auth.isBusy ? "Retrying…" : "Try again") {
                    Task { await auth.retryLoadProfile() }
                }
                .disabled(auth.isBusy)

                GakiButton("Sign out", kind: .quiet) {
                    Task { await auth.signOut() }
                }
                .disabled(auth.isBusy)
            }

            Spacer()
        }
        .padding(.horizontal, GakiSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GakiColor.background.ignoresSafeArea())
    }
}
