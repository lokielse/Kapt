import AppKit
import KaptCore

/// The selection on one display (Kap's cropper state). Rects are display-local points, top-left origin.
@MainActor @Observable
final class SelectionModel {
    enum Phase { case editing, starting, recording }

    let displayID: CGDirectDisplayID
    let displayUUID: String
    let bounds: CGSize
    let scale: CGFloat

    var rect: CGRect?
    var ratio: AspectRatio = .defaultRatio
    /// Persisted with the action bar (Kap `actionBar.ratioLocked`), shared by all displays.
    var ratioLocked: Bool = Defaults.actionBar.ratioLocked {
        didSet {
            guard ratioLocked != oldValue else { return }
            var bar = Defaults.actionBar
            bar.ratioLocked = ratioLocked
            Defaults.actionBar = bar
        }
    }
    var isActive = false
    /// Drawing, moving or resizing: the action bar hides meanwhile.
    var isInteracting = false
    var isFullscreen = false
    var selectedAppName: String?
    var phase: Phase = .editing
    @ObservationIgnored private var beforeFullscreen: CGRect?

    init(displayID: CGDirectDisplayID, displayUUID: String, bounds: CGSize, scale: CGFloat) {
        self.displayID = displayID
        self.displayUUID = displayUUID
        self.bounds = bounds
        self.scale = scale
    }

    func captureTarget() -> CaptureTarget? {
        rect.map { CropperGeometry.captureTarget(rect: $0, displayID: displayID, scale: scale) }
    }

    /// Persists the selection for this display (Kap `cropper` setting).
    func commit() {
        guard let rect, !isFullscreen else { return }
        Defaults.setCropper(SavedCropper(rect: rect, ratio: ratio), displayUUID: displayUUID)
    }

    /// Resets to the "nothing drawn" state; restores the saved selection when `restoring`.
    func reset(restoring: Bool) {
        rect = nil
        ratio = .defaultRatio
        isFullscreen = false
        beforeFullscreen = nil
        selectedAppName = nil
        isInteracting = false
        phase = .editing
        ratioLocked = Defaults.actionBar.ratioLocked
        guard restoring, let saved = Defaults.cropper(displayUUID: displayUUID) else { return }
        let restored = CropperGeometry.finishResize(saved.rect, bounds: bounds)
        rect = restored
        ratio = saved.ratio
    }

    /// Any manual edit forgets the app the selection was snapped to.
    func setRect(_ newRect: CGRect, updateRatio: Bool) {
        rect = newRect
        selectedAppName = nil
        if updateRatio, !ratioLocked {
            ratio = AspectRatio.nearestNormal(width: newRect.width, height: newRect.height)
        }
    }

    func toggleFullscreen() {
        if isFullscreen {
            isFullscreen = false
            rect = beforeFullscreen
            beforeFullscreen = nil
        } else {
            beforeFullscreen = rect
            selectedAppName = nil
            isFullscreen = true
            rect = CGRect(origin: .zero, size: bounds)
        }
    }
}
