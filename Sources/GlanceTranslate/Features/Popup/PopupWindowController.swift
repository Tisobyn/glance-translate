import AppKit
import ComposableArchitecture
import SwiftUI

// MARK: - Panel

/// Floating panel that does not activate our app.
final class PopupPanel: NSPanel, NSDraggingDestination {
    var onEscape: () -> Void = {}
    /// Called when something is dragged over (true) or away from (false) the popup.
    var onDragTargeted: (Bool) -> Void = { _ in }
    /// Called with what was dropped. Returns false if it could not be used.
    var onDrop: (NSPasteboard) -> Bool = { _ in false }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 420, height: 180),
                   styleMask: [.nonactivatingPanel, .borderless, .resizable],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        minSize = NSSize(width: 320, height: 160)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        registerForDraggedTypes(DroppedContent.types)
    }

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard DroppedContent.canRead(sender.draggingPasteboard) else { return [] }
        onDragTargeted(true)
        return .copy
    }

    func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        DroppedContent.canRead(sender.draggingPasteboard) ? .copy : []
    }

    func draggingExited(_ sender: NSDraggingInfo?) { onDragTargeted(false) }
    func draggingEnded(_ sender: NSDraggingInfo) { onDragTargeted(false) }

    func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onDragTargeted(false)
        return onDrop(sender.draggingPasteboard)
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape() }
}

@MainActor
final class PopupWindowController {
    private var panel: PopupPanel?
    private var store: StoreOf<PopupFeature>?
    private var anchor: CGRect = .zero
    private var visibleFrame: CGRect = .zero
    private var clickMonitor: Any?
    private var moveObserver: NSObjectProtocol?
    private var sizeObservation: ObservationToken?
    /// Set when the user drags the popup; then we keep their position.
    private var userMoved = false
    /// After the first placement in "center" mode, keep the top edge still while the text grows.
    private var placedOnce = false
    private var expandObservation: ObservationToken?
    /// Once the user resizes, we stop auto-sizing.
    private var userResized = false
    private var gripStart: (mouse: NSPoint, frame: NSRect)?
    private var liveResizeObserver: NSObjectProtocol?
    private var ignoreMovesUntil = Date.distantPast
    /// A mouse press outside the popup that we have not yet decided what to do with.
    private var outsidePress = false
    /// What the drag pasteboard held when that press started. It changes when a drag-and-drop begins.
    private var dragPasteboardCount = 0
    /// True while the user drags something from another app (so we must not close the popup).
    private var dragFromOutside = false
    /// Set when something was dropped on the popup.
    private var didDrop = false

