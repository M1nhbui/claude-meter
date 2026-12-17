import MeterCore
import SwiftUI

/// The pinned window and login controls in the dropdown.
struct PinControls: View {
    let settings: PinSettings
    let loginItem: LoginItem
    let hasShortcut: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Toggle("Pin to screen", isOn: binding(\.isPinned))
                Spacer()
                // Control + Option + C
                if hasShortcut { Text("⌃⌥C").foregroundStyle(.secondary) }
            }
            HStack {
                Text("Opacity")
                Slider(value: binding(\.opacity), in: PinSettings.opacityRange)
                    .accessibilityLabel("Opacity")
                Text("\(Int((settings.opacity * 100).rounded()))%")
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
            Toggle("Fade text too", isOn: binding(\.fadesText))
            Toggle("Click-through", isOn: binding(\.isClickThrough))
            Toggle("Launch at login", isOn: Binding(
                get: { loginItem.isEnabled },
                set: { loginItem.setEnabled($0) }
            ))
            .disabled(!loginItem.isInstalled)
            if let message = loginItem.message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.checkbox)
    }

    /// A binding lets a control read and change a value. `\.isPinned` is a key
    /// path, similar to a pointer to member in C++.
    private func binding<Value>(
        _ keyPath: ReferenceWritableKeyPath<PinSettings, Value>
    ) -> Binding<Value> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { settings[keyPath: keyPath] = $0 }
        )
    }
}
