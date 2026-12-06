import Foundation
import Observation

struct StreamDestination: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let defaultServerURL: String
    var serverURL: String
    var streamKey: String
    var isEnabled: Bool

    var isConfigured: Bool { !serverURL.trimmed.isEmpty && !streamKey.trimmed.isEmpty }
}

/// Multistream destinations. Server URL and enabled flag live in UserDefaults; the stream key lives only in the Keychain.
@MainActor
@Observable
final class DestinationStore {
    private(set) var destinations: [StreamDestination]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let presets: [(String, String, String)] = [
            ("twitch", "Twitch", "rtmp://live.twitch.tv/app"),
            ("youtube", "YouTube", "rtmp://a.rtmp.youtube.com/live2"),
            ("kick", "Kick", "")
        ]
        destinations = presets.map { id, name, url in
            StreamDestination(
                id: id,
                name: name,
                defaultServerURL: url,
                serverURL: defaults.string(forKey: "dest.\(id).url") ?? url,
                streamKey: KeychainStore.string(for: "dest.\(id).key") ?? "",
                isEnabled: defaults.bool(forKey: "dest.\(id).enabled")
            )
        }
    }

    var enabledAndConfigured: [StreamDestination] {
        destinations.filter { $0.isEnabled && $0.isConfigured }
    }

    func update(id: String, serverURL: String, streamKey: String) {
        guard let index = destinations.firstIndex(where: { $0.id == id }) else { return }
        destinations[index].serverURL = serverURL.trimmed
        destinations[index].streamKey = streamKey.trimmed
        defaults.set(serverURL.trimmed, forKey: "dest.\(id).url")
        if streamKey.trimmed.isEmpty {
            KeychainStore.remove("dest.\(id).key")
            destinations[index].isEnabled = false
            defaults.set(false, forKey: "dest.\(id).enabled")
        } else {
            KeychainStore.setString(streamKey.trimmed, for: "dest.\(id).key")
        }
    }

    func setEnabled(_ enabled: Bool, id: String) {
        guard let index = destinations.firstIndex(where: { $0.id == id }) else { return }
        destinations[index].isEnabled = enabled && destinations[index].isConfigured
        defaults.set(destinations[index].isEnabled, forKey: "dest.\(id).enabled")
    }
}
