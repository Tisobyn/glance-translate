import Foundation
import Security
import Carbon.HIToolbox

enum Provider: String, CaseIterable, Identifiable {
    case apple, appleTranslate, local, claude, gemini, openai
    var id: String { rawValue }

    var title: String {
        switch self {
        case .gemini: return "Google Gemini"
        case .claude: return "Anthropic Claude"
        case .apple: return L("Apple Intelligence (on-device)")
        case .appleTranslate: return L("Apple Translation (on-device, translate only)")
        case .local: return L("Local model (Ollama / LM Studio)")
        case .openai: return "OpenAI"
        }
    }

    var shortName: String {
        switch self {
        case .gemini: return "Gemini"
        case .claude: return "Claude"
        case .apple: return "Apple"
        case .appleTranslate: return L("Apple Translation")
        case .local: return L("Local")
        case .openai: return "OpenAI"
        }
    }

    /// Apple Translation only translates; the rewrite buttons (Shorter, Formal…) need a language model.
    var canRewrite: Bool { self != .appleTranslate }

    /// Cloud providers need an API key; on-device and local ones do not.
    var needsKey: Bool { self == .gemini || self == .claude || self == .openai }

    var defaultModel: String {
        switch self {
        case .gemini: return "gemini-3.8-flash"
        case .claude: return "claude-opus-5-5"
        case .openai: return "gpt-5-mini"
        case .apple, .appleTranslate, .local: return ""
        }
    }

    var keyURL: URL? {
        switch self {
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")
        case .claude: return URL(string: "https://platform.claude.com/settings/keys")
        case .openai: return URL(string: "https://platform.openai.com/api-keys")
        case .apple, .appleTranslate, .local: return nil
        }
    }

    /// Models shown in the picker. `free` = has a free tier.
    var models: [ModelOption] {
        switch self {
        case .gemini:
            return [
                ModelOption(id: "gemini-3.8-flash", name: "Gemini 3.8 Flash", free: true),
                ModelOption(id: "gemini-3.6-flash", name: "Gemini 3.6 Flash", free: true),
                ModelOption(id: "gemini-3.5-flash-lite", name: "Gemini 3.5 Flash-Lite", free: true),
                ModelOption(id: "gemini-3.1-flash-lite", name: "Gemini 3.1 Flash-Lite", free: true),
                ModelOption(id: "gemini-4-hydrogen", name: "Gemini 4 Hydrogen", free: true),
                ModelOption(id: "gemini-4-neon", name: "Gemini 4 Neon", free: false),
                ModelOption(id: "gemini-4-argon", name: "Gemini 4 Argon", free: false),
                ModelOption(id: "gemini-4-carbon", name: "Gemini 4 Carbon", free: false),
                ModelOption(id: "gemini-3.1-pro-preview", name: "Gemini 3.1 Pro (preview)", free: false),
            ]
        case .claude:
            return [
                ModelOption(id: "claude-opus-5-5", name: "Claude Opus 5.5", free: false),
                ModelOption(id: "claude-sonnet-5-5", name: "Claude Sonnet 5.5", free: false),
                ModelOption(id: "claude-haiku-5-5", name: "Claude Haiku 5.5", free: false),
                ModelOption(id: "claude-fable-5-2", name: "Claude Fable 5.2", free: false),
            ]
        case .openai:
            return [
                ModelOption(id: "gpt-5-mini", name: "GPT-5 mini", free: false),
                ModelOption(id: "gpt-5-nano", name: "GPT-5 nano", free: false),
                ModelOption(id: "gpt-5", name: "GPT-5", free: false),
            ]
        case .apple, .appleTranslate, .local:
            return []
        }
    }

    func displayName(for model: String) -> String {
        switch self {
        case .apple: return L("Apple on-device")
        case .appleTranslate: return L("Apple Translation")
        case .local: return model.isEmpty ? L("Local model") : model
        default: return models.first { $0.id == model }?.name ?? model
        }
    }
}

enum PopupPosition: String, CaseIterable, Identifiable {
    case center, selection
    var id: String { rawValue }
    var title: String { self == .center ? L("Center of screen") : L("Next to selection") }
}

struct ModelOption: Identifiable, Hashable {
    let id: String
    let name: String
    let free: Bool
    var label: String { "\(name)  \(free ? "(free)" : "($)")" }
}

