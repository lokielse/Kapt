import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Kap's single global shortcut, "Toggle Kap" (unset by default, as in Kap).
    static let toggleKapt = Self("toggleKapt")
}

@MainActor
enum Shortcuts {
    static func install(coordinator: SessionCoordinator) {
        KeyboardShortcuts.onKeyUp(for: .toggleKapt) {
            guard Defaults.enableShortcuts else { return }
            coordinator.handleShortcut()
        }
    }
}
