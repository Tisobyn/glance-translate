import Foundation

enum PromptAction: String, CaseIterable, Identifiable, Sendable {
    case translate, shorter, simpler, formal, casual, explain
    var id: String { rawValue }

    var title: String {
        switch self {
        case .translate: return String(localized: "Translate")
        case .shorter: return String(localized: "Shorter")
        case .simpler: return String(localized: "Simpler")
        case .formal: return String(localized: "Formal")
        case .casual: return String(localized: "Casual")
        case .explain: return String(localized: "Explain")
        }
    }

    var icon: String {
        switch self {
        case .translate: return "character.bubble"
        case .shorter: return "arrow.down.right.and.arrow.up.left"
        case .simpler: return "text.badge.minus"
        case .formal: return "briefcase"
        case .casual: return "face.smiling"
        case .explain: return "questionmark.bubble"
        }
    }

    /// Default prompt. Placeholders: {language}, {fallback}, {text}. Users can edit these in Settings → Prompts.
    var defaultTemplate: String {
        switch self {
        case .translate:
            return "Translate the text below into {language}. If it is already in {language}, translate it into {fallback} instead.\n\n{text}"
        case .shorter:
            return "Make this text noticeably shorter while keeping the key meaning. Answer in {language}.\n\n{text}"
        case .simpler:
            return "Rewrite this text with simpler words and shorter sentences. Answer in {language}.\n\n{text}"
        case .formal:
            return "Rewrite this text in a polite, formal tone. Answer in {language}.\n\n{text}"
        case .casual:
            return "Rewrite this text in a friendly, casual tone. Answer in {language}.\n\n{text}"
        case .explain:
            return "Briefly explain in {language} what the text below means, including any idioms, slang or tricky words.\n\n{text}"
        }
    }

    /// The full prompt for `text`, using the user's templates from `settings`.
    func prompt(text: String, language: String, settings: AppSettings) -> String {
        var p = settings.template(for: self)
            .replacingOccurrences(of: "{language}", with: language)
            .replacingOccurrences(of: "{fallback}", with: settings.fallback(for: language))
        // If the user removed {text}, still send the text at the end.
        if p.contains("{text}") {
            p = p.replacingOccurrences(of: "{text}", with: text)
        } else {
            p += "\n\n" + text
        }
        if RichText.hasMarkdown(text) {
            p = "The text uses Markdown formatting (**bold**, *italic*, [links](url), lists). "
                + "Keep the same formatting on the matching words in your answer.\n\n" + p
        }
        return p
    }
}