/// A global keyboard shortcut (Carbon key code + Carbon modifier mask).
struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    var display: String

    static let optT = Shortcut(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(optionKey), display: "⌥T")
    static let optSpace = Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey), display: "⌥Space")
    static let ctrlOptT = Shortcut(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(controlKey | optionKey), display: "⌃⌥T")
    static let optShiftT = Shortcut(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(optionKey | shiftKey), display: "⇧⌥T")
    static let presets: [Shortcut] = [.optT, .optSpace, .ctrlOptT]
}

struct Language: Identifiable, Hashable {
    let name: String
    let native: String
    let flag: String
    var id: String { name }
}

let languages: [Language] = [
    Language(name: "English", native: "English", flag: "🇬🇧"),
    Language(name: "Spanish", native: "Español", flag: "🇪🇸"),
    Language(name: "French", native: "Français", flag: "🇫🇷"),
    Language(name: "German", native: "Deutsch", flag: "🇩🇪"),
    Language(name: "Italian", native: "Italiano", flag: "🇮🇹"),
    Language(name: "Portuguese", native: "Português", flag: "🇵🇹"),
    Language(name: "Dutch", native: "Nederlands", flag: "🇳🇱"),
    Language(name: "Polish", native: "Polski", flag: "🇵🇱"),
    Language(name: "Czech", native: "Čeština", flag: "🇨🇿"),
    Language(name: "Swedish", native: "Svenska", flag: "🇸🇪"),
    Language(name: "Greek", native: "Ελληνικά", flag: "🇬🇷"),
    Language(name: "Russian", native: "Русский", flag: "🇷🇺"),
    Language(name: "Ukrainian", native: "Українська", flag: "🇺🇦"),
    Language(name: "Uzbek", native: "Oʻzbekcha", flag: "🇺🇿"),
    Language(name: "Kazakh", native: "Қазақша", flag: "🇰🇿"),
    Language(name: "Kyrgyz", native: "Кыргызча", flag: "🇰🇬"),
    Language(name: "Tajik", native: "Тоҷикӣ", flag: "🇹🇯"),
    Language(name: "Azerbaijani", native: "Azərbaycanca", flag: "🇦🇿"),
    Language(name: "Turkish", native: "Türkçe", flag: "🇹🇷"),
    Language(name: "Arabic", native: "العربية", flag: "🇸🇦"),
    Language(name: "Hebrew", native: "עברית", flag: "🇮🇱"),
    Language(name: "Persian", native: "فارسی", flag: "🇮🇷"),
    Language(name: "Hindi", native: "हिन्दी", flag: "🇮🇳"),
    Language(name: "Bengali", native: "বাংলা", flag: "🇧🇩"),
    Language(name: "Urdu", native: "اردو", flag: "🇵🇰"),
    Language(name: "Chinese (Simplified)", native: "简体中文", flag: "🇨🇳"),
    Language(name: "Chinese (Traditional)", native: "繁體中文", flag: "🇹🇼"),
    Language(name: "Japanese", native: "日本語", flag: "🇯🇵"),
    Language(name: "Korean", native: "한국어", flag: "🇰🇷"),
    Language(name: "Indonesian", native: "Bahasa Indonesia", flag: "🇮🇩"),
    Language(name: "Malay", native: "Bahasa Melayu", flag: "🇲🇾"),
    Language(name: "Vietnamese", native: "Tiếng Việt", flag: "🇻🇳"),
    Language(name: "Thai", native: "ไทย", flag: "🇹🇭"),
    Language(name: "Filipino", native: "Filipino", flag: "🇵🇭"),
]

let allLanguages = languages.map(\.name)

func flag(for language: String) -> String {
    languages.first { $0.name == language }?.flag ?? "🌐"
}

