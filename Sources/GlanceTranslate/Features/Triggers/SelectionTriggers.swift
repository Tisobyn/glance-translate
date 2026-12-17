import AppKit
import ComposableArchitecture
import SwiftUI

/// Watches the mouse and keyboard in other apps:
/// - after you select text with the mouse, shows a small "Translate" button;
/// - when you press ⌘C twice quickly, translates what you copied.
@MainActor
final class SelectionTriggers {
    /// Called with known text (or nil = read the selection now) and where to anchor the popup.
    var onTranslate: (_ text: String?, _ anchor: CGRect?) -> Void = { _, _ in }

    private var monitors: [Any] = []
    private var mouseDownPoint: NSPoint = .zero
    private var lastCopy: Date?
    private let bubble = TranslateBubble()
    @Shared(.appSettings) private var settings = AppSettings.default

    func start() {
        stop()
        let mouse = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .rightMouseDown, .scrollWheel]) { [weak self] e in
            MainActor.assumeIsolated { self?.handleMouse(e) }
        }
        let keys = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            MainActor.assumeIsolated { self?.handleKey(e) }
        }
        monitors = [mouse, keys].compactMap { $0 }
        bubble.onClick = { [weak self] text, anchor in self?.onTranslate(text, anchor) }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        bubble.hide()
    }

    func hideBubble() { bubble.hide() }

    // MARK: - Mouse → Translate button

    private func handleMouse(_ e: NSEvent) {
        switch e.type {
        case .leftMouseDown:
            mouseDownPoint = NSEvent.mouseLocation
            bubble.hide()
        case .leftMouseUp:
            guard settings.selectionButton else { return }
            let up = NSEvent.mouseLocation
            let dragged = hypot(up.x - mouseDownPoint.x, up.y - mouseDownPoint.y) > 6
            let multiClick = e.clickCount >= 2 // double-click selects a word, triple a line
            guard dragged || multiClick else { return }
            // Let the app finish updating its selection first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.maybeShowBubble(at: up)
            }
        default:
            bubble.hide() // right-click or scroll
        }
    }

    private func maybeShowBubble(at point: NSPoint) {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              TextIO.isTrusted(prompt: false) else { return }
        if let text = TextIO.axSelectedText() {
            // Already formatted → use it. Plain → read again on click, so we can fetch the formatted copy.
            let known = RichText.hasMarkdown(text) ? text : nil
            bubble.show(at: point, text: known, anchor: TextIO.currentSelectionRect())
        } else if TextIO.isTextLike(at: point) {
            // Apps like Chrome don't expose the selection; we'll copy it when the button is clicked.
            bubble.show(at: point, text: nil, anchor: nil)
        }
    }

    // MARK: - Keyboard → ⌘C twice

    private func handleKey(_ e: NSEvent) {
        bubble.hide()
        guard settings.doubleCopy, !e.isARepeat, e.keyCode == 8 else { return } // 8 = C
        let flags = e.modifierFlags.intersection([.command, .option, .control, .shift])
        guard flags == .command else { lastCopy = nil; return }

        if let last = lastCopy, Date().timeIntervalSince(last) < 0.5 {
            lastCopy = nil
            // Give the app a moment to put the copy on the clipboard.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                guard let text = NSPasteboard.general.string(forType: .string),
                      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { NSSound.beep(); return }
                self?.onTranslate(RichText.markdown(from: NSPasteboard.general) ?? text, TextIO.currentSelectionRect())
            }
        } else {
            lastCopy = Date()
        }
    }
}

// MARK: - The floating button

@MainActor
private final class TranslateBubble {
    var onClick: (String?, CGRect?) -> Void = { _, _ in }
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?

    func show(at point: NSPoint, text: String?, anchor: CGRect?) {
        hide()
        let view = BubbleView { [weak self] in
            self?.hide()
            self?.onClick(text, anchor)
        }
        let host = FirstClickHostingView(rootView: view)
        let size = host.fittingSize

        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.contentView = host

        // Just below-right of the mouse, kept on screen.
        let vf = (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame ?? .zero
        var origin = NSPoint(x: point.x + 6, y: point.y - size.height - 10)
        origin.x = min(max(origin.x, vf.minX + 4), vf.maxX - size.width - 4)
        if origin.y < vf.minY { origin.y = point.y + 12 }
        panel.setFrameOrigin(origin)

        panel.alphaValue = 0
        panel.orderFrontRegardless() // never becomes key, so the selection stays active
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
        self.panel = panel

        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled { self?.hide() }
        }
    }

    func hide() {
        hideTask?.cancel()
        panel?.orderOut(nil)
        panel = nil
    }
}

private struct BubbleView: View {
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "character.bubble.fill")
                Text("Translate")
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.accentColor.opacity(hover ? 1 : 0.9).gradient))
            .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .padding(2)
    }
}

/// Lets the button react to the first click even though the panel never becomes key.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
