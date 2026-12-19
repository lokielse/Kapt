// Renders the Kapt app icon (original artwork) into an .icns file and a PNG for the README.
// Usage: swift scripts/make-icon.swift App/Resources/AppIcon.icns docs/images/icon.png
// Design: a white squircle with gradient corner brackets (the selection) around a gradient
// dot (record). The menu bar version of the same mark is drawn in App/MenuBarIcon.swift.
import AppKit

let args = CommandLine.arguments
let icns = URL(fileURLWithPath: args.count > 1 ? args[1] : "AppIcon.icns")
let png = args.count > 2 ? URL(fileURLWithPath: args[2]) : nil

func color(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}
let accent = NSGradient(colors: [color(0x7B3FF2), color(0x4F7BE8), color(0x10D9B8)])!

func render(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.clear(CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let s = CGFloat(pixels)
    // macOS icon grid: 824/1024 body with ~10% margin, so macOS 26 shows it as-is.
    let inset = s * 0.0977
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let squircle = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)

    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowBlurRadius = s * 0.025
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    NSGradient(colors: [color(0xFFFFFF), color(0xEDEFF3)])!.draw(in: squircle, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Thicker strokes at small sizes keep the mark legible in Finder lists.
    let weight: CGFloat = pixels <= 32 ? 1.35 : pixels <= 64 ? 1.15 : 1
    let frame = body.insetBy(dx: body.width * 0.2, dy: body.width * 0.2)
    let arm = frame.width * 0.28
    let marks = NSBezierPath()
    for (x, y, dx, dy) in [(frame.minX, frame.minY, 1.0, 1.0), (frame.maxX, frame.minY, -1.0, 1.0),
                           (frame.minX, frame.maxY, 1.0, -1.0), (frame.maxX, frame.maxY, -1.0, -1.0)] {
        marks.move(to: NSPoint(x: x + dx * arm, y: y))
        marks.line(to: NSPoint(x: x, y: y))
        marks.line(to: NSPoint(x: x, y: y + dy * arm))
    }
    ctx.saveGState()
    ctx.addPath(marks.cgPath)
    ctx.setLineWidth(body.width * 0.06 * weight)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.replacePathWithStrokedPath()
    let r = body.width * 0.15 * min(weight, 1.15)
    ctx.addEllipse(in: CGRect(x: body.midX - r, y: body.midY - r, width: 2 * r, height: 2 * r))
    ctx.clip()
    // One gradient across the whole mark: violet bottom-left to teal top-right.
    accent.draw(in: frame.insetBy(dx: -body.width * 0.04, dy: -body.width * 0.04), angle: 45)
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(pixels: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(pixels: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try task.run()
task.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
guard task.terminationStatus == 0 else { fatalError("iconutil failed") }
print("wrote \(icns.path)")
if let png {
    try render(pixels: 256).write(to: png)
    print("wrote \(png.path)")
}
