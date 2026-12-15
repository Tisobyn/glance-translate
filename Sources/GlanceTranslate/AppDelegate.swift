import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var translateItem: NSMenuItem!
    private var screenshotItem: NSMenuItem!
    private var updateItem: NSMenuItem!
    private let popup = PopupController()
    private let triggers = SelectionTriggers()
    private let notice = NoticePanel()
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenu()
        setupMainMenu()
        popup.onOpenSettings = { [weak self] in self?.openSettings() }
        HistoryStore.shared.onOpen = { [weak self] entry in
            self?.popup.show(Selection(text: entry.source, rect: nil), sourceApp: nil, saved: entry)
        }

        // Right-click → Services → "Translate with Glance Translate" (works in browsers too).
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()

        HotKeyManager.shared.onPress = { [weak self] in
            MainActor.assumeIsolated { self?.translateSelection() }
        }
        Settings.shared.$shortcut
            .sink { [weak self] shortcut in
                HotKeyManager.shared.register(shortcut)
                self?.translateItem.title = L(Edition.isAppStore ? "Translate Clipboard" : "Translate Selection") + "  " + shortcut.display
            }
            .store(in: &cancellables)

        HotKeyManager.screenshot.onPress = { [weak self] in
            MainActor.assumeIsolated { self?.translateScreenshot() }
        }
        Settings.shared.$screenshotShortcut
            .sink { [weak self] shortcut in
                HotKeyManager.screenshot.register(shortcut)
                self?.screenshotItem.title = L("Translate Screenshot") + "  " + shortcut.display
            }
            .store(in: &cancellables)

        // Translate button after selecting, and ⌘C twice.
        triggers.onTranslate = { [weak self] text, anchor in
            guard let self else { return }
            guard self.readyToTranslate() else { return }
            let app = NSWorkspace.shared.frontmostApplication
            if let text {
                self.popup.show(Selection(text: text, rect: anchor), sourceApp: app)
            } else {
                self.translateSelection()
            }
        }
        if !Edition.isAppStore { triggers.start() } // needs Accessibility, so not in the sandbox
        ScreenOCR.warmUp()

        #if !APPSTORE
        Updater.shared.onAvailable = { [weak self] release in
            self?.updateItem.title = Lf("Update to %@…", release.version)
        }
        Updater.shared.checkInBackgroundIfDue()
        #endif

        // The welcome window opens by itself only on the very first launch. After that, a missing permission
        // or API key shows a small notice when you try to translate.
        if !UserDefaults.standard.bool(forKey: "didFirstLaunch") {
            UserDefaults.standard.set(true, forKey: "didFirstLaunch")
            showOnboarding()
        }
    }

    private func setupMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: "Glance Translate")
        // Drop text or a file on the menu bar icon to translate it.
        if let button = statusItem.button {
            let drop = StatusDropView(frame: button.bounds)
            drop.onDrop = { [weak self] pasteboard in self?.translateDropped(pasteboard) ?? false }
            button.addSubview(drop)
        }

        let menu = NSMenu()
        func item(_ title: String, _ symbol: String, _ action: Selector, key: String = "") -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self
            i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            return i
        }

        // 1. Translate
        translateItem = item(L(Edition.isAppStore ? "Translate Clipboard" : "Translate Selection"), "text.cursor", #selector(menuTranslate))
        menu.addItem(translateItem)
        screenshotItem = item(L("Translate Screenshot"), "viewfinder", #selector(menuScreenshot))
        menu.addItem(screenshotItem)
        menu.addItem(.separator())

        // 2. Your stuff
        menu.addItem(item(L("History…"), "clock.arrow.circlepath", #selector(openHistory)))
        menu.addItem(item(L("Settings…"), "gearshape", #selector(openSettings as () -> Void), key: ","))
        menu.addItem(.separator())

        // 3. The app
        #if !APPSTORE
        updateItem = item(L("Check for Updates…"), "arrow.down.circle", #selector(checkForUpdates))
        menu.addItem(updateItem)
        #endif
        let quit = NSMenuItem(title: L("Quit Glance Translate"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(quit)
        statusItem.menu = menu
    }

    /// Menu-bar-only apps have no menu bar, so ⌘V/⌘C/⌘A do nothing in text fields
    /// unless we install an (invisible) Edit menu that maps those keys to actions.
    private func setupMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: L("Quit Glance Translate"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: L("Edit"))
        edit.addItem(NSMenuItem(title: L("Undo"), action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: L("Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: L("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: L("Window"))
        windowMenu.addItem(NSMenuItem(title: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowItem.submenu = windowMenu
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }

    /// Called by macOS from the right-click Services menu. Name must match NSMessage in Info.plist.
    @objc func translateService(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let text = pboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard readyToTranslate(needsAccessibility: false) else { return }
        let formatted = RichText.markdown(from: pboard) ?? text
        popup.show(Selection(text: formatted, rect: nil), sourceApp: NSWorkspace.shared.frontmostApplication)
    }

    private func translateDropped(_ pasteboard: NSPasteboard) -> Bool {
        guard readyToTranslate(needsAccessibility: false) else { return false }
        do {
            guard let text = try DroppedContent.read(from: pasteboard) else { return false }
            popup.show(Selection(text: text, rect: nil), sourceApp: nil)
            return true
        } catch {
            notice.show(title: L("Can't translate this"), message: error.localizedDescription, button: L("OK")) {}
            return true
        }
    }

    @objc private func openHistory() {
        openSettings(pane: .history)
    }

    #if !APPSTORE
    @objc private func checkForUpdates() {
        openSettings(pane: .general)
        if Updater.shared.available == nil {
            Task { await Updater.shared.check() }
        }
    }
    #endif

    @objc private func menuTranslate() {
        // Give the menu time to close so the previous app is focused again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.translateSelection() }
    }

    @objc private func menuScreenshot() {
        // Let the menu close first so it isn't in the picture.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.translateScreenshot() }
    }

    /// Drag a rectangle on the screen, read the text in it, translate it.
    func translateScreenshot() {
        guard readyToTranslate(needsAccessibility: false) else { return }
        guard ScreenOCR.hasPermission() else {
            ScreenOCR.requestPermission()
            notice.show(title: L("Allow Screen Recording"),
                        message: L("Glance Translate needs it to read text from the screen. Turn it on, then quit and open the app again."),
                        button: L("Open Settings")) { ScreenOCR.openPermissionSettings() }
            return
        }
        Task {
            var popupShown = false
            do {
                guard let image = try await ScreenOCR.selectImage() else { return } // Esc
                popup.showReading() // right away, with a loader
                popupShown = true
                let text = try await ScreenOCR.recognize(image)
                popup.finishReading(text)
            } catch {
                if popupShown {
                    popup.failReading(error.localizedDescription)
                } else {
                    notice.show(title: L("Can't read the screen"), message: error.localizedDescription, button: L("OK")) {}
                }
            }
        }
    }

    func translateSelection() {
        guard readyToTranslate() else { return }
        // Remember which app the text came from, so Replace can paste back into it.
        let sourceApp = NSWorkspace.shared.frontmostApplication
        Task {
            guard let selection = await TextIO.readSelection() else {
                NSSound.beep()
                return
            }
            popup.show(selection, sourceApp: sourceApp)
        }
    }

    /// Shows a small notice (not the Settings window) when something is missing.
    private func readyToTranslate(needsAccessibility: Bool = true) -> Bool {
        if needsAccessibility && !TextIO.isTrusted(prompt: false) {
            notice.show(title: L("Allow Accessibility"),
                        message: L("Glance Translate needs it to read the selected text."),
                        button: L("Open Settings")) { [weak self] in self?.openSettings(pane: .general) }
            return false
        }
        if !Settings.shared.isConfigured {
            notice.show(title: L("Set up an AI provider"),
                        message: L("Choose a provider and add a key to start translating."),
                        button: L("Open Settings")) { [weak self] in self?.openSettings(pane: .ai) }
            return false
        }
        return true
    }

    /// The welcome window, shown once on the first launch.
    private func showOnboarding() {
        let view = OnboardingView { [weak self] in
            self?.onboardingWindow?.close()
            self?.openSettings(pane: .ai)
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = L("Welcome to Glance Translate")
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.center()
        onboardingWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Opening the app again (Finder, Spotlight, Launchpad) shows Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    func openSettings(pane: SettingsPane) {
        SettingsNavigation.shared.pane = pane
        openSettings()
    }

    @objc func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            window.title = L("Glance Translate Settings")
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
