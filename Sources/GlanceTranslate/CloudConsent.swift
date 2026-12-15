import AppKit

/// App Review guideline 5.1.2(i): ask before text goes to a third-party AI service.
/// Asked once per cloud provider. Removing that provider's API key asks again next time.
enum CloudConsent {
    private static func key(_ p: Provider) -> String { "cloudConsent.\(p.rawValue)" }

    static func revoke(_ p: Provider) { UserDefaults.standard.removeObject(forKey: key(p)) }

    /// Throws if the provider is a cloud service and the user says no.
    @MainActor
    static func ensure(_ p: Provider) throws {
        guard p.needsKey, !UserDefaults.standard.bool(forKey: key(p)) else { return }
        let alert = NSAlert()
        alert.messageText = Lf("Send your text to %@?", p.title)
        alert.informativeText = Lf("To translate, the text you choose is sent to %@ with your own API key. We never receive it. Their privacy policy applies. You can switch to Apple Translation in Settings at any time.", p.title)
        alert.addButton(withTitle: L("Allow"))
        alert.addButton(withTitle: L("Don't Allow"))
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            UserDefaults.standard.set(true, forKey: key(p))
        } else {
            throw AIError.api(Lf("Nothing was sent. %@ is not allowed to receive your text.", p.title))
        }
    }
}
