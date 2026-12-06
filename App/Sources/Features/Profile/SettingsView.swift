import SwiftUI
import DesignSystem

struct SettingsView: View {
    let auth: AuthModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    LabeledContent("Email", value: auth.session?.email ?? "")
                    if let username = auth.profile?.username {
                        LabeledContent("Username", value: "@\(username)")
                    }
                }
                Section {
                    Button("Sign out") {
                        Task {
                            await auth.signOut()
                            dismiss()
                        }
                    }
                    Button("Delete account", role: .destructive) { confirmDelete = true }
                } footer: {
                    Text("Deleting your account removes your profile and follows from GAKI. This can't be undone.")
                }
                if let message = auth.errorMessage {
                    Section { Text(message).foregroundStyle(GakiColor.live) }
                }
                Section("About") {
                    LabeledContent("Version", value: version)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .alert("Delete your account?", isPresented: $confirmDelete) {
                Button("Delete", role: .destructive) {
                    Task { if await auth.deleteAccount() { dismiss() } }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your GAKI profile and follows will be permanently removed.")
            }
        }
    }
}
