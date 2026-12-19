import AppKit
import KaptCore
import UniformTypeIdentifiers

/// The menu bar item, routed like Kap's tray (`main/tray.ts`): left click never opens a menu,
/// because a menu would show up in the recording.
@MainActor
final class StatusItemController: NSObject, NSWindowDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let coordinator: SessionCoordinator
    private var iconTimer: Timer?

    /// Files dropped onto the icon (mp4/mov/m4v).
    var onOpenFiles: (([URL]) -> Void)?

    static let openableExtensions: Set<String> = ["mp4", "mov", "m4v"]

    init(coordinator: SessionCoordinator) {
        self.coordinator = coordinator
        super.init()
        guard let button = statusItem.button else { return }
        button.image = MenuBarIcons.idle()
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.window?.registerForDraggedTypes([.fileURL])
        button.window?.delegate = self
        observeState()
    }

    // MARK: Clicks

    @objc private func clicked() {
        guard let event = NSApp.currentEvent else { return }
        let isRight = event.type == .rightMouseUp || event.modifierFlags.contains(.control)
        let isOption = event.modifierFlags.contains(.option)
        switch coordinator.state {
        case .recording:
            if isRight { popUp(Menus.record(coordinator: coordinator)) } else if isOption { coordinator.pause() } else { coordinator.stop() }
        case .paused:
            if isRight { popUp(Menus.record(coordinator: coordinator)) } else { coordinator.resume() }
        case .starting, .finishing:
            break // ignore double clicks while the recorder starts or finalizes
        case .idle, .selecting, .failed:
            if isRight { popUp(Menus.cog()) } else { coordinator.toggleOverlay() }
        }
    }

    private func popUp(_ menu: NSMenu) {
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: Icon

    private func observeState() {
        withObservationTracking {
            _ = coordinator.state
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.updateIcon()
                self?.observeState()
            }
        }
        updateIcon()
    }

    private func updateIcon() {
        iconTimer?.invalidate()
        iconTimer = nil
        switch coordinator.state {
        case .recording, .finishing:
            refreshRecordingIcon()
            iconTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshRecordingIcon() }
            }
        case .paused:
            statusItem.button?.image = MenuBarIcons.paused()
        case .idle, .selecting, .failed, .starting: // like Kap, the icon changes only once recording has begun
            statusItem.button?.image = MenuBarIcons.idle()
        }
    }

    private func refreshRecordingIcon() {
        let progress = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? 1 : coordinator.elapsed.truncatingRemainder(dividingBy: 60) / 60
        statusItem.button?.image = MenuBarIcons.recording(progress: progress)
    }

    // MARK: Drop files (Kap `drop-files`)

    private func openableURLs(_ info: NSDraggingInfo) -> [URL] {
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return urls.filter { Self.openableExtensions.contains($0.pathExtension.lowercased()) }
    }

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        openableURLs(sender).isEmpty ? [] : .copy
    }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = openableURLs(sender)
        guard !urls.isEmpty else { return false }
        onOpenFiles?(urls)
        return true
    }
}
