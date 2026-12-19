import AppKit
import KaptCore
import ScreenCaptureKit

struct PickedWindow {
    let appName: String
    let pid: pid_t
    /// CG global coordinates (top-left origin), as `SCWindow.frame`.
    let frame: CGRect
}

/// Kap's Applications menu (`main/utils/windows.ts`): one item per app with a normal on-screen window,
/// front-most first; picking one selects that app's front window.
@MainActor
enum WindowPicker {
    static func menu(selected: String?, onPick: @escaping (PickedWindow) -> Void) async -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let windows = (try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true).windows) ?? []
        var seen = Set<pid_t>()
        for window in windows {
            guard window.windowLayer == 0, window.isOnScreen, window.frame.width >= 50, window.frame.height >= 50,
                  let app = window.owningApplication, app.processID != getpid(), !seen.contains(app.processID) else { continue }
            seen.insert(app.processID)
            let picked = PickedWindow(appName: app.applicationName, pid: app.processID, frame: window.frame)
            let item = ActionMenuItem(app.applicationName) { onPick(picked) }
            if let icon = NSRunningApplication(processIdentifier: app.processID)?.icon {
                icon.size = NSSize(width: 16, height: 16)
                item.image = icon
            }
            item.state = app.applicationName == selected ? .on : .off
            menu.addItem(item)
        }
        if menu.items.isEmpty {
            let empty = NSMenuItem(title: "No windows", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        return menu
    }

    /// Kap `selectApp`: activate the app, wait 300 ms, then select its window on the right display.
    static func select(_ window: PickedWindow, overlay: OverlayController) {
        overlay.suppressDeactivationUntil = Date().addingTimeInterval(0.6)
        NSRunningApplication(processIdentifier: window.pid)?.activate()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            let displays = overlay.displays.map { (id: $0.model.displayID, bounds: CGDisplayBounds($0.model.displayID)) }
            guard overlay.isVisible,
                  let located = CropperGeometry.locate(windowFrame: window.frame, displays: displays),
                  let target = overlay.displays.first(where: { $0.model.displayID == located.displayID })?.model else { return }
            NSApp.activate()
            let model = target
            model.isFullscreen = false
            model.rect = CropperGeometry.finishResize(located.rect, bounds: model.bounds)
            model.ratio = AspectRatio.nearestNormal(width: located.rect.width, height: located.rect.height) // ignores the lock, as Kap
            model.selectedAppName = window.appName
            model.commit()
            overlay.makeActive(model)
        }
    }
}
