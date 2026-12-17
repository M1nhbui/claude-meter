/// One macOS notification.
public struct Alert: Equatable {
    /// A new alert replaces an older one with the same id.
    public let id: String
    public let title: String
    public let body: String
}

/// Decides when to alert. It compares each reading with what came before, so
/// the same news is not reported twice.
public struct AlertEngine {
    static let thresholds = [95, 80]
    static let longTurnSeconds: Double = 2 * 60
    /// Small differences in the reset time do not count as a new window.
    static let sameWindowSeconds: Double = 60

    /// Reset time of the window in which each limit alert was last sent. The
    /// app saves this, so a restart does not repeat an alert.
    public private(set) var sentForReset: [String: Double]

    /// nil until the first check. Sessions from before the app started are old
    /// news, so the first check only remembers them.
    private var previousSessions: [String: Session]?

    public init(sentForReset: [String: Double]) {
        self.sentForReset = sentForReset
    }

    // `mutating` means the function changes the struct, like a non-const
    // member function in C++.
    public mutating func check(
        limits: UsageLimits?, sessions: [Session], now: Double
    ) -> [Alert] {
        var alerts: [Alert] = []
        if let window = limits?.fiveHour {
            alerts += checkUsage(window, key: "five_hour", name: "5-hour", now: now)
            alerts += checkPace(window, now: now)
        }
        if let window = limits?.sevenDay {
            alerts += checkUsage(window, key: "seven_day", name: "Weekly", now: now)
        }
        alerts += checkSessions(sessions, now: now)
        return alerts
    }

    private mutating func checkUsage(
        _ window: LimitWindow, key: String, name: String, now: Double
    ) -> [Alert] {
        if window.hasReset(now: now) || window.isOld(now: now) { return [] }
        let reached = AlertEngine.thresholds.filter { window.shownPercentage >= $0 }
        // After a jump past both, send only the higher one and mark both.
        let unsent = reached.filter { markSent("\(key)-\($0)", window) }
        guard let highest = reached.first, unsent.contains(highest) else { return [] }
        return [Alert(
            id: "\(key)-usage",
            title: "\(name) limit at \(window.shownPercentage)%",
            body: "Resets in \(formatDuration(window.resetsAt - now))."
        )]
    }

    private mutating func checkPace(_ window: LimitWindow, now: Double) -> [Alert] {
        let forecast = PaceForecast.make(for: window, now: now)
        guard case .reachesLimit(let seconds) = forecast,
              markSent("five_hour-pace", window)
        else { return [] }
        return [Alert(
            id: "five_hour-pace",
            title: "5-hour limit may run out early",
            body: "At this pace, you reach it in \(formatDuration(seconds)). "
                + "It resets in \(formatDuration(window.resetsAt - now))."
        )]
    }

    /// Returns true the first time it is called for a key in each window.
    private mutating func markSent(_ key: String, _ window: LimitWindow) -> Bool {
        if let sent = sentForReset[key],
           window.resetsAt <= sent + AlertEngine.sameWindowSeconds {
            return false
        }
        sentForReset[key] = window.resetsAt
        return true
    }

    private mutating func checkSessions(_ sessions: [Session], now: Double) -> [Alert] {
        let previous = previousSessions
        previousSessions = Dictionary(
            sessions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
        )
        guard let previous else { return [] }
        return sessions.compactMap { session in
            sessionAlert(session, previous: previous[session.id])
        }
    }

    private func sessionAlert(_ session: Session, previous: Session?) -> Alert? {
        let isSameTurn = previous?.turnStartedAt == session.turnStartedAt
        if isSameTurn && previous?.status == session.status { return nil }

        switch session.status {
        case .needsYou:
            return Alert(
                id: "session-\(session.id)",
                title: "Claude needs you",
                body: "\(session.project) is waiting for your permission."
            )
        case .done:
            let duration = session.lastEventAt - session.turnStartedAt
            if duration <= AlertEngine.longTurnSeconds { return nil }
            return Alert(
                id: "session-\(session.id)",
                title: "Claude is done",
                body: "\(session.project) finished after \(formatDuration(duration))."
            )
        case .working, .stopped:
            return nil
        }
    }
}
