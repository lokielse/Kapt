import AppKit

/// Menu bar images, drawn as vector templates so they follow the menu bar appearance.
enum MenuBarIcons {
    private static let size = NSSize(width: 18, height: 18)

    /// The app icon's corner brackets around a dot.
    static func idle() -> NSImage {
        template("Kapt") { rect in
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
            marks.stroke()
            let r: CGFloat = 3
            NSBezierPath(ovalIn: NSRect(x: rect.midX - r, y: rect.midY - r, width: 2 * r, height: 2 * r)).fill()
        }
    }

    /// Recording: a stop square inside a ring that fills once per minute (`progress` in 0...1).
    static func recording(progress: Double) -> NSImage {
        template("Recording — click to stop") { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let track = NSBezierPath(ovalIn: rect.insetBy(dx: 2.5, dy: 2.5))
            track.lineWidth = 1.2
            NSColor.black.withAlphaComponent(0.35).setStroke()
            track.stroke()
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: 6.5, startAngle: 90, endAngle: 90 - 360 * max(0.02, progress), clockwise: true)
            arc.lineWidth = 1.8
            arc.lineCapStyle = .round
            NSColor.black.setStroke()
            arc.stroke()
            NSBezierPath(roundedRect: NSRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6), xRadius: 1.2, yRadius: 1.2).fill()
        }
    }

    /// Paused: two bars.
    static func paused() -> NSImage {
        template("Paused — click to resume") { rect in
            for x in [rect.midX - 3.5, rect.midX + 1] {
                NSBezierPath(roundedRect: NSRect(x: x, y: rect.midY - 4, width: 2.5, height: 8), xRadius: 1, yRadius: 1).fill()
            }
        }
    }

    private static func template(_ description: String, draw: @escaping (NSRect) -> Void) -> NSImage {
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.set()
            draw(rect)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }
}
