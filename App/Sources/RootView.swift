import SwiftUI
import DesignSystem

struct RootView: View {
    @State private var shell = ShellModel()

    var body: some View {
        ZStack(alignment: .bottom) {
            GakiColor.background.ignoresSafeArea()

            Group {
                switch shell.selected {
                case .home:
                    HomeView(shell: shell)
                default:
                    TabPlaceholderView(tab: shell.selected)
                }
            }

            FloatingTabBar(
                items: AppTab.allCases.map(\.item),
                selection: Binding(
                    get: { shell.selected.rawValue },
                    set: { newValue in
                        if let tab = AppTab(rawValue: newValue) { shell.select(tab) }
                    }
                ),
                isCompact: Binding(
                    get: { shell.isCompact },
                    set: { shell.isCompact = $0 }
                )
            )
        }
    }
}

#Preview { RootView() }
