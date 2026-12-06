import SwiftUI
import DesignSystem

struct ExploreView: View {
    let auth: AuthModel
    let store: CreatorStore

    @State private var query = ""
    @State private var results: [UserProfile] = []
    @State private var isSearching = false
    @State private var errorMessage: String?

    private var trimmedQuery: String { query.trimmed }

    var body: some View {
        VStack(alignment: .leading, spacing: GakiSpacing.m) {
            Text("Explore").font(.largeTitle.weight(.bold))

            HStack(spacing: GakiSpacing.s) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search creators by username", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(GakiSpacing.m)
            .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m))

            list
        }
        .padding(.horizontal, GakiSpacing.l)
        .padding(.top, GakiSpacing.l)
        .task { if !store.hasLoaded { await store.load(auth: auth) } }
        .task(id: trimmedQuery) { await search() }
    }

    @ViewBuilder
    private var list: some View {
        if trimmedQuery.isEmpty {
            if store.isLoading && !store.hasLoaded {
                skeletonRows
            } else if store.discover.isEmpty {
                EmptyStateView(
                    systemImage: "person.3",
                    title: "No creators to show yet",
                    message: store.errorMessage ?? "Search by username once creators have joined."
                )
            } else {
                header("Suggested creators")
                rows(store.discover)
            }
        } else if isSearching && results.isEmpty {
            skeletonRows
        } else if let errorMessage {
            EmptyStateView(systemImage: "wifi.exclamationmark", title: "Search failed", message: errorMessage)
        } else if results.isEmpty {
            EmptyStateView(
                systemImage: "magnifyingglass",
                title: "No creators found",
                message: "Nobody has a username starting with “\(trimmedQuery)”."
            )
        } else {
            header("Results")
            rows(results)
        }
    }

    private func header(_ title: String) -> some View {
        Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
    }

    private func rows(_ profiles: [UserProfile]) -> some View {
        ScrollView {
            LazyVStack(spacing: GakiSpacing.l) {
                ForEach(profiles) { profile in
                    CreatorRow(profile: profile, auth: auth, store: store)
                }
            }
            .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var skeletonRows: some View {
        VStack(spacing: GakiSpacing.l) {
            ForEach(0..<5, id: \.self) { _ in
                HStack(spacing: GakiSpacing.m) {
                    Circle().fill(GakiColor.surface).frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 6) {
                        SkeletonBlock(height: 14).frame(width: 140)
                        SkeletonBlock(height: 12).frame(width: 90)
                    }
                    Spacer()
                }
            }
            Spacer()
        }
        .accessibilityLabel("Loading")
    }

    private func search() async {
        errorMessage = nil
        guard !trimmedQuery.isEmpty else {
            results = []
            isSearching = false
            return
        }
        isSearching = true
        try? await Task.sleep(for: .milliseconds(300))
        if Task.isCancelled { return }
        do {
            let found = try await auth.profiles.search(prefix: trimmedQuery)
            if Task.isCancelled { return }
            results = found.filter { $0.id != auth.uid }
        } catch {
            if Task.isCancelled { return }
            results = []
            errorMessage = error.localizedDescription
        }
        isSearching = false
    }
}
