import UIKit
import SwiftUI
import DesignSystem

struct GoLiveView: View {
    let auth: AuthModel
    @State private var camera = CameraModel()
    @State private var destinations = DestinationStore()
    @State private var title = ""
    @State private var editing: StreamDestination?

    var body: some View {
        if auth.isSignedIn {
            studio
        } else {
            EmptyStateView(
                systemImage: "dot.radiowaves.left.and.right",
                title: "Sign in to go live",
                message: "You need a GAKI account to broadcast from your phone.",
                actionTitle: "Sign in",
                action: { _ = auth.requireSignIn() }
            )
        }
    }

    private var studio: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GakiSpacing.l) {
                Text("Go Live").font(.largeTitle.weight(.bold))
                preview

                TextField("Stream title", text: $title)
                    .padding(GakiSpacing.l)
                    .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m))

                Text("Destinations")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                VStack(spacing: 0) {
                    ForEach(destinations.destinations) { destination in
                        destinationRow(destination)
                        if destination.id != destinations.destinations.last?.id {
                            Divider().padding(.leading, GakiSpacing.l)
                        }
                    }
                }
                .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m))

                GakiButton("Go Live") {}
                    .disabled(true)
                    .opacity(0.4)
                Text("Broadcasting uses the LiveKit engine, which is added in the next update. Your camera preview and destinations are ready.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, GakiSpacing.l)
            .padding(.top, GakiSpacing.l)
            .padding(.bottom, 130)
        }
        .scrollDismissesKeyboard(.interactively)
        .task { await camera.start() }
        .onDisappear { camera.stop() }
        .sheet(item: $editing) { destination in
            DestinationEditor(destination: destination) { url, key in
                destinations.update(id: destination.id, serverURL: url, streamKey: key)
            }
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: GakiRadius.l).fill(GakiColor.surface)
            switch camera.access {
            case .granted:
                CameraPreview(box: camera.box)
                    .clipShape(RoundedRectangle(cornerRadius: GakiRadius.l))
            case .denied:
                VStack(spacing: GakiSpacing.s) {
                    Image(systemName: "camera.fill").font(.title).foregroundStyle(.secondary)
                    Text("Camera access is off").font(.headline)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .foregroundStyle(GakiColor.accent)
                }
            case .unknown:
                SkeletonBlock(height: 300)
            }
        }
        .frame(height: 300)
        .accessibilityLabel("Camera preview")
    }

    private func destinationRow(_ destination: StreamDestination) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(destination.name).font(.headline)
                Text(destination.isConfigured ? "Ready" : "Add stream key")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Edit") { editing = destination }
                .font(.subheadline)
                .foregroundStyle(GakiColor.accent)
            Toggle("", isOn: Binding(
                get: { destination.isEnabled },
                set: { destinations.setEnabled($0, id: destination.id) }
            ))
            .labelsHidden()
            .tint(GakiColor.accent)
            .disabled(!destination.isConfigured)
            .accessibilityLabel("Stream to \(destination.name)")
        }
        .padding(GakiSpacing.l)
    }
}

private struct DestinationEditor: View {
    let destination: StreamDestination
    let onSave: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var serverURL = ""
    @State private var streamKey = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Server URL") {
                    TextField("rtmp://…", text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
                Section {
                    SecureField("Stream key", text: $streamKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Stream key")
                } footer: {
                    Text("Stored only in this iPhone's Keychain.")
                }
            }
            .navigationTitle(destination.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(serverURL, streamKey)
                        dismiss()
                    }
                }
            }
            .onAppear {
                serverURL = destination.serverURL
                streamKey = destination.streamKey
            }
        }
    }
}
