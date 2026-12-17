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
public func formatDuration(_ duration: Double) -> String {
    let total = max(0, Int(duration))
    let days = total / 86_400
    let hours = total % 86_400 / 3_600
    let minutes = total % 3_600 / 60
    let seconds = total % 60

    if days > 0 { return "\(days)d \(hours)h" }
    if hours > 0 { return "\(hours)h \(minutes)m" }
    if minutes > 0 { return "\(minutes)m" }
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
