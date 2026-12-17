import AppKit

/// Which screen the popup opens on, and the point it is anchored to.
struct PopupPlacement: Equatable, Sendable {
    /// Visible area of the screen (without menu bar and Dock). Used to size and place the popup.
    var visibleFrame: CGRect
    /// The selection, or the mouse position when the app doesn't say where the selection is.
    var anchor: CGRect

    @MainActor
    static func resolve(selectionRect: CGRect?) -> PopupPlacement {
        var anchor = selectionRect ?? CGRect(origin: NSEvent.mouseLocation, size: .zero)
        // Some apps (e.g. Arc) report odd selection bounds, so fall back to the mouse's screen.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(anchor.origin) }
            ?? NSScreen.screens.first { $0.frame.contains(mouse) }
            ?? NSScreen.main ?? NSScreen.screens.first
        if selectionRect == nil || !(screen?.frame.intersects(anchor) ?? false) {
            anchor = CGRect(origin: mouse, size: .zero)
        }
        return PopupPlacement(visibleFrame: screen?.visibleFrame ?? .zero, anchor: anchor)
    }
}
