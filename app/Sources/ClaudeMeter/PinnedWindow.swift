import AppKit
import MeterCore
import SwiftUI

/// A floating panel that never takes keyboard focus.
private final class PinnedPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Shows the SwiftUI view and lets the user drag the window from any point.
private final class DraggableHostingView: NSHostingView<PinnedView> {
    // Send all clicks here instead of to the views inside.
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    // React to the first click, even though another app is active.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

/// Creates the pinned window and keeps it in step with the settings.
final class PinnedWindowController: NSObject, NSWindowDelegate {
    private let settings: PinSettings
    private let panel: NSPanel
    private var isPlacing = false

    init(model: MeterModel, settings: PinSettings) {
        self.settings = settings
        panel = PinnedPanel(
            // The view reports its real height as soon as it is drawn.
            contentRect: NSRect(x: 0, y: 0, width: PinnedView.width, height: 92),
            // Non-activating: a click does not switch apps.
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        super.init()

        // `[weak self]` avoids a reference cycle, similar to std::weak_ptr.
        let content = PinnedView(model: model, settings: settings) { [weak self] height in
            // Waits until SwiftUI has finished its layout.
            DispatchQueue.main.async { self?.setHeight(height) }
        }
        let hostingView = DraggableHostingView(rootView: content)
        // This class sets the window size, so that the top edge stays in place.
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        panel.level = .floating
        // Show on every desktop, and over full-screen apps.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // Panels hide by default when their app is not active.
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.delegate = self

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        place(height: panel.frame.height)
        applySettings()
    }

    func applySettings() {
        panel.ignoresMouseEvents = settings.isClickThrough
        // Normally only the background fades, inside PinnedView.
        panel.alphaValue = settings.fadesText ? settings.opacity : 1
        if settings.isPinned {
            // Shows the window without activating this app.
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else {
            panel.orderOut(nil)
        }
    }

    @objc private func screensChanged() {
        place(height: panel.frame.height)
    }

    private func setHeight(_ height: CGFloat) {
        if height != panel.frame.height { place(height: height) }
    }

    /// Moves the window to its saved place, with the given height.
    private func place(height: CGFloat) {
        let size = CGSize(width: PinnedView.width, height: height)
        let origin = pinnedWindowOrigin(
            topLeft: settings.topLeft,
            size: size,
            // The menu bar screen comes first in `NSScreen.screens`.
            screens: NSScreen.screens.map(\.visibleFrame)
        )
        isPlacing = true
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        isPlacing = false
    }

    func windowDidMove(_ notification: Notification) {
        // Save only drags by the user. The app also moves the window itself, and
        // so does macOS, for example when a monitor is unplugged.
        let isDragging = NSEvent.pressedMouseButtons != 0 && !isPlacing
        if isDragging {
            settings.topLeft = CGPoint(x: panel.frame.minX, y: panel.frame.maxY)
        }
    }
}
