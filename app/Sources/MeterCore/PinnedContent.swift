/// Decides what the pinned window shows, apart from the view so it can be tested.

/// The sessions that deserve attention, in the order of the dropdown.
public struct PinnedSessions: Equatable {
    static let maximumRows = 3

    public let shown: [Session]
    /// How many more there are, for the "2 more" row.
    public let hiddenCount: Int

    public init(sessions: [Session], now: Double) {
        let relevant = sessionsByUrgency(sessions, now: now).filter { $0.needsAttention(now: now) }
        shown = Array(relevant.prefix(PinnedSessions.maximumRows))
        hiddenCount = relevant.count - shown.count
    }
}

/// The two texts in the limits row.
public struct PinnedLimits: Equatable {
    public let fiveHour: String
    /// nil when there is no data at all, because one message is enough.
    public let sevenDay: String?

    public init(state: LimitsState, now: Double) {
        guard case .loaded(let limits) = state,
              limits.fiveHour != nil || limits.sevenDay != nil else {
            fiveHour = "No data yet"
            sevenDay = nil
            return
        }
        var fiveHourText = "5h " + PinnedLimits.usage(limits.fiveHour, now: now)
        if let window = limits.fiveHour, !window.hasReset(now: now) {
            fiveHourText += ", \(formatDuration(window.resetsAt - now))"
        }
        fiveHour = fiveHourText
        sevenDay = "7d " + PinnedLimits.usage(limits.sevenDay, now: now)
    }

    private static func usage(_ window: LimitWindow?, now: Double) -> String {
        guard let window else { return "No data yet" }
        return window.hasReset(now: now) ? "Reset" : "\(window.shownPercentage)%"
    }
}
