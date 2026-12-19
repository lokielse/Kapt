import AppKit
import KaptCore
import QuartzCore

/// Draws and edits one display's selection, like Kap's cropper (`renderer/components/cropper/**`).
/// A layer-hosting view with a flipped (top-left) layer tree, so rects match `SelectionModel`.
@MainActor
final class OverlayView: NSView {
    let model: SelectionModel
    /// Esc, Return, and "the user picked this display".
    var onCancel: (() -> Void)?
    var onRecord: (() -> Void)?

    private let root = CALayer()
    private let dimLayer = CAShapeLayer()
    private let whiteBorder = CAShapeLayer()
    private let dashBorder = CAShapeLayer()
    private var handleLayers: [CAShapeLayer] = []
    private let label = CATextLayer()

    private enum Drag {
        case none
        case picking(start: CGPoint)
        case resizing(handle: ResizeHandle, original: CGRect)
        case moving(last: CGPoint)
    }
    private var drag: Drag = .none
    private var shiftDown = false
    private var optionDown = false
    private var lastPointer: CGPoint = .zero

    static let editingDim: CGFloat = 0.5
    static let recordingDim: CGFloat = 0.1
    private var dimAlpha = OverlayView.editingDim

    init(model: SelectionModel) {
        self.model = model
        super.init(frame: CGRect(origin: .zero, size: model.bounds))
        layer = root
        wantsLayer = true
        root.isGeometryFlipped = true
        root.addSublayer(dimLayer)
        dimLayer.fillRule = .evenOdd
        for border in [whiteBorder, dashBorder] {
            border.fillColor = nil
            border.lineWidth = 1
            root.addSublayer(border)
        }
        whiteBorder.strokeColor = NSColor.white.cgColor
        dashBorder.strokeColor = NSColor.black.cgColor
        dashBorder.lineDashPattern = [4, 4]
        for _ in ResizeHandle.all {
            let handle = CAShapeLayer()
            handle.fillColor = NSColor.white.cgColor
            handle.strokeColor = NSColor.systemGray.cgColor
            handle.lineWidth = 1
            handle.path = CGPath(ellipseIn: CGRect(x: -4, y: -4, width: 8, height: 8), transform: nil)
            root.addSublayer(handle)
            handleLayers.append(handle)
        }
        label.fontSize = 10
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        label.foregroundColor = NSColor.white.cgColor
        label.shadowColor = NSColor.black.cgColor
        label.shadowOpacity = 0.9
        label.shadowRadius = 0.5
        label.shadowOffset = CGSize(width: 0, height: 1)
        label.alignmentMode = .left
        label.isHidden = true
        root.addSublayer(label)
        observeModel()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        for layer in [root, label] { layer.contentsScale = scale }
    }

    // MARK: Rendering

