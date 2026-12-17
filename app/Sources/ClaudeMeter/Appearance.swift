import AppKit
import MeterCore
import SwiftUI

// An extension adds members to a type from elsewhere. This one works on an
// optional level, where nil means "no current data" and is shown in gray.
extension Optional where Wrapped == UsageLevel {
    var nsColor: NSColor {
        switch self {
        case .normal: return .adaptive(light: 0x0B6E78, dark: 0x4FC3CD)
        case .warning: return .adaptive(light: 0xC27A00, dark: 0xFFC04D)
        case .critical: return .adaptive(light: 0xD92D3A, dark: 0xFF6B70)
        case nil: return .systemGray
        }
    }
}

extension Optional where Wrapped == UsageLevel {
    /// Lighter colors for the pinned window, which is always dark.
    var pinnedColor: Color {
        switch self {
        case .normal: return Color(nsColor: NSColor(hex: 0x7FE3EC))
        case .warning: return Color(nsColor: NSColor(hex: 0xFFCB66))
        case .critical: return Color(nsColor: NSColor(hex: 0xFFA3A6))
        case nil: return Color(nsColor: NSColor(hex: 0xD5D8DD))
        }
    }
}

extension NSColor {
    /// `hex` is written as in web colors, for example 0xFFB838.
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
            green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    /// A color that follows light and dark mode. macOS runs the closure each
    /// time it draws, so a change of mode needs no extra code.
    static func adaptive(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark ? dark : light
        }
    }

    static func adaptive(light: UInt32, dark: UInt32) -> NSColor {
        adaptive(light: NSColor(hex: light), dark: NSColor(hex: dark))
    }
}

extension Color {
    static let normalLevel = Color(nsColor: UsageLevel?.some(.normal).nsColor)
    static let criticalText = Color(nsColor: .adaptive(light: 0xB81F2C, dark: 0xFF9A9D))
    static let needsYouBackground = Color(nsColor: NSColor(hex: 0xFFB838))
    static let needsYouText = Color(nsColor: NSColor(hex: 0x2B1B00))
    static let tile = Color(nsColor: .adaptive(
        light: .white.withAlphaComponent(0.6), dark: .white.withAlphaComponent(0.13)
    ))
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
        // Black or white, to match the menu bar text.
        NSColor.labelColor.withAlphaComponent(0.18).setStroke()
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
