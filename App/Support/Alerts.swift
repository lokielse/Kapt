import AppKit

@MainActor
enum Alerts {
    static func show(_ message: String, info: String? = nil) {
        let alert = NSAlert()
        alert.messageText = message
        if let info { alert.informativeText = info }
        NSApp.activate()
        alert.runModal()
    }
}
