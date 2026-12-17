import MeterCore
import SwiftUI

/// Content of the pinned window. The size is fixed, so the window never jumps.
struct PinnedView: View {
    static let size = CGSize(width: 250, height: 92)

    let model: MeterModel
    let settings: PinSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PinnedLimitRow(title: "5h", window: limits?.fiveHour, now: model.now)
            PinnedLimitRow(title: "7d", window: limits?.sevenDay, now: model.now)
            PinnedSessionRow(
                session: mostUrgentSession(model.sessions, now: model.now),
                now: model.now
            )
        }
        .font(.system(size: 12))
        .monospacedDigit()
        .lineLimit(1)
        // Keeps the white text readable over light windows.
        .shadow(color: .black.opacity(0.8), radius: 1.5)
        .padding(.horizontal, 12)
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(white: 0.12))
                // With "Fade text too", the whole window fades instead.
                .opacity(settings.fadesText ? 1 : settings.opacity)
        }
    }

    private var limits: UsageLimits? {
        if case .loaded(let limits) = model.state { return limits }
        return nil
    }
}

private struct PinnedLimitRow: View {
    let title: String
    let window: LimitWindow?
    let now: Double

    var body: some View {
        HStack(spacing: 8) {
            Text(title).fontWeight(.medium)
            if let window, !window.hasReset(now: now) {
                currentLimit(window)
            } else {
                Text(window == nil ? "No data yet" : "Reset, waiting for new data")
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
    }

    private func currentLimit(_ window: LimitWindow) -> some View {
        let isOld = window.isOld(now: now)
        let level = isOld ? nil : UsageLevel(percentage: window.shownPercentage)
        return HStack(spacing: 8) {
            UsageBar(fraction: window.usedPercentage / 100, color: Color(nsColor: level.nsColor))
            Text("\(window.shownPercentage)%")
                .fontWeight(.semibold)
                .frame(width: 38, alignment: .trailing)
            Text(formatDuration(window.resetsAt - now))
                .frame(width: 56, alignment: .trailing)
        }
        .opacity(isOld ? 0.5 : 1)
    }
}

private struct PinnedSessionRow: View {
    let session: Session?
    let now: Double

    var body: some View {
        HStack(spacing: 6) {
            if let session {
                Circle().fill(session.status.color).frame(width: 7, height: 7)
                Text(session.status.label).fontWeight(.medium)
                Text(session.project).truncationMode(.middle)
                Spacer(minLength: 4)
                Text(session.timeText(now: now))
                    // The project name gets shorter first, not the time.
                    .layoutPriority(1)
            } else {
                Text("No active sessions").foregroundStyle(.secondary)
            }
        }
    }
}
