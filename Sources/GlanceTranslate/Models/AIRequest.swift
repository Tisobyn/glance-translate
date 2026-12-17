import Foundation

/// One prompt for one provider, with everything needed to send it.
struct AIRequest: Equatable, Sendable {
    var prompt: String
    var systemPrompt: String
    var provider: Provider
    var model: String
    var key: String
    var localBaseURL: String
}

enum AIError: LocalizedError, Equatable {
    case missingKey(Provider)
    case api(String)
    case empty

    var errorDescription: String? {
        switch self {
        case .missingKey(let p): return String(localized: "Add your \(p.title) API key in Settings.")
        case .api(let msg): return msg
        case .empty: return String(localized: "The model returned no text.")
        }
    }
}
