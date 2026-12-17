/// Advice for spreading the weekly limit over the days that are left.
public enum WeeklyBudget: Equatable {
    case limitReached
    case lastDay(percentageLeft: Int)
    case lastsUntilReset(dailyPercentage: Double)
    case runsOutEarly(at: Double, dailyPercentage: Double)

    static let daySeconds: Double = 24 * 60 * 60
    static let windowSeconds: Double = 7 * daySeconds
    static let minimumElapsedSeconds: Double = daySeconds
    /// Weekly usage changes slowly, so older data is still useful here.
    static let hiddenDataSeconds: Double = daySeconds

    /// Returns nil when there is nothing reliable to say.
    public static func make(for window: LimitWindow, now: Double) -> WeeklyBudget? {
        if window.hasReset(now: now) { return nil }
        if now - window.updatedAt > hiddenDataSeconds { return nil }
        if window.usedPercentage >= 100 { return .limitReached }

        let secondsToReset = window.resetsAt - now
        let elapsed = windowSeconds - secondsToReset
        if elapsed < minimumElapsedSeconds { return nil }
        if window.usedPercentage < PaceForecast.minimumUsedPercentage { return nil }

        if secondsToReset < daySeconds {
            return .lastDay(percentageLeft: 100 - window.shownPercentage)
        }
        let daysLeft = secondsToReset / daySeconds
        let dailyPercentage = (100 - window.usedPercentage) / daysLeft
        let secondsToLimit = PaceForecast.secondsToLimit(for: window, elapsed: elapsed)
        if secondsToLimit < secondsToReset {
            return .runsOutEarly(at: now + secondsToLimit, dailyPercentage: dailyPercentage)
        }
        return .lastsUntilReset(dailyPercentage: dailyPercentage)
    }

    /// A short line for the weekly tile, or nil if there is no budget to give.
    public var tileText: String? {
        switch self {
        case .limitReached:
            return nil
        case .lastDay(let percentageLeft):
            return "\(percentageLeft)% left"
        case .lastsUntilReset(let daily), .runsOutEarly(_, let daily):
            let amount = daily < 1 ? "under 1%" : "\(Int(daily.rounded()))%"
            return "Use \(amount) a day"
        }
    }
}
