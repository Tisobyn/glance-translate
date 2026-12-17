import AppKit
import ComposableArchitecture
import SwiftUI

/// A small popup near the mouse that says what's missing, with a button to open Settings.
/// Used instead of opening the Settings window on its own.
@MainActor
final class NoticeWindowController {
    private var panel: NSPanel?
    private var clickMonitor: Any?

    /// Shows `notice`. The buttons and a click elsewhere go back to the store.
    func show(_ notice: Notice, store: StoreOf<AppFeature>) {
        close()
        let view = NoticeView(title: notice.title, message: notice.message, button: notice.button,
                              onAction: { store.send(.noticeButtonTapped) },
                              onClose: { store.send(.noticeDismissed) })
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = []
        let size = hosting.sizeThatFits(in: CGSize(width: 340, height: 1000))

        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
                            backing: .buffered, defer: false)
        panel.contentViewController = hosting
        panel.setContentSize(size)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        var origin = NSPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height - 12)
        if let vf = screen?.visibleFrame {
            origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - size.width - 8)
            if origin.y < vf.minY + 8 { origin.y = mouse.y + 12 }
            origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - size.height - 8)
        }
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        self.panel = panel

        // Click anywhere else to dismiss.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
            MainActor.assumeIsolated { _ = store.send(.noticeDismissed) }
        }
    }

    func close() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        panel?.orderOut(nil)
        panel = nil
    }
}

private struct NoticeView: View {
    let title: String
    let message: String
    let button: String
    let onAction: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                Button("Not Now", action: onClose)
                Button(button, action: onAction)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.1)))
    }
}