    private func observeModel() {
        withObservationTracking {
            _ = (model.rect, model.ratioLocked, model.isFullscreen, model.phase, model.isActive)
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.render()
                self?.observeModel()
            }
        }
        render()
    }

    /// The rect last drawn, to decide whether a change animates.
    private var drawnRect: CGRect?

    func render() {
        // Kap animates the selection (0.2 s ease-out) when it changes programmatically: fullscreen, ratio,
        // swap, typed sizes. Never while dragging, and not when snapping to an app window (`no-transition`).
        let animate = drawnRect != nil && model.rect != nil && drawnRect != model.rect
            && !isDragging && !model.isInteracting && model.selectedAppName == nil && model.isActive
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        drawnRect = model.rect
        // Explicit animations: implicit layer actions don't fire reliably for these updates.
        let animatedLayers = [dimLayer, whiteBorder, dashBorder]
        let fromPaths = animatedLayers.map { $0.presentation()?.path ?? $0.path }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let full = CGPath(rect: bounds, transform: nil)
        let dim = CGMutablePath()
        dim.addPath(full)
        if let rect = model.rect { dim.addRect(rect) }
        dimLayer.path = dim
        dimLayer.fillColor = NSColor.black.withAlphaComponent(dimAlpha).cgColor

        // A fullscreen selection's border lies just outside the display, so it isn't visible (as in Kap),
        // and it animates out to the edges when toggling fullscreen.
        if let rect = model.rect {
            let outline = CGPath(rect: rect.insetBy(dx: -0.5, dy: -0.5), transform: nil)
            whiteBorder.path = outline
            dashBorder.path = outline
            whiteBorder.isHidden = false
            dashBorder.isHidden = false
        } else {
            whiteBorder.isHidden = true
            dashBorder.isHidden = true
        }

        let showHandles = model.rect != nil && !model.isFullscreen && model.phase == .editing && !isMoving
        for (layer, handle) in zip(handleLayers, ResizeHandle.all) {
            guard showHandles, let rect = model.rect else {
                layer.isHidden = true
                continue
            }
            layer.isHidden = !handle.isCorner && model.ratioLocked
            layer.position = Self.point(of: handle, in: rect)
        }
        if animate {
            for (layer, from) in zip(animatedLayers, fromPaths) where from != nil && layer.path != nil {
                let animation = CABasicAnimation(keyPath: "path")
                animation.fromValue = from
                animation.toValue = layer.path
                animation.duration = 0.2
                animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer.add(animation, forKey: "selection")
            }
        }
        CATransaction.commit()
        window?.invalidateCursorRects(for: self)
    }

    /// Animates the dim to Kap's recording level (0.5 → 0.1 over 0.5 s).
    func setDim(_ alpha: CGFloat, animated: Bool) {
        let from = dimAlpha
        dimAlpha = alpha
        render()
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let animation = CABasicAnimation(keyPath: "fillColor")
        animation.fromValue = NSColor.black.withAlphaComponent(from).cgColor
        animation.toValue = NSColor.black.withAlphaComponent(alpha).cgColor
        animation.duration = 0.5
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        dimLayer.add(animation, forKey: "dim")
    }

    private var isMoving: Bool { if case .moving = drag { true } else { false } }
    private var isDragging: Bool { if case .none = drag { false } else { true } }

    private static func point(of handle: ResizeHandle, in rect: CGRect) -> CGPoint {
        CGPoint(x: handle.left ? rect.minX : handle.right ? rect.maxX : rect.midX,
                y: handle.top ? rect.minY : handle.bottom ? rect.maxY : rect.midY)
    }

    /// Kap's W/H label: follows the pointer at a 10 pt offset, flipping near the right/bottom edges.
    private func updateLabel(visible: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard visible, let rect = model.rect else {
            label.isHidden = true
            return
        }
        label.string = "\(Int(rect.width.rounded()))\n\(Int(rect.height.rounded()))"
        let size = CGSize(width: 40, height: 28)
        var origin = CGPoint(x: lastPointer.x + 10, y: lastPointer.y + 10)
        if bounds.width - lastPointer.x < 40 { origin.x = lastPointer.x - 10 - size.width }
        if bounds.height - lastPointer.y < 35 { origin.y = lastPointer.y - 10 - size.height }
        label.frame = CGRect(origin: origin, size: size)
        label.alignmentMode = origin.x < lastPointer.x ? .right : .left
        label.isHidden = false
    }

    // MARK: Cursors

    override func resetCursorRects() {
        guard model.phase == .editing else { return }
        addCursorRect(bounds, cursor: .crosshair)
        guard let rect = model.rect, !model.isFullscreen else { return }
        addCursorRect(rect, cursor: isMoving ? .closedHand : .openHand)
        for handle in ResizeHandle.all where handle.isCorner || !model.ratioLocked {
            addCursorRect(Self.hitRect(of: handle, in: rect), cursor: Self.cursor(for: handle))
        }
    }

    private static func hitRect(of handle: ResizeHandle, in rect: CGRect) -> CGRect {
        let p = point(of: handle, in: rect)
        return CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)
    }

    private static func cursor(for handle: ResizeHandle) -> NSCursor {
        let position: NSCursor.FrameResizePosition = switch (handle.top, handle.bottom, handle.left, handle.right) {
        case (true, _, true, _): .topLeft
        case (true, _, _, true): .topRight
        case (_, true, true, _): .bottomLeft
        case (_, true, _, true): .bottomRight
        case (true, _, _, _): .top
        case (_, true, _, _): .bottom
        case (_, _, true, _): .left
        default: .right
        }
        return NSCursor.frameResize(position: position, directions: .all)
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        guard model.phase == .editing, !model.isFullscreen else { return }
        let p = convert(event.locationInWindow, from: nil)
        lastPointer = p
        if let rect = model.rect {
            for handle in ResizeHandle.all where (handle.isCorner || !model.ratioLocked) && Self.hitRect(of: handle, in: rect).contains(p) {
                drag = .resizing(handle: handle, original: rect)
                model.isInteracting = true
                model.selectedAppName = nil
                return
            }
            if rect.contains(p) {
                drag = .moving(last: p)
                model.isInteracting = true
                model.selectedAppName = nil
                NSCursor.closedHand.set()
                render()
                return
            }
        }
        drag = .picking(start: p)
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        lastPointer = p
        switch drag {
        case .none:
            return
        case let .picking(start):
            guard let picked = CropperGeometry.pick(from: start, to: p) else { return }
            model.isInteracting = true
            model.setRect(picked.rect, updateRatio: false)
            drag = .resizing(handle: picked.handle, original: picked.rect)
            updateLabel(visible: true)
        case let .resizing(handle, original):
            guard let rect = model.rect else { return }
            let result = CropperGeometry.resize(rect, handle: handle, to: p, original: original, ratio: model.ratio,
                                                ratioLocked: model.ratioLocked || shiftDown, fromCenter: optionDown,
                                                bounds: model.bounds)
            model.setRect(result.rect, updateRatio: false)
            drag = .resizing(handle: result.handle, original: original)
            updateLabel(visible: true)
        case let .moving(last):
            guard let rect = model.rect else { return }
            model.rect = CropperGeometry.move(rect, by: CGVector(dx: p.x - last.x, dy: p.y - last.y), bounds: model.bounds)
            drag = .moving(last: p)
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            drag = .none
            model.isInteracting = false
            updateLabel(visible: false)
            render()
        }
        switch drag {
        case .resizing:
            guard let rect = model.rect else { return }
            model.setRect(CropperGeometry.finishResize(rect, bounds: model.bounds), updateRatio: !shiftDown)
            model.commit()
        case .moving:
            model.commit()
        case .picking, .none:
            break
        }
    }

    // MARK: Keyboard

    override func flagsChanged(with event: NSEvent) {
        let shift = event.modifierFlags.contains(.shift)
        if shift != shiftDown, case let .resizing(handle, _) = drag, let rect = model.rect {
            // Kap resets the resize origin when the lock changes mid-drag.
            drag = .resizing(handle: handle, original: rect)
        }
        shiftDown = shift
        optionDown = event.modifierFlags.contains(.option)
    }

    override func keyDown(with event: NSEvent) {
        if model.phase == .starting, event.keyCode == 53 { // Esc cancels the start delay
            onCancel?()
            return
        }
        guard model.phase == .editing else { return }
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        switch event.keyCode {
        case 53: onCancel?() // Esc
        case 36, 76: onRecord?() // Return, Enter
        case 123: nudge(-step, 0)
        case 124: nudge(step, 0)
        case 125: nudge(0, step)
        case 126: nudge(0, -step)
        default: super.keyDown(with: event)
        }
    }

    private func nudge(_ dx: CGFloat, _ dy: CGFloat) {
        guard let rect = model.rect, !model.isFullscreen else { return }
        model.setRect(CropperGeometry.nudge(rect, dx: dx, dy: dy, bounds: model.bounds), updateRatio: false)
        model.commit()
    }
}
