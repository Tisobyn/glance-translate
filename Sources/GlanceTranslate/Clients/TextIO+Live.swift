import AppKit

/// The sandbox blocks Accessibility and key simulation, so the text comes from the clipboard.
enum TextIO {
    @MainActor
    static func readSelection() async -> Selection? {
        let pb = NSPasteboard.general
        guard let text = pb.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return Selection(text: RichText.markdown(from: pb) ?? text, rect: nil)
    }
}
