import DesignSystem

enum AppTab: String, CaseIterable, Identifiable {
    case home, explore, goLive, studio, profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .explore: "Explore"
        case .goLive: "Go Live"
        case .studio: "Studio"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house.fill"
        case .explore: "magnifyingglass"
        case .goLive: "dot.radiowaves.left.and.right"
        case .studio: "square.grid.2x2.fill"
        case .profile: "person.fill"
        }
    }

    var item: GakiTabItem {
        GakiTabItem(id: rawValue, title: title, systemImage: systemImage, isEmphasized: self == .goLive)
    }
}
