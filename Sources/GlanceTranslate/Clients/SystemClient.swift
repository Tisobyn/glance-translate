import AppKit
import ComposableArchitecture
import ServiceManagement

/// Small things the app asks the Mac to do.
struct SystemClient {
    var frontmostApp: @Sendable () -> SourceApp?
    var beep: @Sendable () -> Void
    var open: @Sendable (URL) -> Void
    /// Writes Markdown text to the clipboard as formatted text and plain text.
    var copyToClipboard: @Sendable (_ markdown: String) -> Void
    var launchAtLogin: @Sendable () -> Bool
    var setLaunchAtLogin: @Sendable (Bool) throws -> Void
    /// The screen the popup opens on, and where on it to put the popup.
    var placement: @Sendable (_ selectionRect: CGRect?) -> PopupPlacement
    /// The version in Info.plist.
    var appVersion: @Sendable () -> String
}

extension SystemClient: DependencyKey {
    static let liveValue = SystemClient(
        frontmostApp: {
            NSWorkspace.shared.frontmostApplication.map { SourceApp(pid: $0.processIdentifier) }
        },
        beep: { NSSound.beep() },
        open: { NSWorkspace.shared.open($0) },
        copyToClipboard: { markdown in
            MainActor.assumeIsolated { RichText.write(markdown, to: NSPasteboard.general) }
        },
        launchAtLogin: { SMAppService.mainApp.status == .enabled },
        setLaunchAtLogin: { on in
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        },
        placement: { rect in MainActor.assumeIsolated { PopupPlacement.resolve(selectionRect: rect) } },
        appVersion: { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    )
    static let testValue = SystemClient(
        frontmostApp: unimplemented("SystemClient.frontmostApp", placeholder: nil),
        beep: unimplemented("SystemClient.beep"),
        open: unimplemented("SystemClient.open"),
        copyToClipboard: unimplemented("SystemClient.copyToClipboard"),
        launchAtLogin: unimplemented("SystemClient.launchAtLogin", placeholder: false),
        setLaunchAtLogin: unimplemented("SystemClient.setLaunchAtLogin"),
        placement: unimplemented("SystemClient.placement", placeholder: PopupPlacement(visibleFrame: .zero, anchor: .zero)),
        appVersion: unimplemented("SystemClient.appVersion", placeholder: "0")
    )
}

extension DependencyValues {
    var system: SystemClient {
        get { self[SystemClient.self] }
        set { self[SystemClient.self] = newValue }
    }
}
