import Carbon.HIToolbox
import Foundation

/// Global hotkey via Carbon. Works without Accessibility permission.
final class HotKeyManager {
    static let shared = HotKeyManager()
    var onPress: (() -> Void)?
    private var ref: EventHotKeyRef?
    private var handlerInstalled = false
    private(set) var current: Shortcut?

    func register(_ shortcut: Shortcut) {
        unregister()
        current = shortcut

        if !handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                     eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { HotKeyManager.shared.onPress?() }
                return noErr
            }, 1, &spec, nil, nil)
            handlerInstalled = true
        }

        let id = EventHotKeyID(signature: OSType(0x5354_524E), id: 1) // "STRN"
        RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id,
                            GetApplicationEventTarget(), 0, &ref)
    }

    /// Temporarily removes the hotkey (e.g. while recording a new one).
    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    func reRegister() {
        if let current { register(current) }
    }
}
