import AppKit
import SwiftUI

/// The bar's window: a glass panel attached as a child of the active display's overlay panel.
final class ActionBarPanel: NSPanel {
    init() {
        super.init(contentRect: CGRect(origin: .zero, size: ActionBarModel.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = OverlayPanel.overlayLevel
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// The bar's panel is not key while the user edits the selection, so without first-mouse the first
/// click (on Record, say) would only focus the panel.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class ActionBarController {
    let bar = ActionBarModel()
    let mic = MicLevelMonitor()
    private let overlay: OverlayController
    private let coordinator: SessionCoordinator
    private let panel = ActionBarPanel()
    private let hosting: NSHostingView<AnyView>
    private weak var attachedTo: OverlayPanel?
    private var dragStart: (mouse: CGPoint, origin: CGPoint)?
    private var isShown = false
    /// Opens the Applications menu (set by the window picker feature).
    var showApplications: (SelectionModel) -> Void = { _ in }

    init(overlay: OverlayController, coordinator: SessionCoordinator) {
        self.overlay = overlay
        self.coordinator = coordinator
        hosting = FirstMouseHostingView(rootView: AnyView(EmptyView()))
        let glass = NSGlassEffectView()
        glass.cornerRadius = 16
        glass.contentView = hosting
        panel.contentView = glass
        overlay.onVisibilityChanged = { [weak self] in self?.update() }
        overlay.onDisplaysChanged = { [weak self] in
            self?.detach()
            self?.observe()
        }
        observe()
    }

    private var actions: ActionBarActions {
        ActionBarActions(
            record: { [weak self] in self?.overlay.recordSelection() },
            showApplications: { [weak self] in
                guard let self, let model = self.overlay.activeModel else { return }
                self.showApplications(model)
            },
            toggleFullscreen: { [weak self] in
                guard let model = self?.overlay.activeModel else { return }
                model.toggleFullscreen()
                if model.isFullscreen { self?.bar.isAdvanced = false }
            },
            showMore: { Menus.cog().popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) },
            dragChanged: { [weak self] in self?.dragChanged() },
            dragEnded: { [weak self] in self?.dragEnded() },
            cancel: { [weak self] in
                guard let coordinator = self?.coordinator else { return }
                if coordinator.state == .starting { coordinator.cancelStart() } else { coordinator.cancelSelection() }
            }
        )
    }

    // MARK: Following the overlay state

    private func observe() {
        withObservationTracking {
            for display in overlay.displays {
                _ = (display.model.isActive, display.model.isInteracting, display.model.phase)
            }
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.update()
                self?.observe()
            }
        }
        update()
    }

    func update() {
        guard overlay.isVisible, let display = overlay.activeDisplay else {
            detach()
            return
        }
        let model = display.model
        if attachedTo !== display.panel {
            attach(to: display)
        }
        let hidden = model.isInteracting || model.phase != .editing
        setShown(!hidden)
        if model.phase == .recording { detach() }
    }

    private func attach(to display: OverlayController.Display) {
        detach()
        hosting.rootView = AnyView(ActionBarView(bar: bar, selection: display.model, mic: mic, actions: actions))
        let o = bar.origin(in: display.model.bounds)
        let frame = display.screen.frame
        panel.setFrameOrigin(CGPoint(x: frame.minX + o.x, y: frame.maxY - o.y - ActionBarModel.size.height))
        panel.alphaValue = 0
        display.panel.addChildWindow(panel, ordered: .above)
        attachedTo = display.panel
        isShown = false
        if Defaults.recordAudio { mic.start(deviceUID: AudioDevices.selectedInputID()) }
    }

    private func detach() {
        attachedTo?.removeChildWindow(panel)
        panel.orderOut(nil)
        attachedTo = nil
        isShown = false
        mic.stop()
    }

    /// Kap fades the bar (0.2 s ease-out) while the selection is edited.
    private func setShown(_ shown: Bool) {
        guard shown != isShown else { return }
        isShown = shown
        let target: CGFloat = shown ? 1 : 0
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.alphaValue = target
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = target
        }
    }

    // MARK: Dragging the bar (position is remembered, Kap `actionBar`)

    private func dragChanged() {
        guard let screen = attachedTo?.screen else { return }
        let mouse = NSEvent.mouseLocation
        if dragStart == nil { dragStart = (mouse, panel.frame.origin) }
        guard let start = dragStart else { return }
        var origin = CGPoint(x: start.origin.x + mouse.x - start.mouse.x, y: start.origin.y + mouse.y - start.mouse.y)
        let f = screen.frame
        origin.x = min(max(f.minX, origin.x), f.maxX - ActionBarModel.size.width)
        origin.y = min(max(f.minY, origin.y), f.maxY - ActionBarModel.size.height)
        panel.setFrameOrigin(origin)
    }

    private func dragEnded() {
        dragStart = nil
        guard let f = attachedTo?.screen?.frame else { return }
        let o = panel.frame.origin
        bar.saveOrigin(CGPoint(x: o.x - f.minX, y: f.maxY - o.y - ActionBarModel.size.height))
    }
}
