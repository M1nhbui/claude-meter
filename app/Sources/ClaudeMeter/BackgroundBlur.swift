import AppKit
import SwiftUI

/// Blurs whatever is behind the window. `NSViewRepresentable` lets SwiftUI show
/// an AppKit view.
struct BackgroundBlur: NSViewRepresentable {
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSView {
        // Clear glass changes the gray the least, but it needs macOS 26. The `#if`
        // skips it when an older Swift, which does not know it, builds the app.
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.style = .clear
            glass.cornerRadius = cornerRadius
            return glass
        }
        #endif
        return makeOlderBlur()
    }

    func updateNSView(_ view: NSView, context: Context) {}

    /// Darker than clear glass.
    private func makeOlderBlur() -> NSView {
        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        // Panels of a background app would otherwise lose the blur.
        blur.state = .active
        blur.maskImage = roundedMask()
        return blur
    }

    /// Only the middle of this small image stretches, so the corners stay round.
    private func roundedMask() -> NSImage {
        let side = cornerRadius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { bounds in
            let radius = cornerRadius
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(
            top: cornerRadius, left: cornerRadius, bottom: cornerRadius, right: cornerRadius
        )
        image.resizingMode = .stretch
        return image
    }
}
