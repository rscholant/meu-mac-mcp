import AppKit

/// Monochrome display and pointer from the Meu Mac MCP application icon.
enum MenuBarIcon {
    static let image: NSImage = {
        let size = NSSize(width: 22, height: 18)
        let image = NSImage(size: size, flipped: true) { _ in
            let scale: CGFloat = 0.20
            func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
                NSPoint(x: 11 + (x - 64) * scale, y: 9 + (y - 65) * scale)
            }
            let origin = point(20, 28)
            let display = NSBezierPath(
                roundedRect: NSRect(origin: origin, size: NSSize(width: 88 * scale, height: 60 * scale)),
                xRadius: 10 * scale, yRadius: 10 * scale
            )
            display.lineWidth = 6 * scale
            display.lineCapStyle = .round
            NSColor.black.setStroke()
            display.stroke()

            let stand = NSBezierPath()
            stand.lineWidth = 6 * scale
            stand.lineCapStyle = .round
            stand.move(to: point(64, 89))
            stand.line(to: point(64, 101))
            stand.move(to: point(48, 102))
            stand.line(to: point(80, 102))
            stand.stroke()

            let cursor = NSBezierPath()
            cursor.move(to: point(64, 43))
            for p in [(91.0, 63.0), (78, 66), (85, 76), (78, 81), (70, 70), (63, 78)] {
                cursor.line(to: point(p.0, p.1))
            }
            cursor.close()
            NSColor.black.setFill()
            cursor.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Meu Mac MCP"
        return image
    }()
}
