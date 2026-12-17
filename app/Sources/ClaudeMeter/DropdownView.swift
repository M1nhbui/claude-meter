import AppKit
import MeterCore
import Observation
import SwiftUI

/// What the dropdown remembers while it is open.
/// SwiftUI's own `@State` would be usual here, but it needs the full Xcode.
@Observable
final class DropdownState {
    var isShowingSettings = false
}

/// The panel that opens from the menu bar item, made of tiles.
struct DropdownView: View {
    static let spacing: CGFloat = 8

    let model: MeterModel
    let settings: PinSettings
    let loginItem: LoginItem
    let notifier: Notifier
    let state: DropdownState
    let hasShortcut: Bool

    var body: some View {
        let sessions = sessionsByUrgency(model.sessions, now: model.now)
        let waiting = sessions.filter { $0.status == .needsYou }
        let others = sessions.filter { $0.status != .needsYou }

        VStack(spacing: Self.spacing) {
            ForEach(waiting, id: \.id) { NeedsYouTile(session: $0, now: model.now) }
            AnswerTile(answer: Answer.make(state: model.state, now: model.now))
            if case .loaded(let limits) = model.state {
                LimitTiles(limits: limits, now: model.now)
            }
            if sessions.isEmpty {
                NoteText("No recent sessions")
            } else {
                SessionTiles(sessions: others, now: model.now)
            }
            if state.isShowingSettings {
                SettingsTile(settings: settings, loginItem: loginItem, hasShortcut: hasShortcut)
            }
            if notifier.isBlocked {
                NoteText("Alerts are off. Allow them in System Settings > Notifications.")
            }
            footer
        }
        .monospacedDigit()
        .padding(10)
        .frame(width: 320)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if case .loaded(let limits) = model.state, let lastUpdate = limits.lastUpdate {
                Text("Updated \(formatDuration(model.now - lastUpdate)) ago")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            FooterButton(symbol: "pin", label: "Pin to screen", isOn: settings.isPinned) {
                settings.isPinned.toggle()
            }
            FooterButton(
                symbol: "slider.horizontal.3", label: "Settings",
                isOn: state.isShowingSettings
            ) {
                state.isShowingSettings.toggle()
            }
        }
        .padding(.leading, 5)
    }
}

/// A small line of text between the tiles.
private struct NoteText: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            // Lets long text wrap instead of being cut off.
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 5)
    }
}

/// A footer button. It is filled while its setting is on.
private struct FooterButton: View {
    let symbol: String
    let label: String
    let isOn: Bool
    let action: () -> Void

    // `@Environment` reads a value from the surrounding views.
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isOn ? onColor : Color.primary)
                .frame(width: 30, height: 26)
                .background(
                    isOn ? Color.normalLevel : Color.tile,
                    in: RoundedRectangle(cornerRadius: 7)
                )
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
    }

    /// The normal color is dark in light mode, and light in dark mode.
    private var onColor: Color { colorScheme == .dark ? .black : .white }
}
