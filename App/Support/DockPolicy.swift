import AppKit

/// Shows the Dock icon while any editor, Export History or Settings window is open (Kap `utils/dock.ts`).
@MainActor
enum DockPolicy {
    private static var openWindows = 0

    static func windowOpened() {
        openWindows += 1
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        NSApp.activate()
    }

    static func windowClosed() {
        openWindows = max(0, openWindows - 1)
        if openWindows == 0 { NSApp.setActivationPolicy(.accessory) }
    }
}
