import Foundation

struct ModelOption: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let free: Bool
    var label: String { Edition.isAppStore ? name : "\(name)  \(free ? "(free)" : "($)")" }
}
