import AppKit
import ComposableArchitecture
import SwiftUI

/// The AppKit shell: the menu bar icon, global shortcuts and windows.
/// It has no logic of its own. It sends what happens to the store and shows what the store says.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
    let store = Store(initialState: AppFeature.State()) { AppFeature() }

    private var statusItem: NSStatusItem!
    private let popup = PopupWindowController()
    private let triggers = SelectionTriggers()
    private let notice = NoticeWindowController()
    private let panel = NSPopover()
    /// The app that was in front before the panel opened. Translating reads its selection.
    private var appBehindPanel: NSRunningApplication?
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var observations: [ObservationToken] = []

    @Shared(.appSettings) private var settings = AppSettings.default

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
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
        // The shortcuts.
        var registered: (translate: Shortcut, screenshot: Shortcut)?
        observations.append(observeChanges { [weak self] in
            guard let self else { return }
            let translate = self.settings.shortcut
            let screenshot = self.settings.screenshotShortcut
            guard registered?.translate != translate || registered?.screenshot != screenshot else { return }
            registered = (translate, screenshot)
            HotKeyManager.shared.register(translate)
            HotKeyManager.screenshot.register(screenshot)
        })

        // The popup: a new id is a new window.
        var shownPopup: UUID?
        observations.append(observeChanges { [weak self] in
            guard let self else { return }
            let id = self.store.popup?.id
            guard id != shownPopup else { return }
            shownPopup = id
            if id != nil { self.panel.close() }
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
            self.panel.close()
            self.showSettings()
        })

    }

    // MARK: - Menu bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "character.bubble", accessibilityDescription: "Glance Translate")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        panel.behavior = .transient
        panel.contentSize = MenuBarPanel.size
        panel.delegate = self
        // Drop text or a file on the menu bar icon to translate it.
        if let button = statusItem.button {
            let drop = StatusDropView(frame: button.bounds)
            drop.onDrop = { [weak self] pasteboard in self?.translateDropped(pasteboard) ?? false }
            button.addSubview(drop)
        }

    }

    @objc private func togglePanel() {
        guard !panel.isShown, let button = statusItem.button else { return panel.close() }
        appBehindPanel = NSWorkspace.shared.frontmostApplication
        // A new view each time, so the pages load fresh values.
        panel.contentViewController = NSHostingController(rootView: MenuBarPanel(
            store: store.scope(state: \.settingsWindow, action: \.settingsWindow),
            onTranslate: { [weak self] in self?.translateFromPanel(.translateSelectionRequested) },
            onScreenshot: { [weak self] in self?.translateFromPanel(.translateScreenshotRequested) },
            onSettings: { [weak self] in self?.store.send(.openSettingsRequested(nil)) }))
        NSApp.activate()
        panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        panel.contentViewController?.view.window?.makeKey()
    }

    /// Dropping the view stops the page's running tasks.
    func popoverDidClose(_ notification: Notification) {
        panel.contentViewController = nil
    }

    private func translateFromPanel(_ action: AppFeature.Action) {
        panel.close()
        appBehindPanel?.activate()
        // Give the panel time to go and the other app time to get focus back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.store.send(action)
        }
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
