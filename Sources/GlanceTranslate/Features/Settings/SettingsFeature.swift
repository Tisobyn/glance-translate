import ComposableArchitecture
import Foundation

/// The pages of the Settings window.
enum SettingsPane: String, CaseIterable, Identifiable, Sendable {
    case ai, languages, prompts, history, general
    var id: String { rawValue }
}

/// The texts shown on the General page. The raw value is the name of the bundled Markdown file.
enum LegalDocument: String, CaseIterable, Sendable {
    case privacy = "PRIVACY", terms = "TERMS"
}

/// The Settings window: which page is open, API keys, the connection test and permissions.
/// The settings themselves are `@Shared(.appSettings)`, so the pages edit them directly.
@Reducer
struct SettingsFeature {
    @ObservableState
    struct State: Equatable {
        var pane: SettingsPane = .ai
        /// The policy or terms that are open over the General page.
        var document: LegalDocument?
        /// Saved API keys. Read from the key store the first time the Translation page needs them.
        var apiKeys: [Provider: String] = [:]
        var keysLoaded = false
        var test: TestStatus = .idle
        var local = LocalServer()
        /// Is Accessibility allowed? Checked again every second while the General page is open.
        var trusted = true
        var launchAtLogin = false
        var translation = TranslationLanguagesFeature.State()
        #if !APPSTORE
        var update = UpdateFeature.State()
        #endif

        @Shared(.appSettings) var settings = AppSettings.default
        @Shared(.history) var history: [HistoryEntry] = []

        enum TestStatus: Equatable {
            case idle, running
            case ok(text: String, seconds: Double)
            case failed(String)
        }

        /// Models found on a local Ollama or LM Studio server.
        struct LocalServer: Equatable {
            var models: [String] = []
            var status: String?
            var isLoading = false
        }

        func key(for provider: Provider) -> String { apiKeys[provider] ?? "" }
    }

    enum Action: Equatable {
        case paneSelected(SettingsPane)
        case documentSelected(LegalDocument?)
        // Translation page
        case providerSelected(Provider)
        case keysRequested
        case keySaved(Provider, String)
        case keyRemoved(Provider)
        case testTapped
        case testFinished(State.TestStatus)
        case testReset
        case localServerChanged(String)
        case localModelsRequested
        case localModelsLoaded(Result<[String], LocalServerFailure>)
        // History page
        case historyEntryDeleted(UUID)
        case historyCleared
        case historyEntryCopied(HistoryEntry)
        case historyEntryOpened(HistoryEntry)
        // General page
        case generalAppeared
        case trustedChecked(Bool)
        case grantAccessTapped
        case launchAtLoginChanged(Bool)
        // Children
        case translation(TranslationLanguagesFeature.Action)
        #if !APPSTORE
        case update(UpdateFeature.Action)
        #endif
        case delegate(Delegate)

        enum Delegate: Equatable {
            case openHistoryEntry(HistoryEntry)
        }
    }

    private enum CancelID { case test, localModels, trusted }

    @Dependency(\.aiClient) var aiClient
    @Dependency(\.appleTranslation) var appleTranslation
    @Dependency(\.keyStore) var keyStore
    @Dependency(\.consent) var consent
    @Dependency(\.text) var text
    @Dependency(\.system) var system
    @Dependency(\.date) var date
    @Dependency(\.continuousClock) var clock

