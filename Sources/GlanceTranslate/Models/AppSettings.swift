import Foundation

/// Everything the user can change in Settings (except API keys, which live in the key store).
/// One value, shared by every feature through `@Shared(.appSettings)` and saved in UserDefaults.
struct AppSettings: Equatable, Sendable {
    var provider: Provider
    /// The AI provider to go back to when you switch from Apple Translation to an AI model.
    var lastAIProvider: Provider
    var targetLanguage: String
    var recentLanguages: [String]
    /// Used when the selected text is already in the target language.
    var fallbackLanguage: String
    var popupPosition: PopupPosition
    var popupFontSize: Double
    var systemPrompt: String
    /// User-edited prompt templates, keyed by PromptAction.rawValue. Missing = default.
    var prompts: [String: String]
    var shortcut: Shortcut
    /// Shortcut for "Translate Screenshot" (drag a rectangle, read the text in it).
    var screenshotShortcut: Shortcut
    /// Press ⌘C twice quickly to translate what was copied.
    var doubleCopy: Bool
    /// Show a small Translate button after selecting text with the mouse.
    var selectionButton: Bool
    /// Keep past translations on this Mac.
    var saveHistory: Bool
    var geminiModel: String
    var claudeModel: String
    var openaiModel: String
    var localBaseURL: String
    var localModel: String

    static let defaultLocalURL = "http://localhost:11434/v1"

    static let defaultSystemPrompt = """
    You are a translation and writing assistant inside a popup. \
    Output only the requested text — no preface, no quotes, no notes. \
    Keep the original formatting such as line breaks and lists.
    """

    /// Settings of a new install. New installs use Apple's on-device model when this Mac supports it:
    /// free, private, no key. Otherwise Apple's translation, which also needs no key. Gemini is the last resort.
    static func initial(appleIntelligence: Bool, appleTranslation: Bool) -> AppSettings {
        AppSettings(
            provider: appleIntelligence ? .apple : appleTranslation ? .appleTranslate : .gemini,
            lastAIProvider: appleIntelligence ? .apple : .gemini,
            targetLanguage: "English",
            recentLanguages: [],
            fallbackLanguage: "English",
            popupPosition: .center,
            popupFontSize: 14,
            systemPrompt: defaultSystemPrompt,
            prompts: [:],
            shortcut: .optT,
            screenshotShortcut: .optShiftT,
            doubleCopy: true,
            selectionButton: true,
            saveHistory: true,
            geminiModel: Provider.gemini.defaultModel,
            claudeModel: Provider.claude.defaultModel,
            openaiModel: Provider.openai.defaultModel,
            localBaseURL: defaultLocalURL,
            localModel: ""
        )
    }

    // MARK: Changing

    mutating func select(provider: Provider) {
        self.provider = provider
        if provider != .appleTranslate { lastAIProvider = provider }
    }

    /// Picks the target language and remembers it in the "recent" list.
    mutating func select(targetLanguage language: String) {
        targetLanguage = language
        recentLanguages = Array(([language] + recentLanguages.filter { $0 != language }).prefix(5))
    }

    // MARK: Reading

    func model(for provider: Provider) -> String {
        let name: String
        switch provider {
        case .gemini: name = geminiModel
        case .claude: name = claudeModel
        case .openai: name = openaiModel
        case .local: name = localModel
        case .apple, .appleTranslate: name = ""
        }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? provider.defaultModel : trimmed
    }

    var currentModel: String { model(for: provider) }

    func template(for action: PromptAction) -> String {
        prompts[action.rawValue] ?? action.defaultTemplate
    }

    /// The language to use when the text is already in `language`.
    func fallback(for language: String) -> String {
        if fallbackLanguage == language { return language == "English" ? "Spanish" : "English" }
        return fallbackLanguage
    }

    /// Everything an AI request needs, with the API key passed in.
    func aiRequest(prompt: String, key: String) -> AIRequest {
        AIRequest(prompt: prompt, systemPrompt: systemPrompt, provider: provider,
                  model: currentModel, key: key, localBaseURL: localBaseURL)
    }
}

extension AppSettings {
    /// What a new install gets on this Mac. Computed once.
    static let `default` = AppSettings.initial(
        appleIntelligence: AIClientLive.appleSupported(),
        appleTranslation: AppleTranslationSupport.isSupported
    )
}

enum AppleTranslationSupport {
    static var isSupported: Bool {
        if #available(macOS 15.0, *) { return true }
        return false
    }
}
