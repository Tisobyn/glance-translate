import AppKit
import ComposableArchitecture

/// Reads the text the user copied.
struct TextClient {
    var readSelection: @Sendable () async -> Selection?
}

extension TextClient: DependencyKey {
    static let liveValue = TextClient(
        readSelection: { await TextIO.readSelection() }
    )
    static let testValue = TextClient(
        readSelection: unimplemented("TextClient.readSelection", placeholder: nil)
    )
}

extension DependencyValues {
    var text: TextClient {
        get { self[TextClient.self] }
        set { self[TextClient.self] = newValue }
    }
}
