import AppKit
import ServiceManagement

// Used by "make uninstall": undo "Launch at login", then exit.
if CommandLine.arguments.contains("--remove-login-item") {
    // Fails if it was never turned on, which is fine.
    try? SMAppService.mainApp.unregister()
    exit(0)
}

// Starts the app. `delegate` receives app events such as "finished launching".
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// No Dock icon and no app menu.
app.setActivationPolicy(.accessory)
app.run()
