import ComposableArchitecture
import Foundation

/// A small message near the mouse that says what is missing, with a button that fixes it.
struct Notice: Equatable, Identifiable {
    enum Action: Equatable {
        case dismissOnly
        case openSettings(SettingsPane)
        case openScreenRecordingSettings
    }

    let id = UUID()
    var title: String
    var message: String
    var button: String
    var action: Action
}

/// The whole app: what triggers a translation, and which windows are open.
/// The windows themselves are AppKit (`AppDelegate`); they follow this state.
@Reducer
struct AppFeature {
    @ObservableState
    struct State: Equatable {
        @Presents var popup: PopupFeature.State?
        @Presents var onboarding: OnboardingFeature.State?
        var settingsWindow = SettingsFeature.State()
        /// Goes up each time Settings should come to the front.
        var settingsOpenCount = 0
        var notice: Notice?

        @Shared(.appSettings) var settings = AppSettings.default
        @Shared(.appStorage("didFirstLaunch")) var didFirstLaunch = false
        @Shared(.appStorage("didAskScreenRecording")) var didAskScreenRecording = false
    }

    enum Action {
        case appLaunched
        // Ways to start
        case translateSelectionRequested
        case translateScreenshotRequested
        case serviceInvoked(text: String)
        case contentDropped(Result<String, DropFailure>)
        case historyRequested
        case openSettingsRequested(SettingsPane?)
        case checkForUpdatesRequested
        // Steps
        case selectionRead(Selection)
        case screenRecordingMissing
        case screenshotCaptured(UUID)
        case screenshotRead(UUID, String)
        /// `shot` is nil when it failed before a popup was opened for it.
        case screenshotFailed(String, shot: UUID?)
        // Notice
        case noticeButtonTapped
        case noticeDismissed
        // Children
        case popup(PresentationAction<PopupFeature.Action>)
        case onboarding(PresentationAction<OnboardingFeature.Action>)
        case settingsWindow(SettingsFeature.Action)
    }

    @Dependency(\.text) var text
    @Dependency(\.keyStore) var keyStore
    @Dependency(\.system) var system
    @Dependency(\.screenOCR) var screenOCR

