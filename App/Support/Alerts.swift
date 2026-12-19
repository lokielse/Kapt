import AppKit

@MainActor
enum Alerts {
    static func show(_ message: String, info: String? = nil) {
        let alert = NSAlert()
        alert.messageText = message
        if let info { alert.informativeText = info }
        raiseAboveOverlay(alert)
        NSApp.activate()
        alert.runModal()
    }

    /// Alerts can appear while the selection overlay (level popUpMenu-1) is up; keep them above it.
    static func raiseAboveOverlay(_ alert: NSAlert) {
        alert.window.level = NSWindow.Level(rawValue: OverlayPanel.overlayLevel.rawValue + 1)
    }
}
