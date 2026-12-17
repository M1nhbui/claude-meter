import MeterCore
import SwiftUI

/// All recent sessions, the most urgent first.
struct SessionList: View {
    private static let rowHeight: CGFloat = 20
    private static let visibleRows = 6

    let sessions: [Session]
    let now: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Sessions").fontWeight(.medium)
            if sessions.isEmpty {
                Text("No recent sessions")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if sessions.count <= Self.visibleRows {
                rows
            } else {
                ScrollView { rows }
                    .frame(height: Self.rowHeight * CGFloat(Self.visibleRows))
            }
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(sessions, id: \.id) { session in
                SessionRow(session: session, now: now).frame(height: Self.rowHeight)
            }
        }
    }
}

private struct SessionRow: View {
    let session: Session
    let now: Double

    var body: some View {
        let isInactive = session.isInactive(now: now)
        HStack(spacing: 6) {
            Circle()
                .fill(isInactive ? Color.gray : session.status.color)
                .frame(width: 7, height: 7)
            Text(session.project).truncationMode(.middle)
            Spacer(minLength: 8)
            Text("\(session.statusText(now: now)), \(session.timeText(now: now))")
                .foregroundStyle(.secondary)
                // The project name gets shorter first, not the status.
                .layoutPriority(1)
        }
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .opacity(isInactive ? 0.6 : 1)
    }
}
