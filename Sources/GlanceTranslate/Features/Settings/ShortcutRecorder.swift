import AppKit
import Carbon.HIToolbox
import ComposableArchitecture
import SwiftUI

struct ShortcutRecorder: View {
    @Binding var shortcut: Shortcut
    var manager: HotKeyManager = .shared
    @State private var recording = false
    @State private var monitor: Any?
    @State private var hint: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            Button(action: toggle) {
                HStack(spacing: 6) {
                    if recording {
                        Circle().fill(.red).frame(width: 7, height: 7)
                        Text("Press keys…")
                    } else {
                        Text(shortcut.display).font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                }
                .frame(minWidth: 110)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(recording ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(recording ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: recording ? 1.5 : 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let hint {
                Text(hint).font(.system(size: 10)).foregroundStyle(.orange)
            } else if recording {
                Text("Esc to cancel").font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .onDisappear(perform: stop)
    }

    private func toggle() { recording ? stop() : start() }

    private func start() {
        hint = nil
        recording = true
        manager.unregister() // so the old shortcut doesn't fire while recording
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) { stop(); return nil }
            if let new = Shortcut(event: event) {
                shortcut = new
                stop()
            } else {
                hint = String(localized: "Add ⌘, ⌥ or ⌃ to the key")
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        manager.register(shortcut)
    }
}

extension Shortcut {
    /// Builds a shortcut from a key press. Needs ⌘, ⌥ or ⌃ unless it's an F-key.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = Shortcut.keyName(for: event)
        let isFunctionKey = key.hasPrefix("F") && key.count > 1
        guard !flags.intersection([.command, .option, .control]).isEmpty || isFunctionKey else { return nil }

        var carbon: Int = 0
        var symbols = ""
        if flags.contains(.control) { carbon |= controlKey; symbols += "⌃" }
        if flags.contains(.option) { carbon |= optionKey; symbols += "⌥" }
        if flags.contains(.shift) { carbon |= shiftKey; symbols += "⇧" }
        if flags.contains(.command) { carbon |= cmdKey; symbols += "⌘" }
        self.init(keyCode: UInt32(event.keyCode), modifiers: UInt32(carbon), display: symbols + key)
    }

    private static func keyName(for event: NSEvent) -> String {
        let special: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        if let name = special[Int(event.keyCode)] { return name }
        // Use the unmodified key so ⌥T shows "T", not "†".
        return (event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? "?").uppercased()
    }
}

