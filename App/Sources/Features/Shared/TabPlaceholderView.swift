import SwiftUI
import DesignSystem

/// Temporary body for tabs whose slice has not shipped yet.
struct TabPlaceholderView: View {
    let tab: AppTab

    var body: some View {
        VStack(spacing: GakiSpacing.m) {
            Image(systemName: tab.systemImage)
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(GakiColor.accent)
            Text(tab.title)
                .font(.title.weight(.bold))
            Text("Arrives in an upcoming slice")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
