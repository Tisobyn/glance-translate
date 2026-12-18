import AppKit
import ApplicationServices

/// App Store edition: the sandbox blocks Accessibility and key simulation, so the text comes from the clipboard.
enum TextIO {
    static func isTrusted(prompt: Bool) -> Bool { true }

    @MainActor
    static func readSelection() async -> Selection? {
        let pb = NSPasteboard.general
        guard let text = pb.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return Selection(text: RichText.markdown(from: pb) ?? text, rect: nil)
    }

    @MainActor static func paste(_ text: String, into app: NSRunningApplication?) async {}
    static func currentSelectionRect() -> CGRect? { nil }
    static func axSelectedText() -> String? { nil }
    static func isTextLike(at point: NSPoint) -> Bool { false }
    static func focusedTextIsReadOnly() -> Bool { true }
}
