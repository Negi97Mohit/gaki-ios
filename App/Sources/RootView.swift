import SwiftUI

/// Slice 0: intentionally blank, proves the CI pipeline end to end.
struct RootView: View {
    var body: some View {
        Color(red: 11 / 255, green: 15 / 255, blue: 16 / 255)
            .ignoresSafeArea()
            .accessibilityLabel("GAKI")
    }
}

#Preview { RootView() }
