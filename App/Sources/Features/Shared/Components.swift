import SwiftUI
import UIKit
import DesignSystem

struct AvatarView: View {
    let profile: UserProfile
    var size: CGFloat = 56

    var body: some View {
        Group {
            if let urlString = profile.avatarURL, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFill()
                    default: initialsView
                    }
                }
            } else {
                initialsView
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var initialsView: some View {
        ZStack {
            GakiColor.surface
            Text(profile.initials)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(GakiColor.accent)
        }
    }
}

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: GakiSpacing.m) {
            Image(systemName: systemImage)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(GakiColor.accent)
            Text(title)
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                GakiButton(actionTitle, action: action)
                    .frame(maxWidth: 240)
                    .padding(.top, GakiSpacing.s)
            }
        }
        .padding(.horizontal, GakiSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct SkeletonBlock: View {
    var height: CGFloat = 16

    var body: some View {
        GakiSkeleton(height: height)
    }
}

struct ErrorDiagnosticView: View {
    let message: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: GakiSpacing.xs) {
            Text(message)
                .font(.footnote)
                .foregroundStyle(GakiColor.live)
                .fixedSize(horizontal: false, vertical: true)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Copy details") { UIPasteboard.general.string = detail }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GakiColor.accent)
                    .frame(minHeight: 44, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

struct FollowButton: View {
    let profile: UserProfile
    let auth: AuthModel
    let store: CreatorStore

    var body: some View {
        let following = store.isFollowing(profile.id)
        Button {
            Task { await store.toggleFollow(profile, auth: auth) }
        } label: {
            Text(following ? "Following" : "Follow")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(following ? Color.primary : Color.black)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(following ? AnyShapeStyle(GakiColor.surface) : AnyShapeStyle(GakiColor.accent), in: Capsule())
        }
        .buttonStyle(GakiPressStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: following)
        .accessibilityLabel(following ? "Unfollow \(profile.displayName)" : "Follow \(profile.displayName)")
    }
}

struct CreatorRow: View {
    let profile: UserProfile
    let auth: AuthModel
    let store: CreatorStore

    var body: some View {
        HStack(spacing: GakiSpacing.m) {
            AvatarView(profile: profile, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName).font(.headline).lineLimit(1)
                Text("@\(profile.username)").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: GakiSpacing.s)
            if profile.id != auth.uid {
                FollowButton(profile: profile, auth: auth, store: store)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
