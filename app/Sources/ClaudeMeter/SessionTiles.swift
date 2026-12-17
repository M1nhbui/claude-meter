import MeterCore
import SwiftUI

/// An amber tile for a session that waits for the user.
struct NeedsYouTile: View {
    let session: Session
    let now: Double

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.bubble").accessibilityHidden(true)
            HStack(spacing: 0) {
                Text(session.project).truncationMode(.middle)
                // Only the name gets shorter, not these words.
                Text(" needs you").layoutPriority(1)
            }
            .fontWeight(.semibold)
            Spacer(minLength: 8)
            Text(session.timeText(now: now))
                .font(.system(size: 12))
                .layoutPriority(1)
        }
        .font(.system(size: 13))
        .lineLimit(1)
        .foregroundStyle(Color.needsYouText)
        .tile(background: .needsYouBackground)
    }
}

/// The other sessions, two in each row.
struct SessionTiles: View {
    private static let tilesBeforeScrolling = 6
    private static let scrollHeight: CGFloat = 200

    let sessions: [Session]
    let now: Double

    var body: some View {
        if sessions.count > Self.tilesBeforeScrolling {
            ScrollView { rows }.frame(height: Self.scrollHeight)
        } else if !sessions.isEmpty {
            rows
        }
    }

    private var rows: some View {
        VStack(spacing: DropdownView.spacing) {
            // 0, 2, 4, and so on: the first session of each row.
            ForEach(Array(stride(from: 0, to: sessions.count, by: 2)), id: \.self) { index in
                if index + 1 < sessions.count {
                    HStack(spacing: DropdownView.spacing) {
                        SessionTile(session: sessions[index], now: now, isWide: false)
                        SessionTile(session: sessions[index + 1], now: now, isWide: false)
                    }
                } else {
                    SessionTile(session: sessions[index], now: now, isWide: true)
                }
            }
        }
    }
}

private struct SessionTile: View {
    let session: Session
    let now: Double
    let isWide: Bool

    var body: some View {
        // A wide tile has the status on the right, a half tile has it below.
        Group {
            if isWide {
                HStack(spacing: 8) {
                    name
                    Spacer(minLength: 8)
                    status.layoutPriority(1)
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    name
                    status
                }
            }
        }
        .lineLimit(1)
        .tile()
    }

    private var name: some View {
        HStack(spacing: 8) {
            SessionIcon(session: session, now: now).foregroundStyle(.secondary)
            Text(session.project)
                .font(.system(size: 13, weight: .semibold))
                .truncationMode(.middle)
        }
    }

    private var status: some View {
        Text("\(session.statusText(now: now)), \(session.timeText(now: now))")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
    }
}

/// A small icon for each status, so that it does not depend on color.
struct SessionIcon: View {
    let session: Session
    let now: Double

    var body: some View {
        Group {
            if session.status == .working && !session.isInactive(now: now) {
                // An open circle, with a quarter missing at the top right.
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(width: 10, height: 10)
            } else {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
            }
        }
        .frame(width: 14, height: 14)
        // The status is also written in words.
        .accessibilityHidden(true)
    }

    private var symbol: String {
        switch session.status {
        case .needsYou: return "exclamationmark.bubble"
        case .done: return "checkmark"
        case .stopped: return "square"
        // Only an inactive session gets here.
        case .working: return "minus"
        }
    }
}
