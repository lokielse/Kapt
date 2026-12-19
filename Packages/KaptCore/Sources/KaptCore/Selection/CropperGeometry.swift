import CoreGraphics
import Foundation

/// One of the eight selection handles. Edge handles have exactly one side set.
public struct ResizeHandle: Equatable, Hashable, Sendable {
    public var top: Bool
    public var bottom: Bool
    public var left: Bool
    public var right: Bool

    public init(top: Bool = false, bottom: Bool = false, left: Bool = false, right: Bool = false) {
        self.top = top
        self.bottom = bottom
        self.left = left
        self.right = right
    }

    /// Four corners, then the edges: top, right, bottom, left.
    public static let all: [ResizeHandle] = [
        .init(top: true, left: true), .init(top: true, right: true),
        .init(bottom: true, right: true), .init(bottom: true, left: true),
        .init(top: true), .init(right: true), .init(bottom: true), .init(left: true),
    ]

    public var isCorner: Bool { (top || bottom) && (left || right) }
}

/// Selection math ported from Kap (`renderer/containers/cropper.js`, `renderer/utils/inputs.js`).
/// All rects are display-local points with a top-left origin; `bounds` is the display size.
public enum CropperGeometry {
    public static let minSize: CGFloat = 20

    /// Turns the first drag movement on an empty overlay into a selection and the handle being dragged.
    public static func pick(from start: CGPoint, to point: CGPoint) -> (rect: CGRect, handle: ResizeHandle)? {
        let width = abs(start.x - point.x), height = abs(start.y - point.y)
        guard width > 0 || height > 0 else { return nil }
        let top = point.y < start.y, left = point.x < start.x
        return (CGRect(x: min(point.x, start.x), y: min(point.y, start.y), width: width, height: height),
                ResizeHandle(top: top, bottom: !top, left: left, right: !left))
    }

