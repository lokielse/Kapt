import AppKit
import KaptCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var coordinator: SessionCoordinator!
    private var statusItemController: StatusItemController?
    private var overlayController: OverlayController?
    private var actionBarController: ActionBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Defaults.register()
        let coordinator = SessionCoordinator()
        self.coordinator = coordinator
        coordinator.onRecordingFinished = { url, _ in
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
        let overlay = OverlayController(coordinator: coordinator)
        overlayController = overlay
        coordinator.overlay = overlay
        actionBarController = ActionBarController(overlay: overlay, coordinator: coordinator)
        statusItemController = StatusItemController(coordinator: coordinator)
        coordinator.runAutomaticRecordingIfRequested()
    }
}
