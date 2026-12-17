/// Estimates if the 5-hour limit is reached before it resets.
public enum PaceForecast: Equatable {
    case limitReached
    case reachesLimit(inSeconds: Double)
    case lastsUntilReset

    static let windowSeconds: Double = 5 * 60 * 60
    static let minimumElapsedSeconds: Double = 10 * 60
    static let minimumUsedPercentage: Double = 3

    /// Returns nil when there is nothing reliable to say.
    public static func make(for window: LimitWindow, now: Double) -> PaceForecast? {
        if window.hasReset(now: now) || window.isOld(now: now) { return nil }
        if window.usedPercentage >= 100 { return .limitReached }

        let secondsToReset = window.resetsAt - now
        let elapsed = windowSeconds - secondsToReset
        // Early in a window the estimate jumps around too much.
        if elapsed < minimumElapsedSeconds { return nil }
        if window.usedPercentage < minimumUsedPercentage { return nil }

        let remainingPercentage = 100 - window.usedPercentage
        let secondsToLimit = remainingPercentage * elapsed / window.usedPercentage
        if secondsToLimit < secondsToReset {
            return .reachesLimit(inSeconds: secondsToLimit)
        }
        return .lastsUntilReset
    }
}
