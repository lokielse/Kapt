import CoreGraphics
import Testing
@testable import KaptCore

private let screen = CGSize(width: 1440, height: 900)
private let r169 = AspectRatio(width: 16, height: 9)
private let br = ResizeHandle(top: false, bottom: true, left: false, right: true)
private let tl = ResizeHandle(top: true, bottom: false, left: true, right: false)

private func ratioHolds(_ r: CGRect, _ ratio: AspectRatio) -> Bool {
    abs(r.height - r.width * CGFloat(ratio.height) / CGFloat(ratio.width)) <= 1
}

@Suite struct CropperGeometryTests {
    @Test func pickNeedsMovement() {
        #expect(CropperGeometry.pick(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 100, y: 100)) == nil)
        let picked = CropperGeometry.pick(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 50, y: 40))
        #expect(picked?.rect == CGRect(x: 50, y: 40, width: 50, height: 60))
        #expect(picked?.handle == tl)
    }

    @Test func unlockedResizeFlipsOver() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        let result = CropperGeometry.resize(rect, handle: br, to: CGPoint(x: 50, y: 50), original: rect,
                                            ratio: .defaultRatio, ratioLocked: false, fromCenter: false, bounds: screen)
        #expect(result.rect == CGRect(x: 50, y: 50, width: 50, height: 50))
        #expect(result.handle == tl)
    }

    @Test func lockedResizeWidthDrivesHeight() {
        let rect = CGRect(x: 100, y: 100, width: 160, height: 90)
        let result = CropperGeometry.resize(rect, handle: br, to: CGPoint(x: 360, y: 190), original: rect,
                                            ratio: r169, ratioLocked: true, fromCenter: false, bounds: screen)
        #expect(result.rect == CGRect(x: 100, y: 100, width: 260, height: 147))
    }

    @Test func lockedFromCenterNearTopStaysOnScreen() {
        let rect = CGRect(x: 500, y: 10, width: 160, height: 90)
        let result = CropperGeometry.resize(rect, handle: br, to: CGPoint(x: 900, y: 150), original: rect,
                                            ratio: r169, ratioLocked: true, fromCenter: true, bounds: screen)
        #expect(result.rect.minY >= 0)
        #expect(ratioHolds(result.rect, r169))
    }

    @Test func lockedTopLeftPastTopEdge() {
        let rect = CGRect(x: 100, y: 50, width: 160, height: 90)
        let result = CropperGeometry.resize(rect, handle: tl, to: CGPoint(x: 0, y: 0), original: rect,
                                            ratio: r169, ratioLocked: true, fromCenter: false, bounds: screen)
        #expect(result.rect.minY == 0)
        #expect(ratioHolds(result.rect, r169))
    }

    @Test func moveClampsEachAxis() {
        let moved = CropperGeometry.move(CGRect(x: 0, y: 0, width: 100, height: 100), by: CGVector(dx: 10, dy: -10), bounds: screen)
        #expect(moved == CGRect(x: 10, y: 0, width: 100, height: 100))
    }

    @Test func finishResizeEnforcesMinimumInsideScreen() {
        #expect(CropperGeometry.finishResize(CGRect(x: 10, y: 10, width: 5, height: 5), bounds: screen)
            == CGRect(x: 10, y: 10, width: 20, height: 20))
        #expect(CropperGeometry.finishResize(CGRect(x: 1435, y: 895, width: 5, height: 5), bounds: screen)
            == CGRect(x: 1420, y: 880, width: 20, height: 20))
    }

    @Test func applyRatio() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let square = AspectRatio(width: 1, height: 1)
        #expect(CropperGeometry.apply(ratio: square, to: rect, bounds: screen) == CGRect(x: 0, y: 0, width: 400, height: 400))
        #expect(CropperGeometry.apply(ratio: square, to: rect, bounds: CGSize(width: 1440, height: 300))
            == CGRect(x: 0, y: 0, width: 300, height: 300))
    }

    @Test func swapDimensions() {
        let result = CropperGeometry.swapDimensions(CGRect(x: 0, y: 0, width: 400, height: 300), ratio: .defaultRatio, bounds: screen)
        #expect(result.rect == CGRect(x: 0, y: 0, width: 300, height: 400))
        #expect(result.ratio == AspectRatio(width: 3, height: 4))
    }

    @Test func setWidthClamps() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let big = CropperGeometry.setWidth(99999, of: rect, ratio: .defaultRatio, ratioLocked: false, bounds: screen)
        #expect(big.rect.width == 1440)
        #expect(big.clamped)
        let small = CropperGeometry.setWidth(5, of: rect, ratio: .defaultRatio, ratioLocked: false, bounds: screen)
        #expect(small.rect.width == 20)
        #expect(small.clamped)
        let locked = CropperGeometry.setWidth(1600, of: rect, ratio: r169, ratioLocked: true, bounds: screen)
        #expect(locked.rect.size == CGSize(width: 1440, height: 810))
        let negative = CropperGeometry.setHeight(-5, of: rect, ratio: .defaultRatio, ratioLocked: false, bounds: screen)
        #expect(negative.rect.height == 20)
        #expect(negative.clamped)
    }

    @Test func nudgeStaysOnScreen() {
        #expect(CropperGeometry.nudge(CGRect(x: 0, y: 0, width: 100, height: 100), dx: -10, dy: 1, bounds: screen)
            == CGRect(x: 0, y: 1, width: 100, height: 100))
    }

    @Test func sourceRectOnSecondaryDisplay() {
        // A display-local selection maps to SCK's display-local sourceRect unchanged, whatever the
        // display's global origin; pixel size follows the display's own scale.
        let rect = CGRect(x: 10, y: 20, width: 300, height: 200)
        let target1 = CropperGeometry.captureTarget(rect: rect, displayID: 2, scale: 1)
        #expect(target1.sourceRect == rect)
        #expect(target1.displayID == 2)
        #expect(CaptureGeometry.evenPixelSize(points: target1.sourceRect.size, scale: target1.scale) == PixelSize(width: 300, height: 200))
        let target2 = CropperGeometry.captureTarget(rect: rect, displayID: 2, scale: 2)
        #expect(CaptureGeometry.evenPixelSize(points: target2.sourceRect.size, scale: target2.scale) == PixelSize(width: 600, height: 400))
        // Fractional points (from mouse positions) are rounded outward to whole points.
        let fractional = CropperGeometry.captureTarget(rect: CGRect(x: 10.4, y: 20.6, width: 99.2, height: 50.1), displayID: 1, scale: 2)
        #expect(fractional.sourceRect == CGRect(x: 10, y: 20, width: 100, height: 51))
    }

    @Test func windowFrameToDisplayLocal() {
        // CG global (top-left) window frame → the display containing its centre, display-local and clipped.
        let displays: [(id: CGDirectDisplayID, bounds: CGRect)] = [
            (1, CGRect(x: 0, y: 0, width: 1440, height: 900)),
            (2, CGRect(x: 1440, y: -200, width: 1920, height: 1080)),
        ]
        let onSecond = CropperGeometry.locate(windowFrame: CGRect(x: 1500, y: -100, width: 800, height: 600), displays: displays)
        #expect(onSecond?.displayID == 2)
        #expect(onSecond?.rect == CGRect(x: 60, y: 100, width: 800, height: 600))
        let overhanging = CropperGeometry.locate(windowFrame: CGRect(x: -100, y: 500, width: 600, height: 600), displays: displays)
        #expect(overhanging?.displayID == 1)
        #expect(overhanging?.rect == CGRect(x: 0, y: 500, width: 500, height: 400))
        #expect(CropperGeometry.locate(windowFrame: CGRect(x: 5000, y: 5000, width: 10, height: 10), displays: displays) == nil)
    }

    @Test func randomResizesStayInBounds() {
        var seed: UInt64 = 42
        func next(_ limit: CGFloat) -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(1 << 31) * limit
        }
        for _ in 0..<50 {
            let rect = CGRect(x: next(1200), y: next(700), width: 20 + next(200), height: 20 + next(150))
            let handle = ResizeHandle.all[Int(next(7.99))]
            let ratio = AspectRatio.presets[Int(next(5.99))]
            let result = CropperGeometry.resize(rect, handle: handle, to: CGPoint(x: next(1600) - 80, y: next(1000) - 50),
                                                original: rect, ratio: ratio, ratioLocked: next(1) > 0.5,
                                                fromCenter: next(1) > 0.5, bounds: screen)
            let bounds = CGRect(origin: .zero, size: screen)
            #expect(bounds.contains(result.rect))
            let finished = CropperGeometry.finishResize(result.rect, bounds: screen)
            #expect(bounds.contains(finished))
            #expect(finished.width >= 20 && finished.height >= 20)
        }
    }
}

@Suite struct ResizeHandleTests {
    @Test func eightHandles() {
        #expect(ResizeHandle.all.count == 8)
        #expect(ResizeHandle.all.filter(\.isCorner).count == 4)
    }
}
