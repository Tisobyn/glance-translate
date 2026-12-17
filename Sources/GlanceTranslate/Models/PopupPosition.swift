import Foundation

enum PopupPosition: String, CaseIterable, Identifiable, Sendable {
    case center, selection
    var id: String { rawValue }
    var title: String { self == .center ? String(localized: "Center of screen") : String(localized: "Next to selection") }
}
