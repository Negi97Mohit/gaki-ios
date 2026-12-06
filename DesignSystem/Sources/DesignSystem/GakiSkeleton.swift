import SwiftUI

/// Calm pulsing placeholder. Static when Reduce Motion is on.
public struct GakiSkeleton: View {
    private let height: CGFloat
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(height: CGFloat = 16) {
        self.height = height
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: GakiRadius.s, style: .continuous)
            .fill(GakiColor.surface)
            .frame(height: height)
            .modifier(SkeletonPulse(dim: dim, reduceMotion: reduceMotion))
            .onAppear { start() }
            .accessibilityHidden(true)
    }

    private func start() {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
    }
}

public struct GakiSkeletonCircle: View {
    private let diameter: CGFloat
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(diameter: CGFloat) {
        self.diameter = diameter
    }

    public var body: some View {
        Circle()
            .fill(GakiColor.surface)
            .frame(width: diameter, height: diameter)
            .modifier(SkeletonPulse(dim: dim, reduceMotion: reduceMotion))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
            }
            .accessibilityHidden(true)
    }
}

private struct SkeletonPulse: ViewModifier {
    let dim: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content.opacity(dim && !reduceMotion ? 0.5 : 1)
    }
}