    var body: some ReducerOf<Self> {
        Scope(state: \.settingsWindow, action: \.settingsWindow) { SettingsFeature() }

        Reduce { state, action in
            switch action {
            case .appLaunched:
                // The welcome window opens by itself only on the very first launch. After that, a missing
                // permission or API key shows a small notice when you try to translate.
                if !state.didFirstLaunch {
                    state.$didFirstLaunch.withLock { $0 = true }
                    state.onboarding = OnboardingFeature.State()
                }
                return .none

            // MARK: Ways to start

            case .translateSelectionRequested:
                return translateSelection(&state)

            case .serviceInvoked(let text):
                // Right-click → Services → "Translate with Glance Translate" (works in browsers too).
                guard ready(&state) else { return .none }
                showPopup(&state, Selection(text: text, rect: nil), start: .translate)
                return .none

            case .contentDropped(let result):
                switch result {
                case .success(let text):
                    guard ready(&state) else { return .none }
                    showPopup(&state, Selection(text: text, rect: nil), start: .translate)
                case .failure(let failure):
                    state.notice = Notice(title: String(localized: "Can't translate this"), message: failure.message,
                                          button: String(localized: "OK"), action: .dismissOnly)
                }
                return .none

            case .translateScreenshotRequested:
                // Drag a rectangle on the screen, read the text in it, translate it.
                guard ready(&state) else { return .none }
                // Load the text reader while the user drags the box. Not at launch: it costs memory.
                screenOCR.warmUp()
                return .run { send in
                    // Set once a popup is open for this screenshot, so the results only go to that popup.
                    var shot: UUID?
                    do {
                        guard let image = try await screenOCR.selectImage() else { return } // Esc
                        let id = UUID()
                        shot = id
                        await send(.screenshotCaptured(id)) // the popup opens at once, with a loader
                        let text = try await screenOCR.recognize(image)
                        await send(.screenshotRead(id, text))
                    } catch {
                        // Only now do we know access is really missing: ask, don't ask earlier.
                        if shot == nil, !(await screenOCR.hasPermission()) {
                            await send(.screenRecordingMissing)
                            return
                        }
                        await send(.screenshotFailed(error.localizedDescription, shot: shot))
                    }
                }

            case .historyRequested:
                state.settingsWindow.pane = .history
                state.settingsOpenCount += 1
                return .none

            case .openSettingsRequested(let pane):
                if let pane { state.settingsWindow.pane = pane }
                state.settingsOpenCount += 1
                return .none

            case .checkForUpdatesRequested:
                state.settingsWindow.pane = .general
                state.settingsOpenCount += 1
                return .none

            // MARK: Steps

            case .selectionRead(let selection):
                showPopup(&state, selection, start: .translate)
                return .none

            case .screenRecordingMissing:
                // The first time, macOS shows its own dialog. Our notice would be a second window on top of it.
                guard state.didAskScreenRecording else {
                    state.$didAskScreenRecording.withLock { $0 = true }
                    return .run { _ in await screenOCR.requestPermission() }
                }
                state.notice = Notice(title: String(localized: "Allow Screen Recording"),
                                      message: String(localized: "Glance Translate needs it to read text from the screen. Turn it on, then quit and open the app again."),
                                      button: String(localized: "Open Settings"), action: .openScreenRecordingSettings)
                return .none

            case .screenshotCaptured(let shot):
                showPopup(&state, Selection(text: "", rect: nil), start: .reading(shot))
                return .none

            case .screenshotRead(let shot, let text):
                guard isWaiting(state, for: shot) else { return .none }
                return .send(.popup(.presented(.textRead(text))))

            case .screenshotFailed(let message, let shot):
                if let shot {
                    guard isWaiting(state, for: shot) else { return .none }
                    return .send(.popup(.presented(.readFailed(message))))
                }
                state.notice = Notice(title: String(localized: "Can't read the screen"), message: message,
                                      button: String(localized: "OK"), action: .dismissOnly)
                return .none

            // MARK: Notice

            case .noticeButtonTapped:
                guard let notice = state.notice else { return .none }
                state.notice = nil
                switch notice.action {
                case .dismissOnly: return .none
                case .openSettings(let pane): return .send(.openSettingsRequested(pane))
                case .openScreenRecordingSettings:
                    screenOCR.openPermissionSettings()
                    return .none
                }

            case .noticeDismissed:
                state.notice = nil
                return .none

            // MARK: Popup

            case .popup(.presented(.delegate(let delegate))):
                switch delegate {
                case .close:
                    state.popup = nil
                    return .none
                case .openSettings:
                    state.popup = nil
                    return .send(.openSettingsRequested(nil))
                }

            case .popup:
                return .none

            // MARK: Onboarding

            case .onboarding(.presented(.delegate(.finished))):
                state.onboarding = nil
                return .send(.openSettingsRequested(.ai))

            case .onboarding:
                return .none

            // MARK: Settings

            case .settingsWindow(.delegate(.openHistoryEntry(let entry))):
                showPopup(&state, Selection(text: entry.source, rect: nil), start: .saved(entry))
                return .none

            case .settingsWindow:
                return .none
            }
        }
        .ifLet(\.$popup, action: \.popup) { PopupFeature() }
        .ifLet(\.$onboarding, action: \.onboarding) { OnboardingFeature() }
    }

    // MARK: Helpers

    /// False when the popup of this screenshot was closed, replaced, or got dropped text meanwhile.
    private func isWaiting(_ state: State, for shot: UUID) -> Bool {
        state.popup?.start == .reading(shot) && state.popup?.source.isEmpty == true
    }

    /// Reads the selection of the app in front, then shows it.
    private func translateSelection(_ state: inout State) -> Effect<Action> {
        guard ready(&state) else { return .none }
        return .run { send in
            guard let selection = await text.readSelection() else {
                system.beep()
                return
            }
            await send(.selectionRead(selection))
        }
    }

    /// Shows a small notice (not the Settings window) when something is missing.
    private func ready(_ state: inout State) -> Bool {
        let provider = state.settings.provider
        if provider.needsKey && !keyStore.exists(provider) {
            state.notice = Notice(title: String(localized: "Set up an AI provider"),
                                  message: String(localized: "Choose a provider and add a key to start translating."),
                                  button: String(localized: "Open Settings"), action: .openSettings(.ai))
            return false
        }
        return true
    }

    private func showPopup(_ state: inout State, _ selection: Selection, start: PopupFeature.State.Start) {
        state.popup = PopupFeature.State(
            source: selection.text, placement: system.placement(selection.rect), start: start
        )
    }
}

/// Dropped content that could not be read.
struct DropFailure: Error, Equatable {
    let message: String
}
