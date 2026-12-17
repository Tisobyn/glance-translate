import Foundation

struct HistoryEntry: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var date = Date()
    var source: String
    var result: String
    /// The language of `result`.
    var language: String
}
