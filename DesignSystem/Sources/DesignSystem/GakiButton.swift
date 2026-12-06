import SwiftUI

public enum GakiButtonKind: Sendable {
    /// Teal fill. One per screen.
    case primary
    /// Quiet surface fill.
    case secondary
    /// Text only.
    case quiet
}

public struct GakiButton: View {
    private let title: String
    private let kind: GakiButtonKind
    private let systemImage: String?
    private let action: () -> Void

    public init(_ title: String, kind: GakiButtonKind = .primary, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.kind = kind
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: GakiSpacing.s) {
                if let systemImage {
                    Image(systemName: systemImage).accessibilityHidden(true)
                }
                Text(title)
            }
            .font(labelFont)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: kind == .quiet ? 44 : 52)
            .background(background, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(GakiPressStyle())
    }

    private var labelFont: Font {
        kind == .quiet ? Font.subheadline.weight(.semibold) : Font.headline
    }

    private var foreground: Color {
        switch kind {
        case .primary: .black
        case .secondary: .primary
        case .quiet: .secondary
        }
    }

    private var background: Color {
        switch kind {
        case .primary: GakiColor.accent
        case .secondary: GakiColor.surface
        case .quiet: .clear
        }
    }
}

/// Spring scale on press with a light haptic, both skipped appropriately for Reduce Motion.
public struct GakiPressStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        GakiPressBody(configuration: configuration)
    }
}

private struct GakiPressBody: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reduceMotion ? nil : GakiMotion.snappy, value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

#Preview {
    VStack {
        GakiButton("Continue with Google") {}
        GakiButton("Use email instead", kind: .secondary) {}
        GakiButton("Browse without an account", kind: .quiet) {}
    }
    .padding()
}
