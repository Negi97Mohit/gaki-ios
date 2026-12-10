import SwiftUI
import DesignSystem

struct RootView: View {
    @State private var shell = ShellModel()
    @State private var auth = AuthModel()
    @State private var store = CreatorStore()

    var body: some View {
        Group {
            switch auth.phase {
            case .loading:
                ZStack {
                    GakiColor.background.ignoresSafeArea()
                    ProgressView()
                }
            case .signedOut where !auth.hasChosenGuest:
                AuthView(auth: auth, allowGuest: true)
            case .needsProfile:
                ProfileSetupView(auth: auth)
            case .profileError:
                ProfileErrorView(auth: auth)
            default:
                mainShell
            }
        }
        .task { await auth.bootstrap() }
        .task(id: loadKey) {
            guard auth.phase == .signedIn || (auth.phase == .signedOut && auth.hasChosenGuest) else { return }
            store.reset()
            await store.load(auth: auth)
        }
    }

    private var loadKey: String {
        "\(auth.uid ?? "guest")-\(auth.isSignedIn)-\(auth.hasChosenGuest)"
    }

    private var mainShell: some View {
        ZStack(alignment: .bottom) {
            GakiColor.background.ignoresSafeArea()

            Group {
                switch shell.selected {
                case .home:
                    HomeView(auth: auth, store: store, shell: shell)
                case .explore:
                    ExploreView(auth: auth, store: store)
                case .goLive:
                    GoLiveView(auth: auth)
                case .studio:
                    StudioView(auth: auth)
                case .profile:
                    ProfileView(auth: auth, store: store)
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
        .sheet(isPresented: $auth.isAuthSheetPresented) {
            AuthView(auth: auth)
        }
    }
}
