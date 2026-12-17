import MeterCore
import SwiftUI

/// Content of the pinned window: sessions first, limits last.
struct PinnedView: View {
    static let width: CGFloat = 240

    let model: MeterModel
    let settings: PinSettings
    /// Called with the new height when the number of rows changes.
    let onHeightChange: (CGFloat) -> Void

    var body: some View {
        rows
            .padding(7)
            .frame(width: Self.width)
            // Uses the height the rows need, even while the window is smaller.
            .fixedSize(horizontal: false, vertical: true)
            .background { PinnedBackground(settings: settings) }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                onHeightChange(height)
            }
            // Stays at the top until the window has the new height.
            .frame(maxHeight: .infinity, alignment: .top)
    }

    private var rows: some View {
        let sessions = PinnedSessions(sessions: model.sessions, now: model.now)
        return VStack(spacing: 0) {
            ForEach(sessions.shown, id: \.id) { PinnedSessionRow(session: $0, now: model.now) }
            if sessions.hiddenCount > 0 {
                Text("\(sessions.hiddenCount) more")
                    .font(.system(size: 11))
                    // In line with the names above.
                    .padding(.leading, 22)
                    .pinnedRow(height: 20)
            }
            if sessions.shown.isEmpty {
                Text("No active sessions").pinnedRow()
            }
            Rectangle()
                .fill(.white.opacity(0.25))
                .frame(height: 1)
                .padding(.vertical, 3)
            PinnedLimitsRow(state: model.state, now: model.now)
        }
        .font(.system(size: 12))
        .monospacedDigit()
        .lineLimit(1)
        .foregroundStyle(.white)
    }
}

extension View {
    /// The shared shape of a row. The shadow keeps white text readable over
    /// light windows. The amber row has dark text and needs none.
    fileprivate func pinnedRow(height: CGFloat = 27, hasShadow: Bool = true) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .frame(height: height)
            .shadow(color: .black.opacity(hasShadow ? 0.8 : 0), radius: 1.5)
            .accessibilityElement(children: .combine)
    }
}

private struct PinnedSessionRow: View {
    let session: Session
    let now: Double

    var body: some View {
        let needsYou = session.status == .needsYou
        HStack(spacing: 8) {
            SessionIcon(session: session, now: now)
            Text(session.project)
                .font(.system(size: 13, weight: .semibold))
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Text(needsYou ? "Needs you" : statusAndTime)
                // The project name gets shorter first, not the status.
                .layoutPriority(1)
        }
        .foregroundStyle(needsYou ? Color.needsYouText : .white)
        .pinnedRow(hasShadow: !needsYou)
        .background(
            needsYou ? Color.needsYouBackground : .clear,
            in: RoundedRectangle(cornerRadius: 7)
        )
    }

    private var statusAndTime: String {
        "\(session.statusText(now: now)), \(session.timeText(now: now))"
    }
}

private struct PinnedLimitsRow: View {
    let state: LimitsState
    let now: Double

    var body: some View {
        let answer = Answer.make(state: state, now: now)
        let limits = PinnedLimits(state: state, now: now)
        HStack(spacing: 8) {
            Image(systemName: answer.icon.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(answer.level.pinnedColor)
                .frame(width: 14, height: 14)
                // VoiceOver reads the answer instead of the icon's name.
                .accessibilityLabel(answer.headline)
            Text(limits.fiveHour)
            Spacer(minLength: 4)
            if let sevenDay = limits.sevenDay { Text(sevenDay) }
        }
        .fontWeight(.medium)
        .pinnedRow()
    }
}

/// The see-through gray, with a thin outline and an optional blur behind it.
private struct PinnedBackground: View {
    let settings: PinSettings

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        ZStack {
            if settings.blursBackground && !settings.fadesText { BackgroundBlur(cornerRadius: 12) }
            shape
                .fill(Color(white: 0.12))
                // With "Fade text too", the whole window fades instead.
                .opacity(settings.fadesText ? 1 : settings.opacity)
            shape.strokeBorder(.white.opacity(0.2), lineWidth: 1)
        }
    }
}
