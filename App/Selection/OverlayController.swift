import AppKit
import KaptCore
import OSLog

private let log = Logger(subsystem: "dev.soo.kapt", category: "overlay")

/// One overlay panel per display, created up front and only shown/hidden (Kap #1125: open fast).
@MainActor
final class OverlayController: NSObject, OverlayPresenting, NSWindowDelegate {
    struct Display {
        let screen: NSScreen
        let panel: OverlayPanel
        let view: OverlayView
        let model: SelectionModel
    }

    private let coordinator: SessionCoordinator
    private(set) var displays: [Display] = []
    private(set) var isVisible = false {
        didSet { onVisibilityChanged?() }
    }
    var onVisibilityChanged: (() -> Void)?
    /// Ignore resign-key while another app is being activated by the window picker (Kap waits 300 ms).
    var suppressDeactivationUntil: Date = .distantPast
    /// Called after the displays are rebuilt, so per-display accessories (the action bar) can follow.
    var onDisplaysChanged: (() -> Void)?

    init(coordinator: SessionCoordinator) {
        self.coordinator = coordinator
        super.init()
        rebuild()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.spaceChanged() }
        }
    }

    var activeDisplay: Display? { displays.first { $0.model.isActive } }
    var activeModel: SelectionModel? { activeDisplay?.model }

    // MARK: OverlayPresenting

    var hasSelection: Bool { activeModel?.rect != nil }

    func show() {
        let clock = ContinuousClock()
        let start = clock.now
        let mouse = NSEvent.mouseLocation
        let active = displays.first { NSMouseInRect(mouse, $0.screen.frame, false) } ?? displays.first
        for display in displays {
            let isActive = display.panel === active?.panel
            display.model.reset(restoring: isActive) // Kap restores the saved selection on the active display only
            display.model.isActive = isActive
            display.panel.ignoresMouseEvents = false
            display.view.setDim(OverlayView.editingDim, animated: false)
        }
        isVisible = true
        NSApp.activate()
        for display in displays where display.panel !== active?.panel {
            display.panel.orderFrontRegardless()
        }
        if let active {
            active.panel.makeKeyAndOrderFront(nil)
            active.panel.makeFirstResponder(active.view)
        }
        let elapsed = clock.now - start
        let ms = Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15
        log.info("Overlay shown in \(ms, format: .fixed(precision: 1)) ms")
    }

    func hide() {
        isVisible = false
        for display in displays {
            display.panel.orderOut(nil)
            display.model.isActive = false
            display.model.isInteracting = false
            display.model.phase = .editing
        }
    }

    func recordSelection() {
        guard let model = activeModel, model.phase == .editing, let target = model.captureTarget() else { return }
        model.phase = .starting
        // Kap `disableCroppers`: the mouse passes through from the moment Record is pressed.
        for display in displays { display.panel.ignoresMouseEvents = true }
        coordinator.startRecording(target: target)
    }

    /// Kap `disableCroppers` + `setRecordingCroppers`: ignore the mouse, dim to 0.1, keep the border.
    func enterRecording() {
        for display in displays {
            display.panel.ignoresMouseEvents = true
            if display.model.isActive {
                display.model.phase = .recording
                display.view.setDim(OverlayView.recordingDim, animated: true)
            } else {
                display.panel.orderOut(nil)
            }
        }
    }

    func exitRecordingStart() {
        activeModel?.phase = .editing
        for display in displays { display.panel.ignoresMouseEvents = false }
    }

    // MARK: Focus (Kap: only the focused display holds a selection)

    func windowDidBecomeKey(_ notification: Notification) {
        guard isVisible, let display = display(for: notification.object) else { return }
        for other in displays where other.panel !== display.panel && other.model.isActive {
            deactivate(other.model)
        }
        display.model.isActive = true
    }

    func windowDidResignKey(_ notification: Notification) {
        guard isVisible, let display = display(for: notification.object), display.model.phase == .editing else { return }
        // Decide after the key window settles: focus moving to our own action bar keeps the selection.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible, Date() > self.suppressDeactivationUntil else { return }
            if let key = NSApp.keyWindow, key === display.panel || key.parent === display.panel { return }
            if let key = NSApp.keyWindow, self.display(for: key) != nil { return } // windowDidBecomeKey handles it
            self.deactivate(display.model)
        }
    }

    private func deactivate(_ model: SelectionModel) {
        guard model.phase == .editing else { return }
        model.isActive = false
        model.rect = nil
        model.isFullscreen = false
        model.selectedAppName = nil
    }

    func makeActive(_ model: SelectionModel) {
        guard let display = displays.first(where: { $0.model === model }) else { return }
        display.panel.makeKeyAndOrderFront(nil)
        display.panel.makeFirstResponder(display.view)
        model.isActive = true
    }

    private func display(for window: Any?) -> Display? {
        displays.first { $0.panel === window as AnyObject }
    }

    // MARK: Displays and Spaces

    private func rebuild() {
        for display in displays { display.panel.orderOut(nil) }
        displays = NSScreen.screens.compactMap { screen in
            guard let id = screen.displayID else { return nil }
            let model = SelectionModel(displayID: id, displayUUID: screen.displayUUID, bounds: screen.frame.size,
                                       scale: screen.backingScaleFactor)
            let panel = OverlayPanel(screen: screen)
            let view = OverlayView(model: model)
            view.onCancel = { [weak self] in
                guard let self else { return }
                if self.coordinator.state == .starting { self.coordinator.cancelStart() } else { self.coordinator.cancelSelection() }
            }
            view.onRecord = { [weak self] in self?.recordSelection() }
            panel.contentView = view
            panel.delegate = self
            return Display(screen: screen, panel: panel, view: view, model: model)
        }
        onDisplaysChanged?()
    }

    private func screensChanged() {
        let wasVisible = isVisible && coordinator.state == .selecting
        rebuild()
        if wasVisible { show() }
    }

    /// Kap closes the overlay when the active Space changes (not while recording: it joins all Spaces).
    private func spaceChanged() {
        if coordinator.state == .selecting { coordinator.cancelSelection() }
    }
}
