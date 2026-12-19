import AppKit
import KaptCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var coordinator: SessionCoordinator!
    private var statusItemController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Defaults.register()
        let coordinator = SessionCoordinator()
        self.coordinator = coordinator
        coordinator.onRecordingFinished = { url, _ in
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
        statusItemController = StatusItemController(coordinator: coordinator)
        coordinator.runAutomaticRecordingIfRequested()
    }
}
