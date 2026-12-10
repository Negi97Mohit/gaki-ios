import SwiftUI
import DesignSystem

struct ProfileView: View {
    let auth: AuthModel
    let store: CreatorStore
    @State private var followerCount: Int?
    @State private var showSettings = false
    @State private var showEdit = false

    var body: some View {
        if let profile = auth.profile, auth.isSignedIn {
            ScrollView {
                VStack(spacing: GakiSpacing.m) {
                    HStack {
                        Spacer()
                        Button { showSettings = true } label: {
                            Image(systemName: "gearshape")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(GakiPressStyle())
                        .accessibilityLabel("Settings")
                    }
                    AvatarView(profile: profile, size: 112)
                    VStack(spacing: GakiSpacing.xs) {
                        Text(profile.displayName).font(.largeTitle.weight(.bold)).multilineTextAlignment(.center)
                        Text("@\(profile.username)").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    if let bio = profile.bio, !bio.isEmpty {
                        Text(bio)
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, GakiSpacing.l)
                    }
                    HStack(spacing: GakiSpacing.xl * 2) {
                        stat(value: followerCount.map(String.init), label: "Followers")
                        stat(value: store.hasLoaded ? String(store.edges.count) : nil, label: "Following")
                    }
                    .padding(.vertical, GakiSpacing.m)
                    GakiButton("Edit profile", kind: .secondary) { showEdit = true }
                        .frame(maxWidth: 220)
                }
                .padding(.horizontal, GakiSpacing.l)
                .padding(.top, GakiSpacing.s)
                .padding(.bottom, 130)
                .frame(maxWidth: .infinity)
            }
            .task(id: profile.id) { await loadCounts(uid: profile.id) }
            .sheet(isPresented: $showSettings) { SettingsView(auth: auth) }
            .sheet(isPresented: $showEdit) { EditProfileView(auth: auth) }
        } else if auth.isSignedIn {
            EmptyStateView(
                systemImage: "wifi.exclamationmark",
                title: "Couldn't load your profile",
                message: auth.errorMessage ?? "Check your connection and try again.",
                actionTitle: "Try again",
                action: { Task { await auth.retryLoadProfile() } }
            )
        } else {
            EmptyStateView(
                systemImage: "person.crop.circle",
                title: "Sign in to your profile",
                message: "Follow creators, chat and go live with a free GAKI account.",
                actionTitle: "Sign in",
                action: { _ = auth.requireSignIn() }
            )
        }
    }

    private func stat(value: String?, label: String) -> some View {
        VStack(spacing: 2) {
            if let value {
                Text(value).font(.title2.weight(.bold)).monospacedDigit()
            } else {
                GakiSkeleton(height: 22).frame(width: 36)
            }
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value ?? "loading")")
    }

    private func loadCounts(uid: String) async {
        followerCount = try? await auth.follows.followerCount(of: uid)
    }
}

private struct EditProfileView: View {
    let auth: AuthModel
    @Environment(\.dismiss) private var dismiss
    @State private var displayName = ""
    @State private var bio = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Display name") { TextField("Display name", text: $displayName) }
                Section("Bio") { TextField("Tell people about you", text: $bio, axis: .vertical).lineLimit(3...6) }
                if let message = auth.errorMessage {
                    Text(message).font(.footnote).foregroundStyle(GakiColor.live)
                }
            }
            .navigationTitle("Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            if await auth.updateProfile(displayName: displayName, bio: bio) { dismiss() }
                        }
                    }
                    .disabled(displayName.trimmed.isEmpty)
                }
            }
            .onAppear {
                displayName = auth.profile?.displayName ?? ""
                bio = auth.profile?.bio ?? ""
            }
        }
    }
}
