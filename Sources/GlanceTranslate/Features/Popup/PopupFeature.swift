import ComposableArchitecture
import Foundation

/// The translation popup: the text, the answer as it streams in, and the buttons around it.
/// The window itself (position, resizing, closing on outside clicks) is `PopupWindowController`.
@Reducer
struct PopupFeature {
    @ObservableState
    struct State: Equatable, Identifiable {
        /// A new id means a new popup window.
        let id = UUID()
        /// The original text. Changes when you drop other text or a file on the popup.
        var source: String
        /// The app the text came from. nil after a drop: there is nothing to paste back into.
        var sourceApp: SourceApp?
        /// False after a drop: the text did not come from the app that was in front, so Replace makes no sense.
        var canReplace: Bool
        /// True while something is dragged over the popup.
        var dropTargeted = false
        let placement: PopupPlacement
        var result = ""
        var isLoading = false
        /// True until the first piece of a streamed answer arrives.
        var waitingForFirstChunk = false
        /// Set once the user resizes the popup; then the layout fills the window instead of auto-sizing.
        var manualSize = false
        var error: String?
        var showOriginal = false
        var copied = false
        /// The language you picked.
        var language: String
        /// The language of the text on screen. Differs from `language` when the text was already
        /// in the picked language, so we used the fallback language instead.
        var resultLanguage: String
        /// Large side-by-side reader instead of the compact popup.
        var expanded: Bool
        var fontSize: Double
        /// Earlier versions of the answer, for the back button.
        var versions: [String] = []
        /// The history entry for the translation on screen.
        var historyID: UUID?
        /// How the popup starts.
        let start: Start

        @Shared(.appSettings) var settings = AppSettings.default
        @Shared(.history) var historyEntries: [HistoryEntry] = []

        enum Start: Equatable {
            case translate
            /// A screenshot was taken and its text is being read. Show a loader.
            case reading(UUID)
            /// Show this saved translation without a new request.
            case saved(HistoryEntry)
        }

        init(source: String, sourceApp: SourceApp?, canReplace: Bool, placement: PopupPlacement, start: Start) {
            @Shared(.appSettings) var settings = AppSettings.default
            self.source = source
            self.sourceApp = sourceApp
            self.canReplace = canReplace
            self.placement = placement
            self.language = settings.targetLanguage
            self.resultLanguage = settings.targetLanguage
            self.fontSize = settings.popupFontSize
            self.expanded = source.count > PopupFeature.autoExpandLength
            self.start = start
        }
    }

    enum Action: Equatable {
        case onAppear
        // Buttons
        case runTapped(PromptAction)
        case languagePicked(String)
        case backTapped
        case copyTapped
        case stopTapped
        case showOriginalToggled
        case expandToggled
        case biggerTextTapped
        case smallerTextTapped
        case replaceTapped
        case settingsTapped
        case closeTapped
        // From the window
        case dropTargeted(Bool)
        case dropped(String)
        case dropFailed(String)
        case textRead(String)
        case readFailed(String)
        case resizedByUser
        case layoutReset
        // Results of the request
        case chunk(String, previous: String, action: PromptAction)
        case finished(PromptAction, language: String)
        case failed(String)
        case copiedReset
        case delegate(Delegate)

        enum Delegate: Equatable {
            case close
            case openSettings
            case replace(String, SourceApp?)
        }
    }

    private enum CancelID { case translation, copied }

    /// Above this many characters the popup opens straight in reader mode.
    static let autoExpandLength = 1500

    @Dependency(\.aiClient) var aiClient
    @Dependency(\.appleTranslation) var appleTranslation
    @Dependency(\.keyStore) var keyStore
    @Dependency(\.consent) var consent
    @Dependency(\.system) var system
    @Dependency(\.continuousClock) var clock

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .onAppear:
                switch state.start {
                case .translate:
                    return run(.translate, state: &state)
                case .reading:
                    state.canReplace = false
                    state.result = ""
                    state.isLoading = true
                    state.waitingForFirstChunk = true
                    state.error = nil
                    return .none
                case .saved(let entry):
                    state.result = entry.result
                    state.resultLanguage = entry.language
                    state.historyID = entry.id
                    return .none
                }

            case .runTapped(let promptAction):
                return run(promptAction, state: &state)

            case .languagePicked(let language):
                state.language = language
                state.resultLanguage = language
                state.$settings.withLock { $0.select(targetLanguage: language) }
                state.versions.removeAll()
                return run(.translate, state: &state)

            case .backTapped:
                guard let last = state.versions.popLast() else { return .none }
                state.isLoading = false
                state.result = last
                return .cancel(id: CancelID.translation)

            case .copyTapped:
                system.copyToClipboard(state.result)
                state.copied = true
                return .run { send in
                    try await clock.sleep(for: .seconds(1.2))
                    await send(.copiedReset)
                }
                .cancellable(id: CancelID.copied, cancelInFlight: true)

            case .copiedReset:
                state.copied = false
                return .none

            case .stopTapped:
                // Keep what has arrived so far.
                state.isLoading = false
                state.waitingForFirstChunk = false
                return .cancel(id: CancelID.translation)

            case .showOriginalToggled:
                state.showOriginal.toggle()
                return .none

            case .expandToggled:
                state.expanded.toggle()
                return .none

            case .biggerTextTapped:
                state.fontSize = min(state.fontSize + 1, 24)
                let size = state.fontSize
                state.$settings.withLock { $0.popupFontSize = size }
                return .none

