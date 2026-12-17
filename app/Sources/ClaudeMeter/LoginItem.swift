import Foundation
import Observation
import ServiceManagement

/// The "Launch at login" setting. macOS stores it, not this app.
@Observable
final class LoginItem {
    private(set) var isEnabled = false
    /// Explains a problem or a needed step. nil means there is nothing to say.
    private(set) var message: String?

    /// Only the installed copy may start at login, because the copy in the
    /// build folder is replaced by every build.
    let isInstalled = Bundle.main.bundlePath.hasPrefix("/Applications/")

    init() { refresh() }

    func refresh() {
        let status = SMAppService.mainApp.status
        isEnabled = status == .enabled || status == .requiresApproval
        if !isInstalled {
            message = "Run \"make install\" to use this."
        } else if status == .requiresApproval {
            message = "Allow Claude Meter in System Settings > General > Login Items."
        } else {
            message = nil
        }
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refresh()
        } catch {
            refresh()
            message = "Could not change this: \(error.localizedDescription)"
        }
    }
}
