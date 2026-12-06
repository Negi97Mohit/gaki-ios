import SwiftUI

/// Text field container: quiet surface, no border until focused.
public struct GakiFieldStyle: ViewModifier {
    let isFocused: Bool

    public func body(content: Content) -> some View {
        content
            .padding(.horizontal, GakiSpacing.l)
            .padding(.vertical, 15)
            .background(GakiColor.surface, in: RoundedRectangle(cornerRadius: GakiRadius.m, style: .continuous))
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: GakiRadius.m, style: .continuous)
                        .strokeBorder(GakiColor.accent, lineWidth: 1.5)
                }
            }
    }
}

public extension View {
    func gakiField(isFocused: Bool = false) -> some View {
        modifier(GakiFieldStyle(isFocused: isFocused))
    }
}
