import ComposableArchitecture
import Foundation

/// Apple's built-in translation (macOS 15+): on this Mac, free, no key. It only translates.
struct AppleTranslationClient {
    /// Streams the translation: each value is the whole text so far.
    var stream: @Sendable (_ text: String, _ language: String) -> AsyncThrowingStream<String, Error>
    var translate: @Sendable (_ text: String, _ language: String) async throws -> String
    var languageStates: @Sendable () async -> [String: LanguageState]
    var download: @Sendable (_ language: String) async throws -> Void
}

extension AppleTranslationClient: DependencyKey {
    static let liveValue = AppleTranslationClient(
        stream: { AppleTranslation.stream($0, to: $1) },
        translate: { try await AppleTranslation.translate($0, to: $1) },
        languageStates: { await AppleTranslation.languageStates() },
        download: { try await AppleTranslation.download($0) }
    )
    static let testValue = AppleTranslationClient(
        stream: unimplemented("AppleTranslationClient.stream", placeholder: AsyncThrowingStream { $0.finish() }),
        translate: unimplemented("AppleTranslationClient.translate"),
        languageStates: unimplemented("AppleTranslationClient.languageStates", placeholder: [:]),
        download: unimplemented("AppleTranslationClient.download")
    )
}

extension DependencyValues {
    var appleTranslation: AppleTranslationClient {
        get { self[AppleTranslationClient.self] }
        set { self[AppleTranslationClient.self] = newValue }
    }
}
