import Carbon.HIToolbox

/// Control + Option + C, in any app.
/// This uses an old C interface called Carbon, because it is the one that does
/// not need the Accessibility permission.
final class GlobalShortcut {
    private let action: () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// False if the system refused the shortcut.
    private(set) var isRegistered = false

    init(action: @escaping () -> Void) {
        self.action = action
        register()
    }

    private func register() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        // A C callback cannot capture variables. So, as with a `void *` in C++,
        // pass a pointer to this object and turn it back inside the callback.
        let pointerToSelf = Unmanaged.passUnretained(self).toOpaque()
        let handlerResult = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                Unmanaged<GlobalShortcut>.fromOpaque(userData)
                    .takeUnretainedValue().action()
                return noErr
            },
            1, &eventType, pointerToSelf, &handler
        )
        // The signature is any four letters that identify this app ("CMtr").
        let identifier = EventHotKeyID(signature: 0x434D_7472, id: 1)
        let hotKeyResult = RegisterEventHotKey(
            UInt32(kVK_ANSI_C),
            UInt32(controlKey | optionKey),
            identifier,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        isRegistered = handlerResult == noErr && hotKeyResult == noErr
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }
}
