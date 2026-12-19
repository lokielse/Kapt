import AppKit

/// The menu bar version of the app icon: four corner brackets around a dot, drawn as a vector
/// template image so it follows the menu bar's light/dark appearance and stays sharp at any scale.
enum MenuBarIcon {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let frame = rect.insetBy(dx: 2, dy: 2)
            let arm: CGFloat = 4.5
            let marks = NSBezierPath()
            marks.lineWidth = 1.6
            marks.lineCapStyle = .round
            marks.lineJoinStyle = .round
            for (x, y, dx, dy) in [(frame.minX, frame.minY, 1.0, 1.0), (frame.maxX, frame.minY, -1.0, 1.0),
                                   (frame.minX, frame.maxY, 1.0, -1.0), (frame.maxX, frame.maxY, -1.0, -1.0)] {
                marks.move(to: NSPoint(x: x + dx * arm, y: y))
                marks.line(to: NSPoint(x: x, y: y))
                marks.line(to: NSPoint(x: x, y: y + dy * arm))
            }
            NSColor.black.set()
            marks.stroke()
            let r: CGFloat = 3
            NSBezierPath(ovalIn: NSRect(x: rect.midX - r, y: rect.midY - r, width: 2 * r, height: 2 * r)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Kapt"
        return image
    }
}
