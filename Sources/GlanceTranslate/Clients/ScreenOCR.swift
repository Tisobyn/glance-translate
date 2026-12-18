import AppKit
import ScreenCaptureKit
import Vision

/// Screenshot translate: drag a rectangle on the screen, read the text in it on this Mac (Apple Vision).
@MainActor
enum ScreenOCR {
    /// CGPreflightScreenCaptureAccess can say "no" for an app that already has access.
    /// So when it says no, ask ScreenCaptureKit: it only fails when access is really missing.
    static func hasPermission() async -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        return (try? await SCShareableContent.current) != nil
    }

    /// Shows the system prompt the first time. macOS needs the app restarted after the user allows it.
    static func requestPermission() { _ = CGRequestScreenCaptureAccess() }

    static func openPermissionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Lets the user drag a rectangle, then returns a picture of it. nil if they pressed Esc.
    static func selectImage() async throws -> CGImage? {
        guard let (rect, screen) = await RegionPicker().pick() else { return nil }
        // Give the overlay a moment to disappear so it isn't in the picture.
        try? await Task.sleep(nanoseconds: 150_000_000)
        return try await capture(rect, on: screen)
    }

    /// The first text reading after launch is slow (the system loads its models). Do it early, quietly.
    static func warmUp() {
        Task.detached(priority: .background) {
            let size = 64
            guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: size, height: size))
            guard let image = context.makeImage() else { return }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = true
            try? VNImageRequestHandler(cgImage: image).perform([request])
        }
    }

    // MARK: Capture

    private static func capture(_ rect: CGRect, on screen: NSScreen) async throws -> CGImage {
        let content = try await SCShareableContent.current
        let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        guard let display = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
            throw AIError.api(String(localized: "Can't find the screen to capture."))
        }
        let config = SCStreamConfiguration()
        // sourceRect is in points with the origin at the top left of the display.
        config.sourceRect = CGRect(x: rect.minX - screen.frame.minX,
                                   y: screen.frame.maxY - rect.maxY,
                                   width: rect.width, height: rect.height)
        let scale = screen.backingScaleFactor
        config.width = max(1, Int(rect.width * scale))
        config.height = max(1, Int(rect.height * scale))
        config.showsCursor = false
        let filter = SCContentFilter(display: display, excludingWindows: [])
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    // MARK: Read the text

    static func recognize(_ image: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            try VNImageRequestHandler(cgImage: image).perform([request])
            let lines = (request.results ?? []).compactMap { o -> (text: String, box: CGRect)? in
                guard let text = o.topCandidates(1).first?.string else { return nil }
                return (text, o.boundingBox)
            }
            let text = join(lines.sorted { $0.box.midY > $1.box.midY }) // top of the picture first
            guard !text.isEmpty else {
                throw AIError.api(String(localized: "No text found in the selected area."))
            }
            return text
        }.value
    }

    /// Puts the lines back into paragraphs: a line that fills the width and does not end a sentence
    /// continues on the next line. Everything else keeps its own line.
    nonisolated private static func join(_ lines: [(text: String, box: CGRect)]) -> String {
        let widest = lines.map(\.box.width).max() ?? 1
        var out = ""
        for (i, line) in lines.enumerated() {
            let text = line.text.trimmingCharacters(in: .whitespaces)
            if i > 0 {
                let prev = lines[i - 1]
                let prevText = prev.text.trimmingCharacters(in: .whitespaces)
                let gap = prev.box.minY - line.box.maxY
                if gap > line.box.height * 0.9 {
                    out += "\n\n"
                } else if prev.box.width >= widest * 0.8, let last = prevText.last, !".!?:;。！？：；".contains(last) {
                    // Chinese and Japanese are written without spaces between words.
                    out += (isCJK(last) || text.first.map(isCJK) == true) ? "" : " "
                } else {
                    out += "\n"
                }
            }
            out += text
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated private static func isCJK(_ c: Character) -> Bool {
        c.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
    }
}

// MARK: - Dragging a rectangle

/// A dimmed overlay on every screen. Drag to choose an area, Esc to cancel.
@MainActor
private final class RegionPicker {
    private var windows: [NSWindow] = []
    private var continuation: CheckedContinuation<(CGRect, NSScreen)?, Never>?

    func pick() async -> (CGRect, NSScreen)? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            for screen in NSScreen.screens {
                let window = OverlayWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.setFrame(screen.frame, display: false)
                window.level = .screenSaver
                window.isOpaque = false
                window.backgroundColor = .clear
                window.hasShadow = false
                window.isReleasedWhenClosed = false
                window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
                let view = OverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
                view.onFinish = { [weak self] rect in self?.finish(rect.map { ($0, screen) }) }
                window.contentView = view
                window.makeKeyAndOrderFront(nil)
                window.makeFirstResponder(view)
                windows.append(window)
            }
            NSApp.activate()
            NSCursor.crosshair.push()
        }
    }

    private func finish(_ result: (CGRect, NSScreen)?) {
        guard let continuation else { return }
        self.continuation = nil
        NSCursor.pop()
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        continuation.resume(returning: result)
    }
}

private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class OverlayView: NSView {
    /// Called with the chosen area in screen coordinates, or nil when cancelled or too small.
    var onFinish: ((CGRect?) -> Void)?
    private var start: NSPoint?
    private var current: NSPoint?

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    private var selection: NSRect? {
        guard let start, let current else { return nil }
        return NSRect(x: min(start.x, current.x), y: min(start.y, current.y),
                      width: abs(start.x - current.x), height: abs(start.y - current.y))
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.25).setFill()
        bounds.fill()
        guard let selection else { return }
        NSColor.clear.setFill()
        selection.fill(using: .copy)
        NSColor.white.setStroke()
        let border = NSBezierPath(rect: selection)
        border.lineWidth = 1.5
        border.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        current = start
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        current = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        current = convert(event.locationInWindow, from: nil)
        guard let selection, selection.width > 8, selection.height > 8, let window else {
            onFinish?(nil)
            return
        }
        onFinish?(window.convertToScreen(selection))
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onFinish?(nil) } else { super.keyDown(with: event) }
    }
}
