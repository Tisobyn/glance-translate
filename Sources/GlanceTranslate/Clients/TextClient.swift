import AppKit
import ComposableArchitecture

/// Reads the selected text in the frontmost app and pastes text back into it.
struct TextClient {
    /// Is Accessibility allowed? `prompt: true` asks macOS to show its dialog.
    var isTrusted: @Sendable (_ prompt: Bool) -> Bool
    var readSelection: @Sendable () async -> Selection?
    /// Replaces the selection in `app` by pasting `text`.
    var paste: @Sendable (_ text: String, _ app: SourceApp?) async -> Void
    /// True only when we are sure the focused text can't be edited (a book, a web page, a PDF).
    var focusedTextIsReadOnly: @Sendable () -> Bool
}

extension TextClient: DependencyKey {
    static let liveValue = TextClient(
        isTrusted: { TextIO.isTrusted(prompt: $0) },
        readSelection: { await TextIO.readSelection() },
        paste: { text, app in
            await TextIO.paste(text, into: app.flatMap { NSRunningApplication(processIdentifier: $0.pid) })
        },
        focusedTextIsReadOnly: { TextIO.focusedTextIsReadOnly() }
    )
    static let testValue = TextClient(
        isTrusted: unimplemented("TextClient.isTrusted", placeholder: true),
        readSelection: unimplemented("TextClient.readSelection", placeholder: nil),
        paste: unimplemented("TextClient.paste"),
        focusedTextIsReadOnly: unimplemented("TextClient.focusedTextIsReadOnly", placeholder: false)
    )
}

extension DependencyValues {
    var text: TextClient {
        get { self[TextClient.self] }
        set { self[TextClient.self] = newValue }
    }
}
