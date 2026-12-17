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

    init(model: MeterModel, settings: PinSettings) {
        self.settings = settings
        panel = PinnedPanel(
            contentRect: NSRect(origin: .zero, size: PinnedView.size),
            // Non-activating: a click does not switch apps.
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        super.init()

        panel.contentView = DraggableHostingView(
            rootView: PinnedView(model: model, settings: settings)
        )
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
            selector: #selector(moveToSavedPosition),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        moveToSavedPosition()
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

    @objc private func moveToSavedPosition() {
        // The menu bar screen comes first in `NSScreen.screens`.
        let origin = pinnedWindowOrigin(
            saved: settings.position,
            size: panel.frame.size,
            screens: NSScreen.screens.map(\.visibleFrame)
        )
        panel.setFrameOrigin(origin)
    }

    func windowDidMove(_ notification: Notification) {
        // Save only drags by the user. macOS also moves windows itself, for
        // example when a monitor is unplugged.
        let isDragging = NSEvent.pressedMouseButtons != 0
        if isDragging { settings.position = panel.frame.origin }
    }
}
