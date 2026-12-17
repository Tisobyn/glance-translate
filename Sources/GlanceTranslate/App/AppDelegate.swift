import AppKit
import ComposableArchitecture
import SwiftUI

/// The AppKit shell: the menu bar icon, global shortcuts and windows.
/// It has no logic of its own. It sends what happens to the store and shows what the store says.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = Store(initialState: AppFeature.State()) { AppFeature() }

    private var statusItem: NSStatusItem!
    private var translateItem: NSMenuItem!
    private var screenshotItem: NSMenuItem!
    private var updateItem: NSMenuItem!
    private let popup = PopupWindowController()
    private let triggers = SelectionTriggers()
    private let notice = NoticeWindowController()
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var observations: [ObservationToken] = []

    @Shared(.appSettings) private var settings = AppSettings.default

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenu()
        setupMainMenu()

        // Right-click → Services → "Translate with Glance Translate" (works in browsers too).
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()

        HotKeyManager.shared.onPress = { [weak self] in
            MainActor.assumeIsolated { _ = self?.store.send(.translateSelectionRequested) }
        }
        HotKeyManager.screenshot.onPress = { [weak self] in
            MainActor.assumeIsolated { _ = self?.store.send(.translateScreenshotRequested) }
        }

        // Translate button after selecting, and ⌘C twice.
        triggers.onTranslate = { [weak self] text, anchor in
            self?.store.send(.selectionTriggered(text: text, anchor: anchor))
        }
        if !Edition.isAppStore { triggers.start() } // needs Accessibility, so not in the sandbox

        follow()
        store.send(.appLaunched)
    }

    // MARK: - Following the store

    /// Windows and menu items follow the state of the store.
    private func follow() {
        // The shortcuts: register them and show them in the menu.
        var registered: (translate: Shortcut, screenshot: Shortcut)?
        observations.append(observeChanges { [weak self] in
            guard let self else { return }
            let translate = self.settings.shortcut
            let screenshot = self.settings.screenshotShortcut
            guard registered?.translate != translate || registered?.screenshot != screenshot else { return }
            registered = (translate, screenshot)
            HotKeyManager.shared.register(translate)
            self.translateItem.title = (Edition.isAppStore ? String(localized: "Translate Clipboard") : String(localized: "Translate Selection"))
                + "  " + translate.display
            HotKeyManager.screenshot.register(screenshot)
            self.screenshotItem.title = String(localized: "Translate Screenshot") + "  " + screenshot.display
        })

        // The popup: a new id is a new window.
        var shownPopup: UUID?
        observations.append(observeChanges { [weak self] in
            guard let self else { return }
            let id = self.store.popup?.id
            guard id != shownPopup else { return }
            shownPopup = id
            if let id, let popupStore = self.store.scope(state: \.popup, action: \.popup.presented), popupStore.id == id {
                self.triggers.hideBubble()
                self.popup.show(popupStore)
            } else {
                self.popup.close()
            }
        })

        // The small notice.
        var shownNotice: UUID?
        observations.append(observeChanges { [weak self] in
            guard let self else { return }
            let id = self.store.notice?.id
            guard id != shownNotice else { return }
            shownNotice = id
            if let notice = self.store.notice {
                self.notice.show(notice, store: self.store)
            } else {
                self.notice.close()
            }
        })

        // The welcome window.
        observations.append(observeChanges { [weak self] in
            guard let self else { return }
            if self.store.onboarding != nil {
                if self.onboardingWindow == nil { self.showOnboarding() }
            } else if let window = self.onboardingWindow {
                // Forget it first: windowWillClose must not send `.dismiss` to a state that is already gone.
                self.onboardingWindow = nil
                window.close()
            }
        })

        // Settings: each request brings the window to the front.
        var openCount = 0
        observations.append(observeChanges { [weak self] in
            guard let self else { return }
            let count = self.store.settingsOpenCount
            guard count != openCount else { return }
            openCount = count
            self.showSettings()
        })

        // The menu says when an update is waiting.
        #if !APPSTORE
        observations.append(observeChanges { [weak self] in
            guard let self else { return }
            if let release = self.store.settingsWindow.update.available {
                self.updateItem.title = String(localized: "Update to \(release.version)…")
            }
        })
        #endif
    }

    // MARK: - Menu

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
        translateItem = item(Edition.isAppStore ? String(localized: "Translate Clipboard") : String(localized: "Translate Selection"),
                             "text.cursor", #selector(menuTranslate))
        menu.addItem(translateItem)
        screenshotItem = item(String(localized: "Translate Screenshot"), "viewfinder", #selector(menuScreenshot))
        menu.addItem(screenshotItem)
        menu.addItem(.separator())

        // 2. Your stuff
        menu.addItem(item(String(localized: "History…"), "clock.arrow.circlepath", #selector(openHistory)))
        menu.addItem(item(String(localized: "Settings…"), "gearshape", #selector(openSettings), key: ","))
        menu.addItem(.separator())

        // 3. The app
        #if !APPSTORE
        updateItem = item(String(localized: "Check for Updates…"), "arrow.down.circle", #selector(checkForUpdates))
        menu.addItem(updateItem)
        #endif
        let quit = NSMenuItem(title: String(localized: "Quit Glance Translate"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
        appMenu.addItem(NSMenuItem(title: String(localized: "Quit Glance Translate"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: String(localized: "Edit"))
        edit.addItem(NSMenuItem(title: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: String(localized: "Window"))
        windowMenu.addItem(NSMenuItem(title: String(localized: "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowItem.submenu = windowMenu
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }

    // MARK: - Things that start a translation

    /// Called by macOS from the right-click Services menu. Name must match NSMessage in Info.plist.
    @objc func translateService(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let text = pboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let formatted = RichText.markdown(from: pboard) ?? text
        store.send(.serviceInvoked(text: formatted))
    }

    private func translateDropped(_ pasteboard: NSPasteboard) -> Bool {
        do {
            guard let text = try DroppedContent.read(from: pasteboard) else { return false }
            store.send(.contentDropped(.success(text)))
        } catch {
            store.send(.contentDropped(.failure(DropFailure(message: error.localizedDescription))))
        }
        return true
    }

    @objc private func openHistory() {
        store.send(.historyRequested)
    }

    #if !APPSTORE
    @objc private func checkForUpdates() {
        store.send(.checkForUpdatesRequested)
    }
    #endif

    @objc private func menuTranslate() {
        // Give the menu time to close so the previous app is focused again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.store.send(.translateSelectionRequested)
        }
    }

    @objc private func menuScreenshot() {
        // Let the menu close first so it isn't in the picture.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.store.send(.translateScreenshotRequested)
        }
    }

    @objc private func openSettings() {
        store.send(.openSettingsRequested(nil))
    }

    /// Opening the app again (Finder, Spotlight, Launchpad) shows Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        store.send(.openSettingsRequested(nil))
        return true
    }

    // MARK: - Windows

    /// The welcome window, shown once on the first launch.
    private func showOnboarding() {
        guard let onboardingStore = store.scope(state: \.onboarding, action: \.onboarding.presented) else { return }
        let window = NSWindow(contentViewController: NSHostingController(rootView: OnboardingView(store: onboardingStore)))
        window.title = String(localized: "Welcome to Glance Translate")
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(OnboardingView.size)
        window.center()
        onboardingWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Closing the welcome window with its close button also ends the welcome in the store.
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === onboardingWindow else { return }
        onboardingWindow = nil
        store.send(.onboarding(.dismiss))
    }

    private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(store: store.scope(state: \.settingsWindow, action: \.settingsWindow))
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = String(localized: "Glance Translate Settings")
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.setContentSize(SettingsView.size)
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
