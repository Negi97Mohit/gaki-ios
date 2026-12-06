import Foundation

struct ProfileRepository: Sendable {
    let client: FirestoreClient
    let projectID: String

    func fetch(uid: String) async throws -> UserProfile? {
        guard let doc = try await client.get("users/\(uid)") else { return nil }
        return UserProfile(document: doc)
    }

    func save(_ profile: UserProfile) async throws {
        var fields: [String: FSValue] = [
            "id": .string(profile.id),
            "email": .string(profile.email),
            "username": .string(profile.username),
            "display_name": .string(profile.displayName),
            "bio": .string(profile.bio ?? ""),
            "created_at": .string(profile.createdAt ?? ISO8601DateFormatter().string(from: Date()))
        ]
        if let avatar = profile.avatarURL, !avatar.isEmpty { fields["avatar_url"] = .string(avatar) }
        try await client.upsert("users/\(profile.id)", fields: fields)
    }

    func updateDetails(uid: String, displayName: String, bio: String) async throws {
        try await client.upsert("users/\(uid)", fields: [
            "display_name": .string(displayName),
            "bio": .string(bio)
        ])
    }

    func isUsernameTaken(_ username: String, excluding uid: String) async throws -> Bool {
        let docs = try await client.query(collection: "users", filters: [.equal("username", username)], limit: 2)
        return docs.contains { UserProfile(document: $0).id != uid }
    }

    func search(prefix: String, limit: Int = 20) async throws -> [UserProfile] {
        let term = UsernameRules.normalized(prefix)
        guard !term.isEmpty else { return [] }
        let docs = try await client.query(
            collection: "users",
            filters: [
                FSFilter(field: "username", op: "GREATER_THAN_OR_EQUAL", value: term),
                FSFilter(field: "username", op: "LESS_THAN", value: term + "\u{f8ff}")
            ],
            limit: limit
        )
        return docs.map(UserProfile.init(document:))
    }

    func discover(excluding uid: String?, limit: Int = 30) async throws -> [UserProfile] {
        let docs = try await client.query(collection: "users", orderBy: "created_at", descending: true, limit: limit)
        return docs.map(UserProfile.init(document:)).filter { $0.id != uid }
    }

    func profiles(ids: [String]) async -> [UserProfile] {
        await withTaskGroup(of: UserProfile?.self) { group in
            for id in ids {
                group.addTask { try? await self.fetch(uid: id) }
            }
            var result: [UserProfile] = []
            for await profile in group {
                if let profile { result.append(profile) }
            }
            return result.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        }
    }

    func delete(uid: String) async throws {
        try await client.delete(name: "projects/\(projectID)/databases/(default)/documents/users/\(uid)")
    }
}

struct FollowRepository: Sendable {
    let client: FirestoreClient

    func following(of uid: String) async throws -> [FollowEdge] {
        let docs = try await client.query(collection: "follows", filters: [.equal("follower_id", uid)], limit: 500)
        return docs.compactMap { doc in
            doc.string("following_id").map { FollowEdge(documentName: doc.name, followingID: $0) }
        }
    }

    func followerCount(of uid: String) async throws -> Int {
        let docs = try await client.query(collection: "follows", filters: [.equal("following_id", uid)], limit: 1000)
        return docs.count
    }

    func follow(follower: String, target: String) async throws -> FollowEdge {
        let doc = try await client.create(collection: "follows", fields: [
            "follower_id": .string(follower),
            "following_id": .string(target),
            "created_at": .string(ISO8601DateFormatter().string(from: Date()))
        ])
        return FollowEdge(documentName: doc.name, followingID: target)
    }

    func unfollow(_ edge: FollowEdge) async throws {
        try await client.delete(name: edge.documentName)
    }

    /// Removes every follow row the user created or received (used by account deletion).
    func removeAll(for uid: String) async {
        for field in ["follower_id", "following_id"] {
            let docs = (try? await client.query(collection: "follows", filters: [.equal(field, uid)], limit: 500)) ?? []
            for doc in docs { try? await client.delete(name: doc.name) }
        }
    }
}
