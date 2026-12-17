import Foundation

/// A version published on GitHub.
struct Release: Equatable, Sendable {
    let version: String
    let notes: String
    let dmgURL: URL
    let pageURL: URL
}
