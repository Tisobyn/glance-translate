import Foundation

/// Text picked up from another app, and where to show the popup.
struct Selection: Equatable, Sendable {
    let text: String
    /// Selection bounds in Cocoa screen coordinates (bottom-left origin), if the app exposes them.
    let rect: CGRect?
}
