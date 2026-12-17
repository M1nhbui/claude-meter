import AppKit
import MeterCore
import SwiftUI

/// Owns the menu bar item, the dropdown, and the one-second timer.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = MeterModel(stateFolder: MeterModel.defaultStateFolder())
    private let statusItem = NSStatusBar.system.statusItem(
        withLength: NSStatusItem.variableLength
    )
    private let popover = NSPopover()
    private var shownSummary: MenuBarSummary?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpPopover()
        statusItem.button?.target = self
        // `#selector` names a method that AppKit calls on a click. Such methods
        // need the `@objc` mark.
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.imagePosition = .imageLeading
        updateMenuBarItem()
        startTimer()
    }

    private func setUpPopover() {
        // A hosting controller lets AppKit show a SwiftUI view.
        let controller = NSHostingController(rootView: DropdownView(model: model))
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        // Closes when the user clicks somewhere else.
        popover.behavior = .transient
    }

    private func startTimer() {
        // `[weak self]` avoids a reference cycle, similar to std::weak_ptr.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.model.refresh()
            self?.updateMenuBarItem()
        }
        // `.common` keeps the timer running while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
    }

    private func updateMenuBarItem() {
        let summary = MenuBarSummary(state: model.state, now: model.now)
        if summary == shownSummary { return }
        shownSummary = summary

        guard let button = statusItem.button else { return }
        button.image = makeRingImage(fraction: summary.fraction, color: summary.level.nsColor)
        // Digits of equal width stop the item from shifting as numbers change.
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        button.title = " " + summary.text
        button.setAccessibilityLabel("Claude usage: \(summary.text)")
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        model.refresh()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
}