final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var provider: Provider {
        didSet {
            d.set(provider.rawValue, forKey: "provider")
            if provider != .appleTranslate { d.set(provider.rawValue, forKey: "lastAIProvider") }
        }
    }
    /// The AI provider to go back to when you switch from Apple Translation to an AI model.
    var lastAIProvider: Provider {
        Provider(rawValue: d.string(forKey: "lastAIProvider") ?? "").flatMap { $0 == .appleTranslate ? nil : $0 }
            ?? (AIClient.appleSupported() ? .apple : .gemini)
    }
    @Published var targetLanguage: String {
        didSet {
            d.set(targetLanguage, forKey: "targetLanguage")
            recentLanguages = Array(([targetLanguage] + recentLanguages.filter { $0 != targetLanguage }).prefix(5))
        }
    }
    @Published var recentLanguages: [String] { didSet { d.set(recentLanguages, forKey: "recentLanguages") } }
    /// Used when the selected text is already in the target language.
    @Published var fallbackLanguage: String { didSet { d.set(fallbackLanguage, forKey: "fallbackLanguage") } }
    @Published var popupPosition: PopupPosition { didSet { d.set(popupPosition.rawValue, forKey: "popupPosition") } }
    @Published var popupFontSize: Double { didSet { d.set(popupFontSize, forKey: "popupFontSize") } }
    @Published var systemPrompt: String { didSet { d.set(systemPrompt, forKey: "systemPrompt") } }
    /// User-edited prompt templates, keyed by PromptAction.rawValue. Missing = default.
    @Published var prompts: [String: String] { didSet { d.set(prompts, forKey: "prompts") } }
    @Published var shortcut: Shortcut {
        didSet { d.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut") }
    }
    /// Shortcut for "Translate Screenshot" (drag a rectangle, read the text in it).
    @Published var screenshotShortcut: Shortcut {
        didSet { d.set(try? JSONEncoder().encode(screenshotShortcut), forKey: "screenshotShortcut") }
    }
    /// Press ⌘C twice quickly to translate what was copied.
    @Published var doubleCopy: Bool { didSet { d.set(doubleCopy, forKey: "doubleCopy") } }
    /// Show a small Translate button after selecting text with the mouse.
    @Published var selectionButton: Bool { didSet { d.set(selectionButton, forKey: "selectionButton") } }
    /// Keep past translations on this Mac (see HistoryStore).
    @Published var saveHistory: Bool { didSet { d.set(saveHistory, forKey: "saveHistory") } }
    @Published var geminiModel: String { didSet { d.set(geminiModel, forKey: "geminiModel") } }
    @Published var claudeModel: String { didSet { d.set(claudeModel, forKey: "claudeModel") } }
    @Published var openaiModel: String { didSet { d.set(openaiModel, forKey: "openaiModel") } }
    @Published var localBaseURL: String { didSet { d.set(localBaseURL, forKey: "localBaseURL") } }
    @Published var localModel: String { didSet { d.set(localModel, forKey: "localModel") } }
    // Keys are read lazily from KeyStore (see loadKeys).
    @Published var geminiKey: String = "" { didSet { if !loadingKeys { KeyStore.set(geminiKey, account: "gemini"); if geminiKey.isEmpty { CloudConsent.revoke(.gemini) } } } }
    @Published var claudeKey: String = "" { didSet { if !loadingKeys { KeyStore.set(claudeKey, account: "claude"); if claudeKey.isEmpty { CloudConsent.revoke(.claude) } } } }
    @Published var openaiKey: String = "" { didSet { if !loadingKeys { KeyStore.set(openaiKey, account: "openai"); if openaiKey.isEmpty { CloudConsent.revoke(.openai) } } } }
    private var keysLoaded = false
    private var loadingKeys = false

    static let defaultLocalURL = "http://localhost:11434/v1"

    private init() {
        // New installs use Apple's on-device model when this Mac supports it: free, private, no key.
        // Otherwise Apple's translation, which also needs no key. Gemini is the last resort (macOS 14).
        provider = Provider(rawValue: d.string(forKey: "provider") ?? "")
            ?? (AIClient.appleSupported() ? .apple : AppleTranslation.isSupported ? .appleTranslate : .gemini)
        targetLanguage = d.string(forKey: "targetLanguage") ?? "English"
        recentLanguages = d.stringArray(forKey: "recentLanguages") ?? []
        fallbackLanguage = d.string(forKey: "fallbackLanguage") ?? "English"
        popupFontSize = d.object(forKey: "popupFontSize") as? Double ?? 14
        popupPosition = PopupPosition(rawValue: d.string(forKey: "popupPosition") ?? "") ?? .center
        systemPrompt = d.string(forKey: "systemPrompt") ?? AIClient.defaultSystemPrompt
        prompts = d.dictionary(forKey: "prompts") as? [String: String] ?? [:]
        shortcut = d.data(forKey: "shortcut").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .optT
        screenshotShortcut = d.data(forKey: "screenshotShortcut").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .optShiftT
        doubleCopy = d.object(forKey: "doubleCopy") as? Bool ?? true
        selectionButton = d.object(forKey: "selectionButton") as? Bool ?? true
        saveHistory = d.object(forKey: "saveHistory") as? Bool ?? true
        let savedGemini = d.string(forKey: "geminiModel")
        // Old builds defaulted to an alias; move those users to the new default.
        geminiModel = (savedGemini == nil || savedGemini == "gemini-flash-latest")
            ? Provider.gemini.defaultModel : savedGemini!
        claudeModel = d.string(forKey: "claudeModel") ?? Provider.claude.defaultModel
        openaiModel = d.string(forKey: "openaiModel") ?? Provider.openai.defaultModel
        localBaseURL = d.string(forKey: "localBaseURL") ?? Settings.defaultLocalURL
        localModel = d.string(forKey: "localModel") ?? ""
    }

    /// Reads saved API keys the first time they are needed.
    func loadKeys() {
        guard !keysLoaded else { return }
        keysLoaded = true
        loadingKeys = true
        geminiKey = KeyStore.get(account: "gemini") ?? ""
        claudeKey = KeyStore.get(account: "claude") ?? ""
        openaiKey = KeyStore.get(account: "openai") ?? ""
        loadingKeys = false
    }

    var currentKey: String {
        loadKeys()
        let key: String
        switch provider {
        case .gemini: key = geminiKey
        case .claude: key = claudeKey
        case .openai: key = openaiKey
        case .apple, .appleTranslate, .local: key = ""
        }
        return key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var currentModel: String {
        let m: String
        switch provider {
        case .gemini: m = geminiModel
        case .claude: m = claudeModel
        case .openai: m = openaiModel
        case .local: m = localModel
        case .apple, .appleTranslate: m = ""
        }
        let trimmed = m.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? provider.defaultModel : trimmed
    }

    func template(for action: PromptAction) -> String {
        prompts[action.rawValue] ?? action.defaultTemplate
    }

    /// True when the selected provider has what it needs to run.
        var isConfigured: Bool {
        guard provider.needsKey else { return true }
        if keysLoaded { return !currentKey.isEmpty }
        return KeyStore.exists(account: provider.rawValue)
    }
}

#if APPSTORE
/// App Store edition: API keys live in the Keychain (the sandbox gives the app its own).
enum KeyStore {
    private static let service = Bundle.main.bundleIdentifier ?? "com.glancetranslate.app"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func get(account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func exists(account: String) -> Bool { !(get(account: account) ?? "").isEmpty }

    static func set(_ value: String, account: String) {
        SecItemDelete(query(account) as CFDictionary)
        guard !value.isEmpty, let data = value.data(using: .utf8) else { return }
        var q = query(account)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(q as CFDictionary, nil)
    }
}
#else
/// API keys are saved in a private file that only your user account can read:
/// ~/Library/Application Support/Glance Translate/keys.json (permissions 600).
/// We don't use the Keychain because this app is not signed with an Apple Developer ID, so
/// macOS treats every build as a new app and asks for the Keychain password again and again.
enum KeyStore {
    private static var dir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Glance Translate", isDirectory: true)
    }
    private static var file: URL { dir.appendingPathComponent("keys.json") }

    private static func readAll() -> [String: String] {
        guard let data = try? Data(contentsOf: file),
              let dict = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return dict
    }

    static func get(account: String) -> String? { readAll()[account] }

    static func exists(account: String) -> Bool { !(readAll()[account] ?? "").isEmpty }

    static func set(_ value: String, account: String) {
        var all = readAll()
        all[account] = value.isEmpty ? nil : value
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if all.isEmpty { try? fm.removeItem(at: file); return }
        guard let data = try? JSONEncoder().encode(all) else { return }
        // Create the file private first, then write, so the key is never readable by others.
        if !fm.fileExists(atPath: file.path) {
            fm.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        try? data.write(to: file)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
#endif
