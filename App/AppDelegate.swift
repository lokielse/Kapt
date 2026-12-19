import AppKit
import KaptCore
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var coordinator: SessionCoordinator!
    private var statusItemController: StatusItemController?
    private var overlayController: OverlayController?
    private var actionBarController: ActionBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Defaults.register()
        ExportQueue.cleanUpAtLaunch()
        let coordinator = SessionCoordinator()
        self.coordinator = coordinator
        coordinator.onRecordingFinished = { url, scale in
            EditorController.shared.open(url, isNewRecording: true, pointScale: scale)
        }
        let overlay = OverlayController(coordinator: coordinator)
        overlayController = overlay
        coordinator.overlay = overlay
        let actionBar = ActionBarController(overlay: overlay, coordinator: coordinator)
        actionBar.showApplications = { [weak overlay] model in
            guard let overlay else { return }
            let location = NSEvent.mouseLocation
            Task { @MainActor in
                let menu = await WindowPicker.menu(selected: model.selectedAppName) { picked in
                    WindowPicker.select(picked, overlay: overlay)
                }
                menu.popUp(positioning: nil, at: location, in: nil)
            }
        }
        actionBarController = actionBar
        statusItemController = StatusItemController(coordinator: coordinator)
        ExportQueue.shared.onJobFinished = { ExportHistoryController.shared.record($0) }
        AppActions.showExportHistory = { ExportHistoryController.shared.show() }
        AppActions.openSettings = { SettingsController.shared.show() }
        AppActions.openVideo = { Self.showOpenPanel() }
        coordinator.canOpenOverlay = { Permissions.ensureForOverlay() }
        statusItemController?.onOpenFiles = { Self.openVideos($0) }
        Shortcuts.install(coordinator: coordinator)
        coordinator.runAutomaticRecordingIfRequested()
    }

    /// Files opened from Finder or `open -a Kapt file.mov`.
    func application(_ application: NSApplication, open urls: [URL]) {
        Self.openVideos(urls.filter { StatusItemController.openableExtensions.contains($0.pathExtension.lowercased()) })
    }

    static func openVideos(_ urls: [URL]) {
        for url in urls { EditorController.shared.open(url, isNewRecording: false) }
    }

    /// Cog menu ▸ Open Video… (Kap `getOpenFileMenuItem`).
    static func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.mpeg4Movie, .quickTimeMovie] + [UTType(filenameExtension: "m4v")].compactMap { $0 }
        panel.allowsMultipleSelection = true
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        openVideos(panel.urls)
    }
}
