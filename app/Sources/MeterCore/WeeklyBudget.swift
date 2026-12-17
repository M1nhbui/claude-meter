import Foundation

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

    public var isWarning: Bool {
        switch self {
        case .limitReached, .runsOutEarly: return true
        case .lastDay, .lastsUntilReset: return false
        }
    }

    /// The time zone decides which day it is. Tests pass a fixed one.
    public func text(timeZone: TimeZone = .current) -> String {
        switch self {
        case .limitReached:
            return "Weekly limit reached"
        case .lastDay(let percentageLeft):
            return "\(percentageLeft)% left until the reset"
        case .lastsUntilReset(let daily):
            return "Use \(formatDaily(daily)) a day to last until the reset"
        case .runsOutEarly(let time, let daily):
            let day = formatWeekday(time, timeZone: timeZone)
            return "On pace to run out \(day). Use \(formatDaily(daily)) a day to last."
        }
    }

    private func formatDaily(_ percentage: Double) -> String {
        // "About 0%" would not be useful.
        if percentage < 1 { return "less than 1%" }
        return "about \(Int(percentage.rounded()))%"
    }

    private func formatWeekday(_ timestamp: Double, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        // English, like the rest of the text.
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeZone = timeZone
        formatter.dateFormat = "EEEE" // The full name of the day.
        return formatter.string(from: Date(timeIntervalSince1970: timestamp))
    }
}
