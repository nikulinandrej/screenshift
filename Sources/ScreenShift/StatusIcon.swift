import AppKit
import ScreenShiftCore

enum StatusIcon {
    static func image(position: LayoutPosition?, available: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 26, height: 20), flipped: false) { _ in
            NSColor.labelColor.setStroke()
            func screen(_ rect: NSRect) {
                let path = NSBezierPath(roundedRect: rect, xRadius: 1.2, yRadius: 1.2)
                path.lineWidth = 1.3
                path.stroke()
            }
            if !available {
                screen(NSRect(x: 6, y: 5, width: 14, height: 10))
                let base = NSBezierPath()
                base.move(to: NSPoint(x: 4, y: 3))
                base.line(to: NSPoint(x: 22, y: 3))
                base.lineWidth = 1.3
                base.stroke()
            } else if position == .left {
                screen(NSRect(x: 1, y: 5, width: 9, height: 8))
                screen(NSRect(x: 13, y: 3, width: 12, height: 13))
            } else if position == .below {
                screen(NSRect(x: 5, y: 10, width: 16, height: 9))
                screen(NSRect(x: 8, y: 1, width: 10, height: 6))
            } else {
                screen(NSRect(x: 1, y: 8, width: 13, height: 10))
                screen(NSRect(x: 16, y: 2, width: 9, height: 7))
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
