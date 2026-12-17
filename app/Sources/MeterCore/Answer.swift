import Foundation

/// The main message of the app: will the usage last?
public struct Answer: Equatable {
    public enum Icon: Equatable { case check, warning, clock }

    public let icon: Icon
    public let headline: String
    public let detail: String
    /// Decides the color. nil means gray.
    public let level: UsageLevel?

    public init(icon: Icon, headline: String, detail: String, level: UsageLevel?) {
        self.icon = icon
        self.headline = headline
        self.detail = detail
        self.level = level
    }

    /// The first case that applies wins, so the order matters.
    /// The time zone decides which day it is. Tests pass a fixed one.
    public static func make(
        state: LimitsState, now: Double, timeZone: TimeZone = .current
    ) -> Answer {
        guard case .loaded(let limits) = state, let lastUpdate = limits.lastUpdate else {
            return Answer(icon: .clock, headline: "No usage data",
                          detail: helpText(state: state), level: nil)
        }
        if now - lastUpdate > UsageLimits.oldDataSeconds {
            return Answer(icon: .clock, headline: "Data is \(formatDuration(now - lastUpdate)) old",
                          detail: "Updates when you use Claude Code", level: nil)
        }
        return limitReached(limits.sevenDay, name: "Weekly", now: now)
            // `??` uses the next value if the one before it is nil.
            ?? limitReached(limits.fiveHour, name: "5-hour", now: now)
            ?? fiveHourRunsOut(limits.fiveHour, now: now)
            ?? weekRunsOut(limits.sevenDay, now: now, timeZone: timeZone)
            ?? fiveHourLasts(limits.fiveHour, now: now)
            ?? Answer(icon: .clock, headline: "Too early to tell",
                      detail: "A forecast appears as you use Claude", level: nil)
    }

    private static func limitReached(
        _ window: LimitWindow?, name: String, now: Double
    ) -> Answer? {
        guard let window, window.usedPercentage >= 100, !window.hasReset(now: now) else {
            return nil
        }
        return Answer(icon: .warning, headline: "\(name) limit reached",
                      detail: "Resets in \(formatDuration(window.resetsAt - now))",
                      level: .critical)
    }

    private static func fiveHourRunsOut(_ window: LimitWindow?, now: Double) -> Answer? {
        guard let window,
              case .reachesLimit(let seconds) = PaceForecast.make(for: window, now: now)
        else { return nil }
        let secondsWithout = window.resetsAt - now - seconds
        return Answer(icon: .warning, headline: "Runs out in \(formatDuration(seconds))",
                      detail: "\(formatDuration(secondsWithout)) before the reset",
                      level: warningLevel(window))
    }

    private static func weekRunsOut(
        _ window: LimitWindow?, now: Double, timeZone: TimeZone
    ) -> Answer? {
        guard let window,
              case .runsOutEarly(let time, let daily) = WeeklyBudget.make(for: window, now: now)
        else { return nil }
        let amount = daily < 1 ? "less than 1%" : "about \(Int(daily.rounded()))%"
        return Answer(icon: .warning,
                      headline: "Week runs out \(formatWeekday(time, timeZone: timeZone))",
                      detail: "Use \(amount) a day to last",
                      level: warningLevel(window))
    }

    private static func fiveHourLasts(_ window: LimitWindow?, now: Double) -> Answer? {
        guard let window, PaceForecast.make(for: window, now: now) == .lastsUntilReset else {
            return nil
        }
        let spare = PaceForecast.percentageToSpare(for: window, now: now)
        let amount = spare < 1 ? "Less than 1%" : "About \(Int(spare.rounded()))%"
        return Answer(icon: .check, headline: "Lasts until the reset",
                      detail: "\(amount) to spare at this pace", level: .normal)
    }

    /// A warning is never shown in the normal color.
    private static func warningLevel(_ window: LimitWindow) -> UsageLevel {
        let level = UsageLevel(percentage: window.shownPercentage)
        return level == .critical ? .critical : .warning
    }

    private static func helpText(state: LimitsState) -> String {
        if state == .unreadable {
            return "The usage data could not be read. "
                + "Send a prompt in Claude Code to save it again."
        }
        return "Send a prompt in Claude Code. "
            + "If this message stays, run \"make setup\" in the claude-meter folder."
    }
}

/// The full name of the day, in English like the rest of the text.
func formatWeekday(_ timestamp: Double, timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.timeZone = timeZone
    formatter.dateFormat = "EEEE"
    return formatter.string(from: Date(timeIntervalSince1970: timestamp))
}
