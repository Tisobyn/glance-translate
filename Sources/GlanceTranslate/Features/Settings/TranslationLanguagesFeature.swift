import ComposableArchitecture
import Foundation

/// What the Apple Translation settings show: the state of every language, and downloading.
/// Nothing downloads until the user presses the button.
@Reducer
struct TranslationLanguagesFeature {
    @ObservableState
    struct State: Equatable {
        /// nil until the first check finishes.
        var states: [String: LanguageState]?
        /// Languages waiting for or in the middle of a download.
        var downloading: [String] = []
        var message: String?
        /// Languages ticked in the list.
        var selected: Set<String> = []

        var notDownloaded: [String] {
            languages.map(\.name).filter { states?[$0] == .notDownloaded }
        }
    }

    enum Action: Equatable {
        case onAppear
        case refreshed([String: LanguageState])
        case toggled(String)
        case selectAllTapped
        case clearTapped
        case downloadTapped
        case languageDownloaded(String)
        case downloadFailed(String, message: String)
        case downloadsFinished
        case removeTapped
    }

    @Dependency(\.appleTranslation) var appleTranslation
    @Dependency(\.system) var system

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .onAppear:
                return refresh()

            case .refreshed(let states):
                state.states = states
                return .none

            case .toggled(let name):
                guard state.states?[name] == .notDownloaded, state.downloading.isEmpty else { return .none }
                if state.selected.contains(name) { state.selected.remove(name) } else { state.selected.insert(name) }
                return .none

            case .selectAllTapped:
                state.selected = Set(state.notDownloaded)
                return .none

            case .clearTapped:
                state.selected.removeAll()
                return .none

            case .downloadTapped:
                guard state.downloading.isEmpty else { return .none }
                let names = languages.map(\.name).filter { state.selected.contains($0) }
                guard !names.isEmpty else { return .none }
                state.selected.removeAll()
                state.downloading = names
                state.message = nil
                // One after another. Each one opens the system download sheet.
                return .run { send in
                    for name in names {
                        do {
                            try await appleTranslation.download(name)
                            await send(.languageDownloaded(name))
                        } catch is CancellationError {
                            break
                        } catch {
                            await send(.downloadFailed(name, message: error.localizedDescription))
                            break
                        }
                    }
                    await send(.downloadsFinished)
                }

            case .languageDownloaded(let name):
                state.downloading.removeAll { $0 == name }
                return .none

            case .downloadFailed(let name, let message):
                state.message = String(localized: "Could not download \(name): \(message)")
                return .none

            case .downloadsFinished:
                state.downloading = []
                return refresh()

            case .removeTapped:
                system.open(AppleTranslation.languageSettingsURL)
                return .none
            }
        }
    }

    private func refresh() -> Effect<Action> {
        .run { send in
            await send(.refreshed(await appleTranslation.languageStates()))
        }
    }
}
