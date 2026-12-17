import AppKit

// Starts the app. `delegate` receives app events such as "finished launching".
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// No Dock icon and no app menu.
app.setActivationPolicy(.accessory)
app.run()
