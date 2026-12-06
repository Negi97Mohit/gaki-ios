import SwiftUI

public struct GakiTabItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String
    public let isEmphasized: Bool

    public init(id: String, title: String, systemImage: String, isEmphasized: Bool = false) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.isEmphasized = isEmphasized
    }
}

/// Floating capsule tab bar. Collapses to a single-icon pill when `isCompact` is true;
/// tapping the pill expands it again.
public struct FloatingTabBar: View {
    private let items: [GakiTabItem]
    @Binding private var selection: String
    @Binding private var isCompact: Bool
    @Namespace private var selectionNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(items: [GakiTabItem], selection: Binding<String>, isCompact: Binding<Bool>) {
        self.items = items
        self._selection = selection
        self._isCompact = isCompact
    }

    public var body: some View {
        HStack(spacing: 4) {
            if isCompact, let current = items.first(where: { $0.id == selection }) {
                tabButton(current)
            } else {
                ForEach(items) { item in
                    tabButton(item)
                }
            }
        }
        .padding(8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.16), radius: 14, y: 5)
        .animation(reduceMotion ? nil : GakiMotion.spring, value: isCompact)
        .animation(reduceMotion ? nil : GakiMotion.spring, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .padding(.bottom, 8)
    }

    private func tabButton(_ item: GakiTabItem) -> some View {
        let selected = item.id == selection
        return Button {
            if isCompact {
                isCompact = false
            } else {
                selection = item.id
            }
        } label: {
            Image(systemName: item.systemImage)
                .font(.system(size: item.isEmphasized ? 20 : 18, weight: .semibold))
                .foregroundStyle(
                    item.isEmphasized ? Color.black : (selected ? GakiColor.accent : Color.secondary)
                )
                .frame(minWidth: 52, minHeight: 44)
                .background {
                    if item.isEmphasized {
                        Capsule().fill(GakiColor.accent)
                    } else if selected {
                        Capsule()
                            .fill(GakiColor.accent.opacity(0.15))
                            .matchedGeometryEffect(id: "selection", in: selectionNamespace)
                    }
                }
        }
        .buttonStyle(GakiPressStyle())
        .accessibilityLabel(isCompact ? "\(item.title), tab bar collapsed" : item.title)
        .accessibilityHint(isCompact ? "Double tap to show all tabs" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct FloatingTabBarPreview: View {
    @State private var selection = "home"
    @State private var compact = false
    var body: some View {
        ZStack(alignment: .bottom) {
            GakiColor.background.ignoresSafeArea()
            FloatingTabBar(
                items: [
                    GakiTabItem(id: "home", title: "Home", systemImage: "house.fill"),
                    GakiTabItem(id: "live", title: "Go Live", systemImage: "dot.radiowaves.left.and.right", isEmphasized: true),
                    GakiTabItem(id: "me", title: "Profile", systemImage: "person.fill")
                ],
                selection: $selection,
                isCompact: $compact
            )
        }
    }
}

#Preview { FloatingTabBarPreview() }
