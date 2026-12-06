import Foundation
import Observation

/// Holds the signed-in user's follow graph and the creator lists shown on Home and Explore.
@MainActor
@Observable
final class CreatorStore {
    private(set) var edges: [String: FollowEdge] = [:]
    private(set) var following: [UserProfile] = []
    private(set) var discover: [UserProfile] = []
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?

    func isFollowing(_ id: String) -> Bool { edges[id] != nil }

    func load(auth: AuthModel) async {
        isLoading = true
        errorMessage = nil
        defer {
            isLoading = false
            hasLoaded = true
        }
        let uid = auth.uid
        let profileRepo = auth.profiles
        let followRepo = auth.follows
        do {
            async let found = profileRepo.discover(excluding: uid)
            if let uid {
                let list = try await followRepo.following(of: uid)
                edges = Dictionary(list.map { ($0.followingID, $0) }, uniquingKeysWith: { first, _ in first })
                following = await profileRepo.profiles(ids: list.map(\.followingID))
            } else {
                edges = [:]
                following = []
            }
            discover = try await found
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reset() {
        edges = [:]
        following = []
        discover = []
        hasLoaded = false
        errorMessage = nil
    }

    /// Optimistic follow/unfollow; rolls back on failure.
    func toggleFollow(_ profile: UserProfile, auth: AuthModel) async {
        guard auth.requireSignIn(), let uid = auth.uid, profile.id != uid else { return }
        if let edge = edges[profile.id] {
            edges[profile.id] = nil
            following.removeAll { $0.id == profile.id }
            do {
                try await auth.follows.unfollow(edge)
            } catch {
                edges[profile.id] = edge
                following.append(profile)
                errorMessage = error.localizedDescription
            }
        } else {
            do {
                let edge = try await auth.follows.follow(follower: uid, target: profile.id)
                edges[profile.id] = edge
                if !following.contains(where: { $0.id == profile.id }) { following.append(profile) }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