    public static func resize(_ rect: CGRect, handle: ResizeHandle, to point: CGPoint, original: CGRect,
                              ratio: AspectRatio, ratioLocked: Bool, fromCenter: Bool,
                              bounds: CGSize) -> (rect: CGRect, handle: ResizeHandle) {
        let screenWidth = bounds.width, screenHeight = bounds.height
        let pageX = min(max(point.x, 0), screenWidth), pageY = min(max(point.y, 0), screenHeight)
        let (x, y, width, height) = (rect.minX, rect.minY, rect.width, rect.height)
        let (top, bottom, left, right) = (handle.top, handle.bottom, handle.left, handle.right)
        let rw = CGFloat(ratio.width), rh = CGFloat(ratio.height)
        var current = handle
        var nx = x, ny = y, nw = width, nh = height

        if top {
            ny = pageY
            nh = height + y - pageY
            if fromCenter {
                nh = min(2 * (screenHeight - y) - height, nh + y - pageY)
                ny = y - (nh - height) / 2
            }
        } else if bottom {
            nh = pageY - y
            ny = y
            if fromCenter {
                ny = max(0, y + height - nh)
                nh = height + 2 * (y - ny)
            }
        }
        if (top || bottom), nh < 0, !ratioLocked {
            ny += nh
            nh = -nh
            current.bottom = !bottom
            current.top = !top
        }

        if left {
            nx = pageX
            nw = width + x - pageX
            if fromCenter {
                nw = min(2 * (screenWidth - x) - width, nw + x - pageX)
                nx = x - (nw - width) / 2
            }
        } else if right {
            nw = pageX - x
            nx = x
            if fromCenter {
                nx = max(0, x + width - nw)
                nw = width + 2 * (x - nx)
            }
        }
        if (left || right), nw < 0, !ratioLocked {
            nx += nw
            nw = -nw
            current.left = !left
            current.right = !right
        }

        if ratioLocked {
            if nw < 0, nh < 0 {
                current = ResizeHandle(top: !top, bottom: !bottom, left: !left, right: !right)
            }
            // The dimension that changed the most drives the other one.
            if (nw - original.width) * rh > (nh - original.height) * rw {
                var lockedHeight = ceil(nw * rh / rw)
                if fromCenter {
                    ny += (nh - lockedHeight) / 2
                    if ny < 0 || ny + lockedHeight > screenHeight {
                        if ny < 0 {
                            lockedHeight += ny * 2
                            ny = 0
                        } else {
                            lockedHeight -= (lockedHeight - (screenHeight - ny)) * 2
                            ny = screenHeight - lockedHeight
                        }
                        let lockedWidth = ceil(lockedHeight * rw / rh)
                        nx += (nw - lockedWidth) / 2
                        nw = lockedWidth
                    }
                } else if top {
                    ny += nh - lockedHeight
                    if ny < 0 {
                        lockedHeight += ny
                        let lockedWidth = ceil(lockedHeight * rw / rh)
                        ny = 0
                        if left { nx += nw - lockedWidth }
                        nw = lockedWidth
                    }
                } else if ny + lockedHeight > screenHeight {
                    lockedHeight = screenHeight - ny
                    let lockedWidth = ceil(lockedHeight * rw / rh)
                    if left { nx += nw - lockedWidth }
                    nw = lockedWidth
                }
                nh = lockedHeight
            } else {
                var lockedWidth = ceil(nh * rw / rh)
                if fromCenter {
                    nx += (nw - lockedWidth) / 2
                    if nx < 0 || nx + lockedWidth > screenWidth {
                        if nx < 0 {
                            lockedWidth += nx * 2
                            nx = 0
                        } else {
                            lockedWidth -= (lockedWidth - (screenWidth - nx)) * 2
                            nx = screenWidth - lockedWidth
                        }
                        let lockedHeight = ceil(lockedWidth * rh / rw)
                        ny += (nh - lockedHeight) / 2
                        nh = lockedHeight
                    }
                } else if left {
                    nx += nw - lockedWidth
                    if nx < 0 {
                        lockedWidth += nx
                        let lockedHeight = ceil(lockedWidth * rh / rw)
                        nx = 0
                        if top { ny += nh - lockedHeight }
                        nh = lockedHeight
                    }
                } else if nx + lockedWidth > screenWidth {
                    lockedWidth = screenWidth - nx
                    let lockedHeight = ceil(lockedWidth * rh / rw)
                    if top { ny += nh - lockedHeight }
                    nh = lockedHeight
                }
                nw = lockedWidth
            }
        }

        // Safety net beyond Kap: the ported math can overshoot by a rounding step or go negative when a
        // locked drag crosses over; keep the live rect a valid rect inside the display.
        return (clampInside(CGRect(x: nx, y: ny, width: nw, height: nh).standardized, bounds: bounds), current)
    }

    public static func move(_ rect: CGRect, by delta: CGVector, bounds: CGSize) -> CGRect {
        nudge(rect, dx: delta.dx, dy: delta.dy, bounds: bounds)
    }

    /// Applied on mouse-up: at least 20 × 20 and fully on the display (Kap `stopResizing`).
    public static func finishResize(_ rect: CGRect, bounds: CGSize) -> CGRect {
        let r = rect.standardized
        return resizeTo(origin: r.origin, size: CGSize(width: max(minSize, r.width), height: max(minSize, r.height)),
                        bounds: bounds)
    }

    /// Kap `setRatio`: keep the width where possible.
    public static func apply(ratio: AspectRatio, to rect: CGRect, bounds: CGSize) -> CGRect {
        let rw = CGFloat(ratio.width), rh = CGFloat(ratio.height)
        var width = rect.width
        let computedHeight = ceil(width * rh / rw)
        let height = max(minSize, min(bounds.height, computedHeight))
        if height != computedHeight { width = ceil(height * rw / rh) }
        return resizeTo(origin: rect.origin, size: CGSize(width: width, height: height), bounds: bounds)
    }

    /// Kap `swapDimensions`.
    public static func swapDimensions(_ rect: CGRect, ratio: AspectRatio,
                                      bounds: CGSize) -> (rect: CGRect, ratio: AspectRatio) {
        var width = rect.height
        let height = min(rect.width, bounds.height)
        if height != rect.width { width = ceil(height * CGFloat(ratio.height) / CGFloat(ratio.width)) }
        return (resizeTo(origin: rect.origin, size: CGSize(width: width, height: height), bounds: bounds), ratio.swapped)
    }

