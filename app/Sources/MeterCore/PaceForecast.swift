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

        let secondsToLimit = secondsToLimit(for: window, elapsed: elapsed)
        if secondsToLimit < secondsToReset {
            return .reachesLimit(inSeconds: secondsToLimit)
        }
        return .lastsUntilReset
    }

    /// How much is left at the reset if the average pace stays the same:
    /// 100 minus the expected usage. Needs some elapsed time.
    public static func percentageToSpare(for window: LimitWindow, now: Double) -> Double {
        let elapsed = windowSeconds - (window.resetsAt - now)
        return max(0, 100 - window.usedPercentage * windowSeconds / elapsed)
    }

    /// Time until 100% at the average pace so far. Needs some usage, because it
    /// divides by the used percentage.
    static func secondsToLimit(for window: LimitWindow, elapsed: Double) -> Double {
        (100 - window.usedPercentage) * elapsed / window.usedPercentage
    }
}
