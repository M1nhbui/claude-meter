import AppKit
import MeterCore
import SwiftUI

// An extension adds members to a type from elsewhere. This one works on an
// optional level, where nil means "no current data" and is shown in gray.
extension Optional where Wrapped == UsageLevel {
    var nsColor: NSColor {
        switch self {
        case .normal: return .systemGreen
        case .warning: return .systemYellow
        case .critical: return .systemRed
        case nil: return .systemGray
        }
    }
}

extension SessionStatus {
    var color: Color {
        switch self {
        case .needsYou: return .orange
        case .done: return .green
        case .working: return .blue
        case .stopped: return .gray
        }
    }
}

/// Draws the small ring for the menu bar.
func makeRingImage(fraction: Double, color: NSColor) -> NSImage {
    let size = NSSize(width: 16, height: 16)
    let lineWidth: CGFloat = 2.5
    let image = NSImage(size: size, flipped: false) { bounds in
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let radius = bounds.width / 2 - lineWidth

        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        track.lineWidth = lineWidth
        NSColor.systemGray.withAlphaComponent(0.4).setStroke()
        track.stroke()

        if fraction > 0 {
            // Starts at the top and goes clockwise.
            let arc = NSBezierPath()
            arc.appendArc(
                withCenter: center,
                radius: radius,
                startAngle: 90,
                endAngle: 90 - 360 * fraction,
                clockwise: true
            )
            arc.lineWidth = lineWidth
            color.setStroke()
            arc.stroke()
        }
        return true
    }
    // A template image would lose its color in the menu bar.
    image.isTemplate = false
    return image
}