    /// Kap `handleWidthInput` (without the debounce). `clamped` means the field should shake.
    public static func setWidth(_ value: Int, of rect: CGRect, ratio: AspectRatio, ratioLocked: Bool,
                                bounds: CGSize) -> (rect: CGRect, clamped: Bool) {
        var width = max(minSize, min(bounds.width, CGFloat(value)))
        var clamped = width != CGFloat(value)
        var height: CGFloat
        if ratioLocked {
            let computed = ceil(width * CGFloat(ratio.height) / CGFloat(ratio.width))
            height = max(minSize, min(bounds.height, computed))
            if height != computed {
                clamped = true
                width = ceil(height * CGFloat(ratio.width) / CGFloat(ratio.height))
            }
        } else {
            height = rect.height > 0 ? rect.height : minSize
        }
        return (resizeTo(origin: rect.origin, size: CGSize(width: width, height: height), bounds: bounds), clamped)
    }

    /// Kap `handleHeightInput` (without the debounce).
    public static func setHeight(_ value: Int, of rect: CGRect, ratio: AspectRatio, ratioLocked: Bool,
                                 bounds: CGSize) -> (rect: CGRect, clamped: Bool) {
        var height = max(minSize, min(bounds.height, CGFloat(value)))
        var clamped = height != CGFloat(value)
        var width: CGFloat
        if ratioLocked {
            let computed = ceil(height * CGFloat(ratio.width) / CGFloat(ratio.height))
            width = max(minSize, min(bounds.width, computed))
            if width != computed {
                clamped = true
                height = ceil(width * CGFloat(ratio.height) / CGFloat(ratio.width))
            }
        } else {
            width = rect.width > 0 ? rect.width : minSize
        }
        return (resizeTo(origin: rect.origin, size: CGSize(width: width, height: height), bounds: bounds), clamped)
    }

    /// Moves the rect, clamped so it stays fully on the display.
    public static func nudge(_ rect: CGRect, dx: CGFloat, dy: CGFloat, bounds: CGSize) -> CGRect {
        var r = rect
        r.origin.x = min(max(0, r.minX + dx), max(0, bounds.width - r.width))
        r.origin.y = min(max(0, r.minY + dy), max(0, bounds.height - r.height))
        return r
    }

    /// Kap `resizeTo`: keeps the origin unless the new size would leave the display. Also clamps the size.
    public static func resizeTo(origin: CGPoint, size: CGSize, bounds: CGSize) -> CGRect {
        clampInside(CGRect(origin: origin, size: size), bounds: bounds)
    }

    /// The capture target for a display-local selection. SCK's `sourceRect` is display-local with a
    /// top-left origin too, so no flip is needed; fractional points are rounded outward.
    public static func captureTarget(rect: CGRect, displayID: CGDirectDisplayID, scale: CGFloat) -> CaptureTarget {
        CaptureTarget(displayID: displayID, sourceRect: rect.standardized.integral, scale: scale)
    }

    /// Maps a window frame in CG global coordinates (top-left origin, as `SCWindow.frame`) to the display
    /// containing its centre, as a display-local rect clipped to that display. `displays` use `CGDisplayBounds`.
    public static func locate(windowFrame: CGRect,
                              displays: [(id: CGDirectDisplayID, bounds: CGRect)]) -> (displayID: CGDirectDisplayID, rect: CGRect)? {
        let center = CGPoint(x: windowFrame.midX, y: windowFrame.midY)
        guard let display = displays.first(where: { $0.bounds.contains(center) }) else { return nil }
        let clipped = windowFrame.intersection(display.bounds)
        guard !clipped.isNull, !clipped.isEmpty else { return nil }
        return (display.id, clipped.offsetBy(dx: -display.bounds.minX, dy: -display.bounds.minY))
    }

    private static func clampInside(_ rect: CGRect, bounds: CGSize) -> CGRect {
        let width = min(rect.width, bounds.width), height = min(rect.height, bounds.height)
        return CGRect(x: min(max(0, rect.minX), bounds.width - width),
                      y: min(max(0, rect.minY), bounds.height - height),
                      width: width, height: height)
    }
}
