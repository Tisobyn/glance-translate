import Carbon.HIToolbox
import Foundation

/// Global hotkey via Carbon. Works without Accessibility permission.
/// There is one manager per shortcut (`shared` for translate, `screenshot` for screenshot translate).
final class HotKeyManager {
    static let shared = HotKeyManager(id: 1)
    static let screenshot = HotKeyManager(id: 2)

    var onPress: (() -> Void)?
    private let id: UInt32
    private var ref: EventHotKeyRef?
    private(set) var current: Shortcut?

    private static var managers: [UInt32: HotKeyManager] = [:]
    private static var handlerInstalled = false

    private init(id: UInt32) {
        self.id = id
        Self.managers[id] = self
    }

    func register(_ shortcut: Shortcut) {
        unregister()
        current = shortcut

        if !Self.handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                     eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hotKeyID = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
                DispatchQueue.main.async { HotKeyManager.managers[hotKeyID.id]?.onPress?() }
                return noErr
            }, 1, &spec, nil, nil)
            Self.handlerInstalled = true
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x5354_524E), id: id) // "STRN"
        RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, hotKeyID,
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
