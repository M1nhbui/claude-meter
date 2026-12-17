import AppKit
import MeterCore
import SwiftUI

/// The panel that opens from the menu bar item.
struct DropdownView: View {
    let model: MeterModel
    let settings: PinSettings
    let loginItem: LoginItem
    let notifier: Notifier
    let hasShortcut: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let message = statusMessage(state: model.state, now: model.now) {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    // Lets long text wrap instead of being cut off.
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .loaded(let limits) = model.state {
                LimitRow(title: "5-hour limit", window: limits.fiveHour, now: model.now)
                ForecastRow(window: limits.fiveHour, now: model.now)
                LimitRow(title: "Weekly limit", window: limits.sevenDay, now: model.now)
                BudgetRow(window: limits.sevenDay, now: model.now)
            }
            Divider()
            SessionList(
                sessions: sessionsByUrgency(model.sessions, now: model.now),
                now: model.now
            )
            Divider()
            PinControls(settings: settings, loginItem: loginItem, hasShortcut: hasShortcut)
            if notifier.isBlocked {
                Text("Alerts are off. Allow them in System Settings > Notifications.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 290)
    }

    private var footer: some View {
        HStack {
            if case .loaded(let limits) = model.state, let lastUpdate = limits.lastUpdate {
                Text("Updated \(formatDuration(model.now - lastUpdate)) ago")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
        }
    }
}

/// One limit: title, percentage, bar, reset time, and countdown.
struct LimitRow: View {
    let title: String
    let window: LimitWindow?
    let now: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let window, !window.hasReset(now: now) {
                currentLimit(window)
            } else {
                Text(title).fontWeight(.medium)
                Text(window == nil ? "No data yet" : "Reset, waiting for new data")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // `@ViewBuilder` lets a function return several views, like `body` does.
    @ViewBuilder
    private func currentLimit(_ window: LimitWindow) -> some View {
        let isOld = window.isOld(now: now)
        let level = isOld ? nil : UsageLevel(percentage: window.shownPercentage)
        Group {
            HStack {
                Text(title).fontWeight(.medium)
                Spacer()
                Text("\(window.shownPercentage)%").fontWeight(.semibold)
            }
            UsageBar(fraction: window.usedPercentage / 100, color: Color(nsColor: level.nsColor))
            HStack {
                Text("Resets \(formatResetTime(window.resetsAt))")
                Spacer()
                Text("in \(formatDuration(window.resetsAt - now, showSeconds: true))")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .opacity(isOld ? 0.5 : 1)
    }

    /// For example "Thu 2:00 PM". Follows the Mac's own time format.
    private func formatResetTime(_ timestamp: Double) -> String {
        Date(timeIntervalSince1970: timestamp)
            .formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }
}

struct UsageBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        // GeometryReader gives the available width.
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(color).frame(width: geometry.size.width * min(1, fraction))
            }
        }
        .frame(height: 6)
    }
}

struct ForecastRow: View {
    let window: LimitWindow?
    let now: Double

    var body: some View {
        // `flatMap` runs the closure only when there is a window.
        let forecast = window.flatMap { PaceForecast.make(for: $0, now: now) }
        if let text = forecastText(forecast) {
            NoteRow(text: text, isWarning: forecast != .lastsUntilReset)
        }
    }
}

struct BudgetRow: View {
    let window: LimitWindow?
    let now: Double

    var body: some View {
        if let window, let budget = WeeklyBudget.make(for: window, now: now) {
            let isOld = window.isOld(now: now)
            NoteRow(text: budget.text(), isWarning: budget.isWarning, isOld: isOld)
        }
    }
}

/// A small line of advice under a limit.
private struct NoteRow: View {
    let text: String
    let isWarning: Bool
    var isOld = false

    var body: some View {
        Label(text, systemImage: isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle")
            .font(.caption)
            // Old data keeps its icon, but is always gray.
            .foregroundStyle(isWarning && !isOld ? Color.orange : Color.secondary)
            .opacity(isOld ? 0.5 : 1)
            .fixedSize(horizontal: false, vertical: true)
    }
}
