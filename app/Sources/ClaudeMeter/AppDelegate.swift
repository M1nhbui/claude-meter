import AppKit
import MeterCore
import SwiftUI

/// Owns the menu bar item, the dropdown, the pinned window, and the timer.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = MeterModel(stateFolder: MeterModel.defaultStateFolder())
    private let settings = PinSettings(store: .standard)
    private let loginItem = LoginItem()
    private let notifier = Notifier(store: .standard)
    private let statusItem = NSStatusBar.system.statusItem(
        withLength: NSStatusItem.variableLength
    )
    private let popover = NSPopover()
    private let dropdownState = DropdownState()
    private var shownSummary: MenuBarSummary?
    private var pinnedWindow: PinnedWindowController?
    private var shortcut: GlobalShortcut?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpPinnedWindow()
        setUpPopover()
        statusItem.button?.target = self
        // `#selector` names a method that AppKit calls on a click. Such methods
        // need the `@objc` mark.
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.imagePosition = .imageLeading
        updateMenuBarItem()
        notifier.requestPermission()
        startTimer()
    }

    private func setUpPinnedWindow() {
        let pinnedWindow = PinnedWindowController(model: model, settings: settings)
        self.pinnedWindow = pinnedWindow
        settings.onChange = { pinnedWindow.applySettings() }
        // `[settings]` stores a reference to the settings in the closure.
        shortcut = GlobalShortcut { [settings] in settings.isPinned.toggle() }
    }

    private func setUpPopover() {
        // A hosting controller lets AppKit show a SwiftUI view.
        let dropdown = DropdownView(
            model: model,
            settings: settings,
            loginItem: loginItem,
            notifier: notifier,
            state: dropdownState,
            hasShortcut: shortcut?.isRegistered ?? false
        )
        let controller = NSHostingController(rootView: dropdown)
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        // Closes when the user clicks somewhere else.
        popover.behavior = .transient
    }

    private func startTimer() {
        // `[weak self]` avoids a reference cycle, similar to std::weak_ptr.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            // Stops here if this object is already gone.
            guard let self else { return }
            self.model.refresh()
            self.updateMenuBarItem()
            self.notifier.check(self.model)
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
        dropdownState.isShowingSettings = false
        // The user may have changed these in System Settings.
        loginItem.refresh()
        notifier.refreshPermission()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
}
