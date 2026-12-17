import Foundation

/// Whether a language is on this Mac for Apple Translation.
enum LanguageState: Equatable, Sendable {
    case downloaded, notDownloaded, unavailable
}
