import CoreGraphics
import Testing
@testable import KaptCore

private let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
private let rightSecondary = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
private let above = CGRect(x: 0, y: 900, width: 1440, height: 900)

@Test func sourceRectOnPrimary() {
    #expect(CaptureGeometry.sourceRect(forGlobalRect: CGRect(x: 100, y: 100, width: 200, height: 100), displayFrame: primary)
        == CGRect(x: 100, y: 700, width: 200, height: 100))
}

@Test func sourceRectOnRightSecondary() {
    #expect(CaptureGeometry.sourceRect(forGlobalRect: CGRect(x: 1540, y: 80, width: 400, height: 300), displayFrame: rightSecondary)
        == CGRect(x: 100, y: 700, width: 400, height: 300))
}

@Test func sourceRectOnDisplayAbove() {
    #expect(CaptureGeometry.sourceRect(forGlobalRect: CGRect(x: 10, y: 1000, width: 100, height: 100), displayFrame: above)
        == CGRect(x: 10, y: 700, width: 100, height: 100))
}

@Test(arguments: [
    (CGRect(x: 100, y: 100, width: 200, height: 100), primary),
    (CGRect(x: 1540, y: 80, width: 400, height: 300), rightSecondary),
    (CGRect(x: 10, y: 1000, width: 100, height: 100), above),
])
func globalRectRoundTrips(rect: CGRect, display: CGRect) {
    let source = CaptureGeometry.sourceRect(forGlobalRect: rect, displayFrame: display)
    #expect(CaptureGeometry.globalRect(forSourceRect: source, displayFrame: display) == rect)
}

@Test func appKitRectFromTopLeft() {
    #expect(CaptureGeometry.appKitRect(fromTopLeftGlobal: CGRect(x: 50, y: 0, width: 300, height: 200), primaryDisplayHeight: 900)
        == CGRect(x: 50, y: 700, width: 300, height: 200))
}

@Test func evenPixelSizeFloorsToEven() {
    #expect(CaptureGeometry.evenPixelSize(points: CGSize(width: 100.5, height: 51), scale: 2) == PixelSize(width: 200, height: 102))
    #expect(CaptureGeometry.evenPixelSize(points: CGSize(width: 101, height: 57), scale: 1) == PixelSize(width: 100, height: 56))
    #expect(CaptureGeometry.evenPixelSize(points: CGSize(width: 0.4, height: 0.4), scale: 1) == PixelSize(width: 2, height: 2))
}

@Test func scaledKeepsAspectAndEven() {
    #expect(CaptureGeometry.scaled(PixelSize(width: 2880, height: 1800), toWidth: 1440) == PixelSize(width: 1440, height: 900))
    #expect(CaptureGeometry.scaled(PixelSize(width: 1001, height: 500), toWidth: 501) == PixelSize(width: 500, height: 250))
}
