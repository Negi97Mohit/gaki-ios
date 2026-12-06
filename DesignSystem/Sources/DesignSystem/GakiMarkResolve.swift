import SwiftUI

/// The GAKI mark (the `GakiMark` asset in the app catalog) resolving out of blur on appear.
/// With Reduce Motion it simply appears.
public struct GakiMarkResolve: View {
    private let size: CGFloat
    @State private var resolved = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(size: CGFloat = 96) {
        self.size = size
    }

    public var body: some View {
        let settled = resolved || reduceMotion
        Image("GakiMark")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .blur(radius: settled ? 0 : 26)
            .scaleEffect(settled ? 1 : 1.3)
            .opacity(settled ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(response: 1.1, dampingFraction: 0.86)) { resolved = true }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: resolved)
            .accessibilityHidden(true)
    }
}
