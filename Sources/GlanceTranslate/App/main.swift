import AppKit

// When the unit tests run, the app is only their host: don't start the menu bar app.
if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
        app.run()
    }
} else {
    NSApplication.shared.run()
}
