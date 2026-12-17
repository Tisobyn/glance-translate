import Carbon.HIToolbox
import Foundation

/// A global keyboard shortcut (Carbon key code + Carbon modifier mask).
struct Shortcut: Codable, Equatable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt32
    var display: String

    static let optT = Shortcut(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(optionKey), display: "⌥T")
    static let optSpace = Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey), display: "⌥Space")
    static let ctrlOptT = Shortcut(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(controlKey | optionKey), display: "⌃⌥T")
    static let optShiftT = Shortcut(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(optionKey | shiftKey), display: "⇧⌥T")
    static let presets: [Shortcut] = [.optT, .optSpace, .ctrlOptT]
}
