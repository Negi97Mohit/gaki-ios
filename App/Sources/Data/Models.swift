import Foundation

/// Mirrors `UserProfile` in `@gaki/core` (Firestore `users/{uid}`).
struct UserProfile: Identifiable, Equatable, Hashable, Sendable {
    var id: String
    var email: String
    var username: String
    var displayName: String
    var avatarURL: String?
    var bio: String?
    var createdAt: String?

    init(id: String, email: String = "", username: String, displayName: String, avatarURL: String? = nil, bio: String? = nil, createdAt: String? = nil) {
        self.id = id
        self.email = email
        self.username = username
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.bio = bio
        self.createdAt = createdAt
    }

    init(document: FSDocument) {
        let fallback = document.string("email")?.split(separator: "@").first.map(String.init) ?? "user"
        self.init(
            id: document.string("id") ?? document.id,
            email: document.string("email") ?? "",
            username: document.string("username") ?? fallback,
            displayName: document.string("display_name") ?? document.string("username") ?? fallback,
            avatarURL: document.string("avatar_url"),
            bio: document.string("bio"),
            createdAt: document.string("created_at")
        )
    }

    var initials: String {
        let source = displayName.isEmpty ? username : displayName
        return String(source.prefix(1)).uppercased()
    }
}

/// One row in Firestore `follows` (`follower_id` follows `following_id`).
struct FollowEdge: Equatable, Sendable {
    var documentName: String
    var followingID: String
}

enum UsernameRules {
    static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789_.")

    static func normalized(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Returns an error message, or `nil` when the username is acceptable.
    static func validationMessage(for raw: String) -> String? {
        let name = normalized(raw)
        if name.count < 3 { return "Username must be at least 3 characters." }
        if name.count > 24 { return "Username can be at most 24 characters." }
        if name.unicodeScalars.contains(where: { !allowed.contains($0) }) {
            return "Use only letters, numbers, dots and underscores."
        }
        return nil
    }
}
