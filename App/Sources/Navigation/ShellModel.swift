import Observation

@MainActor
@Observable
final class ShellModel {
    var selected: AppTab = .home
    var isCompact = false

    func select(_ tab: AppTab) {
        selected = tab
        isCompact = false
    }

    func collapse() { isCompact = true }
    func expand() { isCompact = false }
}
