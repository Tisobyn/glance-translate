import Foundation

enum Provider: String, CaseIterable, Identifiable, Sendable {
    case apple, appleTranslate, local, claude, gemini, openai
    var id: String { rawValue }

    var title: String {
        switch self {
        case .gemini: return "Google Gemini"
        case .claude: return "Anthropic Claude"
        case .apple: return String(localized: "Apple Intelligence (on-device)")
        case .appleTranslate: return String(localized: "Apple Translation (on-device, translate only)")
        case .local: return String(localized: "Local model (Ollama / LM Studio)")
        case .openai: return "OpenAI"
        }
    }

    var shortName: String {
        switch self {
        case .gemini: return "Gemini"
        case .claude: return "Claude"
        case .apple: return "Apple"
        case .appleTranslate: return String(localized: "Apple Translation")
        case .local: return String(localized: "Local")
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
        case .apple: return String(localized: "Apple on-device")
        case .appleTranslate: return String(localized: "Apple Translation")
        case .local: return model.isEmpty ? String(localized: "Local model") : model
        default: return models.first { $0.id == model }?.name ?? model
        }
    }
}
