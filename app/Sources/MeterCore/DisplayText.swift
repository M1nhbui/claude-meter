/// Text and color decisions, kept apart from the views so they can be tested.

public enum UsageLevel: Equatable {
    case normal, warning, critical

    public init(percentage: Int) {
        if percentage >= 90 {
            self = .critical
        } else if percentage >= 70 {
            self = .warning
        } else {
            self = .normal
        }
    }
}

/// Formats a duration as "2d 3h", "1h 48m", "12m", or "45s".
/// With `showSeconds`, durations under a day also show seconds.
public func formatDuration(_ duration: Double, showSeconds: Bool = false) -> String {
    let total = max(0, Int(duration))
    let days = total / 86_400
    let hours = total % 86_400 / 3_600
    let minutes = total % 3_600 / 60
    let seconds = total % 60

    if days > 0 { return "\(days)d \(hours)h" }
    if hours > 0 {
        return showSeconds ? "\(hours)h \(minutes)m \(seconds)s" : "\(hours)h \(minutes)m"
    }
    if minutes > 0 {
        return showSeconds ? "\(minutes)m \(seconds)s" : "\(minutes)m"
    }
    return "\(seconds)s"
}

/// What the menu bar item shows.
public struct MenuBarSummary: Equatable {
    public let text: String
    /// How full the ring is, from 0 to 1.
    public let fraction: Double
    /// Ring color. nil means gray.
    public let level: UsageLevel?

    public init(text: String, fraction: Double, level: UsageLevel?) {
        self.text = text
        self.fraction = fraction
        self.level = level
    }

    public init(state: LimitsState, now: Double) {
        guard case .loaded(let limits) = state, let window = limits.fiveHour else {
            self.init(text: "No data", fraction: 0, level: nil)
            return
        }
        if window.hasReset(now: now) {
            self.init(text: "Reset", fraction: 0, level: nil)
            return
        }
        let percentage = window.shownPercentage
        let countdown = formatDuration(window.resetsAt - now)
        self.init(
            text: "\(percentage)% · \(countdown)",
            fraction: min(1, window.usedPercentage / 100),
            level: window.isOld(now: now) ? nil : UsageLevel(percentage: percentage)
        )
    }
}

/// A message for missing, damaged, or old data. nil means all is well.
public func statusMessage(state: LimitsState, now: Double) -> String? {
    switch state {
    case .missing:
        return "No usage data yet. Send a prompt in Claude Code. "
            + "If this message stays, run \"make setup\" in the claude-meter folder."
    case .unreadable:
        return "The usage data could not be read. "
            + "Send a prompt in Claude Code to save it again."
    case .loaded(let limits):
        guard let lastUpdate = limits.lastUpdate else { return nil }
        let age = now - lastUpdate
        if age <= UsageLimits.oldDataSeconds { return nil }
        return "This data is \(formatDuration(age)) old. "
            + "It updates when you use Claude Code."
    }
}

/// Text for the pace forecast, or nil when there is nothing to show.
public func forecastText(_ forecast: PaceForecast?) -> String? {
    switch forecast {
    case nil:
        return nil
    case .limitReached:
        return "5-hour limit reached"
    case .reachesLimit(let seconds):
        return "At this pace, you reach the limit in \(formatDuration(seconds))"
    case .lastsUntilReset:
        return "At this pace, the limit lasts until the reset"
    }
}
