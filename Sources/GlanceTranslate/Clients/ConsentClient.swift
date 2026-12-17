import AppKit
import ComposableArchitecture

/// App Review guideline 5.1.2(i): ask before text goes to a third-party AI service.
/// Asked once per cloud provider. Removing that provider's API key asks again next time.
struct ConsentClient {
    /// Throws if the provider is a cloud service and the user says no.
    var ensure: @Sendable (Provider) async throws -> Void
    /// Forget the answer, so the next request asks again.
    var revoke: @Sendable (Provider) -> Void
}

extension ConsentClient: DependencyKey {
    private static func key(_ p: Provider) -> String { "cloudConsent.\(p.rawValue)" }

    static let liveValue = ConsentClient(
        ensure: { provider in
            guard provider.needsKey, !UserDefaults.standard.bool(forKey: key(provider)) else { return }
            let allowed = await MainActor.run { () -> Bool in
                let alert = NSAlert()
                alert.messageText = String(localized: "Send your text to \(provider.title)?")
                alert.informativeText = String(localized: "To translate, the text you choose is sent to \(provider.title) with your own API key. We never receive it. Their privacy policy applies. You can switch to Apple Translation in Settings at any time.")
                alert.addButton(withTitle: String(localized: "Allow"))
                alert.addButton(withTitle: String(localized: "Don't Allow"))
                NSApp.activate()
                return alert.runModal() == .alertFirstButtonReturn
            }
            guard allowed else {
                throw AIError.api(String(localized: "Nothing was sent. \(provider.title) is not allowed to receive your text."))
            }
            UserDefaults.standard.set(true, forKey: key(provider))
        },
        revoke: { UserDefaults.standard.removeObject(forKey: key($0)) }
    )
    static let testValue = ConsentClient(
        ensure: unimplemented("ConsentClient.ensure"),
        revoke: unimplemented("ConsentClient.revoke")
    )
}

extension DependencyValues {
    var consent: ConsentClient {
        get { self[ConsentClient.self] }
        set { self[ConsentClient.self] = newValue }
    }
}
