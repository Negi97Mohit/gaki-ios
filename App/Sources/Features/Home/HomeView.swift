import SwiftUI
import DesignSystem

enum HomeFeed: String, CaseIterable, Identifiable {
    case following = "Following"
    case live = "Live"
    case forYou = "For You"

    var id: String { rawValue }
}

struct HomeView: View {
    let auth: AuthModel
    let store: CreatorStore
    let shell: ShellModel
    @State private var feed: HomeFeed = .forYou

    var body: some View {
        ZStack(alignment: .top) {
            GakiColor.background.ignoresSafeArea()
            content
                .transition(.opacity)
            FeedPicker(selection: $feed)
                .padding(.top, GakiSpacing.s)
        }
        .animation(.smooth, value: feed)
    }

    @ViewBuilder
    private var content: some View {
        switch feed {
        case .live:
            EmptyStateView(
                systemImage: "dot.radiowaves.left.and.right",
                title: "No one is live right now",
                message: "When creators go live on GAKI, they will show up here."
            )
        case .following:
            if !auth.isSignedIn {
                EmptyStateView(
                    systemImage: "heart",
                    title: "Sign in to see who you follow",
                    message: "Follow creators and catch up with them here.",
                    actionTitle: "Sign in",
                    action: { _ = auth.requireSignIn() }
                )
            } else if store.isLoading && !store.hasLoaded {
                HomeSkeleton()
            } else if store.following.isEmpty {
                EmptyStateView(
                    systemImage: "person.2",
                    title: "You're not following anyone yet",
                    message: "Find creators to follow in Explore.",
                    actionTitle: "Find creators",
                    action: { shell.select(.explore) }
                )
            } else {
                CreatorPager(profiles: store.following, auth: auth, store: store, shell: shell)
            }
        case .forYou:
            if store.isLoading && !store.hasLoaded {
                HomeSkeleton()
            } else if let message = store.errorMessage, store.discover.isEmpty {
                EmptyStateView(
                    systemImage: "wifi.exclamationmark",
                    title: "Couldn't load creators",
                    message: message,
                    actionTitle: "Try again",
                    action: { Task { await store.load(auth: auth) } }
                )
            } else if store.discover.isEmpty {
                EmptyStateView(
                    systemImage: "sparkles",
                    title: "No creators yet",
                    message: "New creators will appear here as they join GAKI."
                )
            } else {
                CreatorPager(profiles: store.discover, auth: auth, store: store, shell: shell)
            }
        }
    }
}

private struct FeedPicker: View {
    @Binding var selection: HomeFeed
    @Namespace private var underline
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: GakiSpacing.xl) {
            ForEach(HomeFeed.allCases) { item in
                Button {
                    selection = item
                } label: {
                    VStack(spacing: 6) {
                        Text(item.rawValue)
                            .font(.subheadline.weight(selection == item ? .bold : .medium))
                            .foregroundStyle(selection == item ? Color.primary : Color.secondary)
                        ZStack {
                            Capsule().fill(Color.clear).frame(height: 3)
                            if selection == item {
                                Capsule()
                                    .fill(GakiColor.accent)
                                    .frame(height: 3)
                                    .matchedGeometryEffect(id: "feedUnderline", in: underline)
                            }
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.rawValue)
                .accessibilityAddTraits(selection == item ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : GakiMotion.spring, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

private struct CreatorPager: View {
    let profiles: [UserProfile]
    let auth: AuthModel
    let store: CreatorStore
    let shell: ShellModel
    @State private var currentID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var position: Int {
        (profiles.firstIndex(where: { $0.id == currentID }) ?? 0) + 1
    }

    var body: some View {
        let reduce = reduceMotion
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(profiles) { profile in
                    CreatorPage(profile: profile, auth: auth, store: store)
                        .containerRelativeFrame(.horizontal)
                        .scrollTransition(axis: .horizontal) { content, phase in
                            content
                                .opacity(reduce || phase.isIdentity ? 1 : 0.3)
                                .scaleEffect(reduce || phase.isIdentity ? 1 : 0.94)
                        }
                        .onTapGesture { shell.expand() }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $currentID)
        .onChange(of: currentID) { _, _ in shell.collapse() }
        .sensoryFeedback(.selection, trigger: currentID)
        .overlay(alignment: .bottom) {
            Text("\(position) of \(profiles.count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.bottom, 92)
                .accessibilityHidden(true)
        }
    }
}

private struct CreatorPage: View {
    let profile: UserProfile
    let auth: AuthModel
    let store: CreatorStore

    var body: some View {
        VStack(spacing: GakiSpacing.m) {
            Spacer()
            AvatarView(profile: profile, size: 132)
                .padding(.bottom, GakiSpacing.s)
            Text(profile.displayName)
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
            Text("@\(profile.username)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let bio = profile.bio, !bio.isEmpty {
                Text(bio)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .padding(.horizontal, GakiSpacing.xl)
            }
            if profile.id != auth.uid {
                FollowButton(profile: profile, auth: auth, store: store)
                    .padding(.top, GakiSpacing.s)
            }
            Spacer()
            Spacer()
        }
        .padding(.bottom, 110)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

private struct HomeSkeleton: View {
    var body: some View {
        VStack(spacing: GakiSpacing.m) {
            Spacer()
            GakiSkeletonCircle(diameter: 132)
            SkeletonBlock(height: 24).frame(width: 180)
            SkeletonBlock(height: 14).frame(width: 110)
            Spacer()
            Spacer()
        }
        .accessibilityLabel("Loading")
    }
}
