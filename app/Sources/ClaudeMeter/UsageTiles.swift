import MeterCore
import SwiftUI

extension View {
    /// Puts a view on a rounded tile that fills the available width.
    func tile(background: Color = .tile) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
            .background(background, in: RoundedRectangle(cornerRadius: 12))
            // VoiceOver reads a tile as one item.
            .accessibilityElement(children: .combine)
    }
}

/// The main message: an icon, a headline, and one detail.
struct AnswerTile: View {
    let answer: Answer

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: answer.icon.symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(width: 22, height: 22)
                // The headline already says it.
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(answer.headline)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(answer.level == .critical ? Color.criticalText : .primary)
                Text(answer.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .tile()
    }

    private var iconColor: Color {
        switch answer.level {
        case nil: return .secondary
        case .critical: return .criticalText
        default: return Color(nsColor: answer.level.nsColor)
        }
    }
}

extension Answer.Icon {
    var symbol: String {
        switch self {
        case .check: return "checkmark.circle"
        case .warning: return "exclamationmark.triangle"
        case .clock: return "clock"
        }
    }
}

/// The 5-hour and weekly limits, side by side.
struct LimitTiles: View {
    let limits: UsageLimits
    let now: Double

    var body: some View {
        HStack(spacing: DropdownView.spacing) {
            LimitTile(title: "5-hour", window: limits.fiveHour, note: resetTime, now: now)
            LimitTile(title: "Weekly", window: limits.sevenDay, note: weeklyBudget, now: now)
        }
        // Both tiles get the height of the taller one.
        .fixedSize(horizontal: false, vertical: true)
    }

    /// For example "at 04:13". Follows the Mac's own time format.
    private var resetTime: String? {
        guard let window = limits.fiveHour else { return nil }
        let date = Date(timeIntervalSince1970: window.resetsAt)
        return "at \(date.formatted(date: .omitted, time: .shortened))"
    }

    private var weeklyBudget: String? {
        guard let window = limits.sevenDay else { return nil }
        return WeeklyBudget.make(for: window, now: now)?.tileText
    }
}

private struct LimitTile: View {
    let title: String
    let window: LimitWindow?
    let note: String?
    let now: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).foregroundStyle(.secondary)
            if let window, !window.hasReset(now: now) {
                currentLimit(window)
            } else {
                Text(window == nil ? "No data yet" : "Reset, waiting for new data")
            }
            // Keeps the text at the top if the other tile is taller.
            Spacer(minLength: 0)
        }
        .font(.system(size: 12))
        .tile()
    }

    // `@ViewBuilder` lets a function return several views, like `body` does.
    @ViewBuilder
    private func currentLimit(_ window: LimitWindow) -> some View {
        let level = window.isOld(now: now)
            ? nil : UsageLevel(percentage: window.shownPercentage)
        Text("\(window.shownPercentage)%")
            .font(.system(size: 31, weight: .bold))
        UsageBar(fraction: window.usedPercentage / 100, color: Color(nsColor: level.nsColor))
            .padding(.bottom, 5)
            .accessibilityHidden(true)
        Text("Resets in \(formatDuration(window.resetsAt - now))")
        if let note {
            Text(note).foregroundStyle(.secondary)
        }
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
