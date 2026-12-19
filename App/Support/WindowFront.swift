import AppKit

/// Kapt is a menu bar app with no Dock icon (like Kap in use), so it is rarely the active app when one of
/// its windows opens: the click went to the status item, or a recording just stopped.
@MainActor
enum WindowFront {
    /// Shows `window` above other apps' windows and makes it key. `orderFrontRegardless` covers the case
    /// where macOS (cooperative activation) declines the activation request.
    static func show(_ window: NSWindow) {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
}
