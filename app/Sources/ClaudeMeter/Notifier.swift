import Foundation
import MeterCore
import Observation
import UserNotifications

/// Sends alerts as macOS notifications.
@Observable
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    /// True if the user has turned notifications off for this app.
    private(set) var isBlocked = false

    @ObservationIgnored private var engine: AlertEngine
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    private static let storeKey = "sentAlerts"

    init(store: UserDefaults) {
        self.store = store
        let sent = store.dictionary(forKey: Notifier.storeKey) as? [String: Double]
        engine = AlertEngine(sentForReset: sent ?? [:])
        super.init()
        center.delegate = self
    }

    /// macOS asks the user only the first time.
    func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] _, _ in
            self?.refreshPermission()
        }
    }

    func refreshPermission() {
        center.getNotificationSettings { [weak self] settings in
            let isBlocked = settings.authorizationStatus == .denied
            // This runs on a background thread. Views need the main thread.
            DispatchQueue.main.async { self?.isBlocked = isBlocked }
        }
    }

    func check(_ model: MeterModel) {
        var limits: UsageLimits?
        if case .loaded(let loaded) = model.state { limits = loaded }

        let sentBefore = engine.sentForReset
        let alerts = engine.check(limits: limits, sessions: model.sessions, now: model.now)
        if engine.sentForReset != sentBefore {
            store.set(engine.sentForReset, forKey: Notifier.storeKey)
        }
        alerts.forEach(send)
    }

    private func send(_ alert: MeterCore.Alert) {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default
        // No trigger means "show it now".
        center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: nil))
    }

    /// Shows notifications even while the dropdown is open.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