    var body: some ReducerOf<Self> {
        Scope(state: \.translation, action: \.translation) { TranslationLanguagesFeature() }
        #if !APPSTORE
        Scope(state: \.update, action: \.update) { UpdateFeature() }
        #endif

        Reduce { state, action in
            switch action {
            case .paneSelected(let pane):
                state.pane = pane
                state.document = nil
                return .none

            case .documentSelected(let document):
                state.document = document
                return .none

            // MARK: Translation page

            case .providerSelected(let provider):
                state.$settings.withLock { $0.select(provider: provider) }
                state.test = .idle
                return .cancel(id: CancelID.test)

            case .keysRequested:
                guard !state.keysLoaded else { return .none }
                state.keysLoaded = true
                for provider in Provider.allCases where provider.needsKey {
                    state.apiKeys[provider] = keyStore.get(provider) ?? ""
                }
                return .none

            case .keySaved(let provider, let key):
                let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return .none }
                state.apiKeys[provider] = trimmed
                keyStore.set(trimmed, provider)
                return .none

            case .keyRemoved(let provider):
                state.apiKeys[provider] = ""
                keyStore.set("", provider)
                // Removing the key asks for permission again next time.
                consent.revoke(provider)
                return .none

            case .testTapped:
                state.test = .running
                let settings = state.settings
                let start = date.now
                return .run { send in
                    do {
                        let sample = "Hello! How are you today?"
                        let text: String
                        if settings.provider == .appleTranslate {
                            let target = settings.targetLanguage == "English" ? "Spanish" : settings.targetLanguage
                            text = try await appleTranslation.translate(sample, target)
                        } else {
                            let key = keyStore.get(settings.provider)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                            if settings.provider.needsKey && key.isEmpty { throw AIError.missingKey(settings.provider) }
                            try await consent.ensure(settings.provider)
                            let prompt = PromptAction.translate.prompt(text: sample, language: settings.targetLanguage, settings: settings)
                            text = try await aiClient.generate(settings.aiRequest(prompt: prompt, key: key))
                        }
                        await send(.testFinished(.ok(text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                                                      seconds: date.now.timeIntervalSince(start))))
                    } catch is CancellationError {
                        return
                    } catch {
                        await send(.testFinished(.failed(error.localizedDescription)))
                    }
                }
                .cancellable(id: CancelID.test, cancelInFlight: true)

            case .testFinished(let status):
                state.test = status
                return .none

            case .testReset:
                state.test = .idle
                return .cancel(id: CancelID.test)

            case .localServerChanged(let url):
                state.$settings.withLock { $0.localBaseURL = url }
                return .none

            case .localModelsRequested:
                state.local.isLoading = true
                let url = state.settings.localBaseURL
                return .run { send in
                    do {
                        await send(.localModelsLoaded(.success(try await aiClient.localModels(url))))
                    } catch {
                        await send(.localModelsLoaded(.failure(LocalServerFailure())))
                    }
                }
                .cancellable(id: CancelID.localModels, cancelInFlight: true)

            case .localModelsLoaded(let result):
                state.local.isLoading = false
                switch result {
                case .success(let models):
                    state.local.models = models
                    state.local.status = models.isEmpty
                        ? String(localized: "Server is running but has no models. Run `ollama pull gemma3`.") : nil
                case .failure:
                    state.local.models = []
                    state.local.status = String(localized: "Can't reach the server. Start Ollama or LM Studio, then press reload.")
                }
                return .none

            // MARK: History page

            case .historyEntryDeleted(let id):
                state.$history.withLock { $0.removeAll { $0.id == id } }
                return .none

            case .historyCleared:
                state.$history.withLock { $0.removeAll() }
                return .none

            case .historyEntryCopied(let entry):
                system.copyToClipboard(entry.result)
                return .none

            case .historyEntryOpened(let entry):
                return .send(.delegate(.openHistoryEntry(entry)))

            // MARK: General page

            case .generalAppeared:
                state.launchAtLogin = system.launchAtLogin()
                state.trusted = text.isTrusted(false)
                // Look again every second, so the page changes as soon as the user allows Accessibility.
                return .run { send in
                    for await _ in clock.timer(interval: .seconds(1)) {
                        await send(.trustedChecked(text.isTrusted(false)))
                    }
                }
                .cancellable(id: CancelID.trusted, cancelInFlight: true)

            case .trustedChecked(let trusted):
                state.trusted = trusted
                return .none

            case .grantAccessTapped:
                // The only place the app asks macOS for Accessibility, and only when the user clicks.
                _ = text.isTrusted(true)
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    system.open(url)
                }
                return .none

            case .launchAtLoginChanged(let on):
                do {
                    try system.setLaunchAtLogin(on)
                } catch {}
                state.launchAtLogin = system.launchAtLogin()
                return .none

            case .translation, .delegate:
                return .none
            #if !APPSTORE
            case .update:
                return .none
            #endif
            }
        }
    }
}

/// The local server could not be reached.
struct LocalServerFailure: Error, Equatable {}
