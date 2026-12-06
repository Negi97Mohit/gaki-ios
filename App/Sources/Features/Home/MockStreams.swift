import SwiftUI

struct LiveStream: Identifiable, Hashable {
    let id: String
    let title: String
    let creator: String
    let viewers: Int
    let hue: Double
}

/// Replaced by a real service once discovery endpoints exist (none in the current backend).
enum MockStreams {
    static let all: [LiveStream] = [
        LiveStream(id: "1", title: "Building a live studio from scratch", creator: "mira.codes", viewers: 1284, hue: 0.52),
        LiveStream(id: "2", title: "Late night lo-fi set", creator: "kenji_beats", viewers: 842, hue: 0.72),
        LiveStream(id: "3", title: "Speedrun practice, any%", creator: "dashqueen", viewers: 3310, hue: 0.02),
        LiveStream(id: "4", title: "Sketching characters with you", creator: "pixel.pen", viewers: 517, hue: 0.12),
        LiveStream(id: "5", title: "Sunrise from the ridge", creator: "trailnotes", viewers: 209, hue: 0.33)
    ]
}
