import SwiftUI

public struct LiveBadge: View {
    public init() {}

    public var body: some View {
        Text("LIVE")
            .font(.caption2.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(GakiColor.live, in: Capsule())
            .accessibilityLabel("Live")
    }
}

#Preview { LiveBadge().padding() }