            case .smallerTextTapped:
                state.fontSize = max(state.fontSize - 1, 11)
                let size = state.fontSize
                state.$settings.withLock { $0.popupFontSize = size }
                return .none

            case .replaceTapped:
                return .send(.delegate(.replace(state.result, state.sourceApp)))

            case .settingsTapped:
                return .send(.delegate(.openSettings))

            case .closeTapped:
                return .send(.delegate(.close))

            case .dropTargeted(let targeted):
                state.dropTargeted = targeted
                return .none

            case .dropped(let text), .textRead(let text):
                // Translates text (or a file's text) that was dropped on the popup, or read from a screenshot.
                state.source = text
                state.sourceApp = nil
                state.canReplace = false
                state.result = ""
                state.versions.removeAll()
                state.showOriginal = false
                state.expanded = text.count > Self.autoExpandLength
                return run(.translate, state: &state)

            case .dropFailed(let message), .readFailed(let message):
                state.isLoading = false
                state.waitingForFirstChunk = false
                state.error = message
                return .cancel(id: CancelID.translation)

            case .resizedByUser:
                state.manualSize = true
                return .none

            case .layoutReset:
                state.manualSize = false
                return .none

            case .chunk(let text, let previous, let promptAction):
                if state.waitingForFirstChunk {
                    state.waitingForFirstChunk = false
                    if !previous.isEmpty && promptAction != .translate { state.versions.append(previous) }
                }
                state.result = text
                return .none

            case .finished(let promptAction, let language):
                if state.waitingForFirstChunk {
                    // The stream ended without any text.
                    state.waitingForFirstChunk = false
                    state.isLoading = false
                    state.error = AIError.empty.localizedDescription
                    return .none
                }
                state.result = state.result.trimmingCharacters(in: .whitespacesAndNewlines)
                state.isLoading = false
                let result = state.result
                if promptAction == .translate {
                    if state.settings.saveHistory {
                        let source = state.source
                        var id: UUID?
                        state.$historyEntries.withLock { id = $0.record(source: source, result: result, language: language) }
                        state.historyID = id
                    } else {
                        state.historyID = nil
                    }
                } else if let id = state.historyID {
                    state.$historyEntries.withLock { $0.update(id: id, result: result) }
                }
                return .none

            case .failed(let message):
                state.error = message
                state.isLoading = false
                state.waitingForFirstChunk = false
                return .none

            case .delegate:
                return .none
            }
        }
    }

    // MARK: Asking the AI

    private func run(_ promptAction: PromptAction, state: inout State) -> Effect<Action> {
        let settings = state.settings
        // Rewrites work on the current translation; translate/explain work on the original.
        let input = (promptAction == .translate || promptAction == .explain || state.result.isEmpty) ? state.source : state.result
        let previous = state.result
        var target = state.language
        if input == state.source {
            // Decide on the Mac whether the text is already in the picked language.
            // We only use this to pick the target; the AI still sees the plain text.
            if promptAction == .translate, LanguageDetector.detect(state.source) == state.language {
                target = settings.fallback(for: state.language)
            }
        } else {
            target = state.resultLanguage // rewriting the translation: keep its language
        }
        if promptAction == .translate { state.resultLanguage = target }
        state.isLoading = true
        state.waitingForFirstChunk = true
        state.error = nil

        let language = target
        return .run { send in
            do {
                let stream: AsyncThrowingStream<String, Error>
                if settings.provider == .appleTranslate {
                    stream = appleTranslation.stream(input, language)
                } else {
                    let key = keyStore.get(settings.provider)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if settings.provider.needsKey && key.isEmpty { throw AIError.missingKey(settings.provider) }
                    try await consent.ensure(settings.provider)
                    let prompt = promptAction.prompt(text: input, language: language, settings: settings)
                    stream = aiClient.stream(settings.aiRequest(prompt: prompt, key: key))
                }
                for try await text in stream {
                    await send(.chunk(text, previous: previous, action: promptAction))
                }
                await send(.finished(promptAction, language: language))
            } catch is CancellationError {
                return
            } catch {
                await send(.failed(error.localizedDescription))
            }
        }
        .cancellable(id: CancelID.translation, cancelInFlight: true)
    }
}

// MARK: - Sizing rules

extension PopupFeature.State {
    private var size: CGFloat { CGFloat(fontSize) }

    /// Compact popup width grows with the amount of text.
    var compactWidth: CGFloat {
        let chars = source.count // not the result: width shouldn't jump while text streams in
        let base: CGFloat = chars < 80 ? 380 : chars < 300 ? 460 : chars < 900 ? 560 : 660
        // Bigger font needs a bit more room.
        let scaled = base * max(1, size / 14)
        return min(scaled, placement.visibleFrame.width - 40)
    }

    /// Text area may use most of the screen height before it starts scrolling.
    var maxTextHeight: CGFloat {
        max(160, placement.visibleFrame.height * 0.62 - (showOriginal ? 120 : 0))
    }

    /// Height the translated text needs at the compact width (measured with AppKit).
    var resultHeight: CGFloat {
        let text = RichText.nsAttributed(result, fontSize: size, lineSpacing: size * 0.25)
        let rect = text.boundingRect(with: CGSize(width: compactWidth - 28, height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading])
        return ceil(rect.height) + 6
    }

    var readerSize: CGSize {
        CGSize(width: min(1000, placement.visibleFrame.width * 0.8),
               height: min(760, placement.visibleFrame.height * 0.82))
    }

    /// The name shown in the popup header.
    var modelName: String { settings.provider.displayName(for: settings.currentModel) }
}
