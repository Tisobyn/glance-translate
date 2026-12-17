import ComposableArchitecture
import Foundation

/// Sends prompts to the chosen AI provider.
struct AIClient {
    /// One answer, all at once.
    var generate: @Sendable (AIRequest) async throws -> String
    /// The answer as it is written: each value is the whole text so far.
    var stream: @Sendable (AIRequest) -> AsyncThrowingStream<String, Error>
    /// Models on a local Ollama or LM Studio server.
    var localModels: @Sendable (_ baseURL: String) async throws -> [String]
    /// True when this Mac can run the Apple model (it may still need turning on or downloading).
    var appleSupported: @Sendable () -> Bool
    /// nil when the on-device model is ready, otherwise a reason to show the user.
    var appleUnavailableReason: @Sendable () -> String?
}

extension AIClient: DependencyKey {
    static let liveValue = AIClient(
        generate: { try await AIClientLive.generate($0) },
        stream: { AIClientLive.stream($0) },
        localModels: { try await AIClientLive.localModels(baseURL: $0) },
        appleSupported: { AIClientLive.appleSupported() },
        appleUnavailableReason: { AIClientLive.appleUnavailableReason() }
    )

    static let testValue = AIClient(
        generate: unimplemented("AIClient.generate"),
        stream: unimplemented("AIClient.stream", placeholder: AsyncThrowingStream { $0.finish() }),
        localModels: unimplemented("AIClient.localModels"),
        appleSupported: unimplemented("AIClient.appleSupported", placeholder: false),
        appleUnavailableReason: unimplemented("AIClient.appleUnavailableReason", placeholder: nil)
    )
}

extension DependencyValues {
    var aiClient: AIClient {
        get { self[AIClient.self] }
        set { self[AIClient.self] = newValue }
    }
}