    /// Opens the popup for `store`. The popup state says what to translate and where.
    func show(_ store: StoreOf<PopupFeature>) {
        close()
        anchor = store.placement.anchor
        visibleFrame = store.placement.visibleFrame
        userMoved = false
        placedOnce = false
        userResized = false

        outsidePress = false
        dragFromOutside = false
        didDrop = false

        // We size the panel ourselves from the SwiftUI content size.
        // (sizingOptions = [] stops the panel from resizing itself; we measure with sizeThatFits instead,
        // because fittingSize returns 0×0 without those sizing constraints.)
        let hosting = NSHostingController(rootView: PopupView(store: store, onGripDrag: { [weak self] ended in self?.gripDrag(ended: ended) }))
        hosting.sizingOptions = []
        let measure = { [weak hosting] in
            hosting?.sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude,
                                             height: CGFloat.greatestFiniteMagnitude)) ?? .zero
        }
        let panel = PopupPanel()
        panel.contentViewController = hosting
        panel.onEscape = { [weak store] in store?.send(.closeTapped) }
        panel.onDragTargeted = { [weak store] targeted in store?.send(.dropTargeted(targeted)) }
        panel.onDrop = { [weak self, weak store] pasteboard in
            guard let store else { return false }
            self?.didDrop = true
            do {
                guard let text = try DroppedContent.read(from: pasteboard) else { return false }
                store.send(.dropped(text))
            } catch {
                store.send(.dropFailed(error.localizedDescription))
            }
            return true
        }

        self.panel = panel
        self.store = store

        resize(to: measure(), animated: false)

        // Any change (result arrives, expand, font size…) → measure and resize on the next run loop.
        sizeObservation = observeChanges { [weak self, weak store] in
            guard let store else { return }
            // Reading these is what makes the popup measure itself again when any of them changes.
            _ = (store.result, store.expanded, store.fontSize, store.showOriginal, store.error,
                 store.manualSize, store.source, store.isLoading, store.waitingForFirstChunk, store.settings.provider)
            DispatchQueue.main.async { self?.resize(to: measure(), animated: true) }
        }

        // Expanding or collapsing → re-center the new layout.
        var lastExpanded = store.expanded
        expandObservation = observeChanges { [weak self, weak store] in
            guard let store else { return }
            let expanded = store.expanded
            guard expanded != lastExpanded else { return }
            lastExpanded = expanded
            self?.userMoved = false
            self?.placedOnce = false
            self?.userResized = false
            store.send(.layoutReset)
        }

        // Resizing from the window edge (macOS's own resize) also switches to manual size.
        liveResizeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willStartLiveResizeNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.userResized = true
                self?.store?.send(.resizedByUser)
            }
        }

        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, Date() > self.ignoreMovesUntil else { return }
                self.userMoved = true
            }
        }

        // A click anywhere outside the popup closes it. (Global monitors never see clicks on our own window.)
        // A press that starts dragging text or a file from another app must NOT close it: the drop is the point.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseUp, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            MainActor.assumeIsolated { self?.outsideMouse(event.type) }
        }

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 1
        }
        store.send(.onAppear)
    }

    private var dragPasteboardChanged: Bool {
        let drag = NSPasteboard(name: .drag)
        return drag.changeCount != dragPasteboardCount && DroppedContent.canRead(drag)
    }

    /// Asks the popup state to go away. The app then calls `close()`.
    private func requestClose() {
        if let store { store.send(.closeTapped) } else { close() }
    }

    private func outsideMouse(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown:
            outsidePress = true
            dragFromOutside = false
            dragPasteboardCount = NSPasteboard(name: .drag).changeCount
            // After a moment we know if this press became a drag-and-drop or a plain click or text selection.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                MainActor.assumeIsolated { self?.resolveOutsidePress() }
            }
        case .leftMouseUp:
            guard outsidePress else { return }
            if dragPasteboardChanged { dragFromOutside = true; resolveOutsidePress() } else { requestClose() }
        default:
            requestClose()
        }
    }

    private func resolveOutsidePress() {
        guard panel != nil, outsidePress else { return }
        if dragFromOutside || dragPasteboardChanged {
            dragFromOutside = true
            waitForDragEnd()
        } else if NSEvent.pressedMouseButtons & 1 == 0 {
            requestClose() // plain click that we already saw end
        } else {
            requestClose() // selecting text elsewhere
        }
    }

    /// Keeps the popup open until the mouse is released, then gives the drop a moment to land.
    private func waitForDragEnd() {
        guard panel != nil, dragFromOutside else { return }
        if NSEvent.pressedMouseButtons & 1 != 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                MainActor.assumeIsolated { self?.waitForDragEnd() }
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.panel != nil, self.dragFromOutside else { return }
                self.outsidePress = false
                self.dragFromOutside = false
                if !self.didDrop { self.requestClose() }
            }
        }
    }

    func close() {
        outsidePress = false
        dragFromOutside = false
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
        if let liveResizeObserver { NotificationCenter.default.removeObserver(liveResizeObserver) }
        liveResizeObserver = nil
        gripStart = nil
        clickMonitor = nil
        moveObserver = nil
        sizeObservation?.cancel()
        sizeObservation = nil
        expandObservation?.cancel()
        expandObservation = nil
        panel?.orderOut(nil)
        panel = nil
        store = nil
    }

    /// Corner-grip resize: keeps the top-left corner fixed and follows the mouse.
    private func gripDrag(ended: Bool) {
        guard let panel, let store else { return }
        if gripStart == nil {
            gripStart = (NSEvent.mouseLocation, panel.frame)
            userResized = true
            store.send(.resizedByUser)
        }
        guard let start = gripStart else { return }
        let mouse = NSEvent.mouseLocation
        let vf = panel.screen?.visibleFrame ?? .zero
        let width = min(max(320, start.frame.width + (mouse.x - start.mouse.x)), vf.maxX - start.frame.minX)
        let height = min(max(160, start.frame.height - (mouse.y - start.mouse.y)), start.frame.maxY - vf.minY)
        ignoreMovesUntil = Date().addingTimeInterval(0.3)
        panel.setFrame(NSRect(x: start.frame.minX, y: start.frame.maxY - height, width: width, height: height),
                       display: true)
        if ended { gripStart = nil }
    }

    /// Resizes the panel to `size` and places it: centered for the reader,
    /// where the user dragged it, or just below (or above) the selection.
    private func resize(to size: CGSize, animated: Bool) {
        guard let panel, let store, !userResized,
              size.width > 10, size.height > 10, size.width < 100_000, size.height < 100_000 else { return }
        var vf = visibleFrame.width > 0 ? visibleFrame : (panel.screen?.visibleFrame ?? .zero)
        if vf.width < 100 { vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? vf }
        let gap: CGFloat = 8
        var origin: NSPoint
        // Never bigger than the screen.
        let size = CGSize(width: min(size.width, vf.width - gap * 2), height: min(size.height, vf.height - gap * 2))

        let centered = store.expanded || store.settings.popupPosition == .center
        if userMoved || (centered && placedOnce) {
            // Keep the top-left corner still (where the user dragged it, or where we first put it),
            // so the popup grows downward as text streams in.
            origin = NSPoint(x: panel.frame.minX, y: panel.frame.maxY - size.height)
        } else if centered {
            // Slightly above the middle reads more naturally than dead center.
            origin = NSPoint(x: vf.midX - size.width / 2,
                             y: vf.midY - size.height / 2 + min(vf.height * 0.08, 80))
        } else {
            origin = NSPoint(x: anchor.minX, y: anchor.minY - gap - size.height)
            if origin.y < vf.minY { origin.y = anchor.maxY + gap } // no room below → above
        }
        origin.x = min(max(origin.x, vf.minX + gap), vf.maxX - size.width - gap)
        origin.y = min(max(origin.y, vf.minY + gap), vf.maxY - size.height - gap)

        placedOnce = true
        let frame = NSRect(origin: origin, size: size)
        guard frame != panel.frame else { return }
        ignoreMovesUntil = Date().addingTimeInterval(0.4)
        // Grow instantly while text streams in; animate other changes.
        if animated && panel.isVisible && !store.isLoading {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }
}
