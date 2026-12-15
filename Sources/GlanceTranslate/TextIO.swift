import AppKit
import ApplicationServices

struct Selection {
    let text: String
    /// Selection bounds in Cocoa screen coordinates (bottom-left origin), if the app exposes them.
    let rect: CGRect?
}

#if !APPSTORE
/// Reads the selected text in the frontmost app and pastes text back into it.
enum TextIO {
    static func isTrusted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    static func readSelection() async -> Selection? {
        let element = focusedElement()
        let rect = element.flatMap(selectionRect)

        // 1. Accessibility API (fast, does not touch the clipboard).
        if let element, let text = axString(element, kAXSelectedTextAttribute), !isBlank(text) {
            // Keep bold/italic as Markdown when the app shares the text style.
            if let md = axMarkdown(element, plain: text) { return Selection(text: md, rect: rect) }
            // Browsers give plain text here. A quick ⌘C gets the formatted copy (clipboard is restored).
            if let copied = await copyViaClipboard(), RichText.hasMarkdown(copied) {
                return Selection(text: copied, rect: rect)
            }
            return Selection(text: text, rect: rect)
        }
        // 2. Fallback for apps without AX support (browsers, Electron): simulate ⌘C.
        if let text = await copyViaClipboard(), !isBlank(text) {
            return Selection(text: text, rect: rect)
        }
        return nil
    }

    /// Replaces the selection in `app` by pasting `text`.
    /// Our popup takes keyboard focus, so we must hand focus back to the source app
    /// before sending ⌘V — otherwise the keystroke lands in our own (closed) panel.
    @MainActor
    static func paste(_ text: String, into app: NSRunningApplication?) async {
        let pb = NSPasteboard.general
        let saved = snapshot(pb)
        RichText.write(text, to: pb) // formatted (HTML/RTF) + plain

        if let app {
            app.activate()
            for _ in 0..<20 where NSWorkspace.shared.frontmostApplication != app {
                try? await Task.sleep(nanoseconds: 25_000_000)
            }
        }
        try? await Task.sleep(nanoseconds: 80_000_000) // let the window become key
        postKey(9, flags: .maskCommand) // V

        // Put the user's clipboard back once the target app has read it.
        try? await Task.sleep(nanoseconds: 600_000_000)
        restore(saved, to: pb)
    }

    // MARK: - Accessibility

    /// Bounds of the current selection in the focused app, if it exposes them.
    static func currentSelectionRect() -> CGRect? {
        focusedElement().flatMap(selectionRect)
    }

    /// Selected text via Accessibility only (never touches the clipboard), as Markdown if it is styled.
    static func axSelectedText() -> String? {
        guard let el = focusedElement(), let t = axString(el, kAXSelectedTextAttribute), !isBlank(t) else { return nil }
        return axMarkdown(el, plain: t) ?? t
    }

    /// The selection's bold/italic from the app's text styles, as Markdown. Nil if plain or unknown.
    private static func axMarkdown(_ el: AXUIElement, plain: String) -> String? {
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
              let range else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            el, kAXAttributedStringForRangeParameterizedAttribute as CFString, range, &value) == .success,
              let value, CFGetTypeID(value) == CFAttributedStringGetTypeID() else { return nil }
        let attributed = value as! NSAttributedString
        guard attributed.string == plain else { return nil } // don't trust it if the text differs

        var runs: [RichText.Run] = []
        attributed.enumerateAttributes(in: NSRange(location: 0, length: attributed.length)) { attrs, r, _ in
            var run = RichText.Run(text: (attributed.string as NSString).substring(with: r))
            let fontKey = NSAttributedString.Key(kAXFontTextAttribute.takeUnretainedValue() as String)
            if let font = attrs[fontKey] as? [String: Any], let name = font[kAXFontNameKey.takeUnretainedValue() as String] as? String {
                (run.bold, run.italic) = RichText.style(fontName: name)
            }
            runs.append(run)
        }
        return RichText.markdown(from: runs)
    }

    /// True if the UI element under `point` (Cocoa coords) looks like text or a web page.
    static func isTextLike(at point: NSPoint) -> Bool {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(),
                                               Float(point.x), Float(primaryHeight - point.y), &element) == .success,
              var current = element else { return false }
        let textRoles: Set<String> = ["AXTextArea", "AXTextField", "AXStaticText", "AXWebArea", "AXHeading", "AXLink"]
        for _ in 0..<12 {
            if let role = axString(current, kAXRoleAttribute), textRoles.contains(role) { return true }
            var parent: CFTypeRef?
            guard AXUIElementCopyAttributeValue(current, kAXParentAttribute as CFString, &parent) == .success,
                  let parent, CFGetTypeID(parent) == AXUIElementGetTypeID() else { return false }
            current = parent as! AXUIElement
        }
        return false
    }

    /// True only when we are sure the focused text can't be edited (a book, a web page, a PDF).
    /// If the app doesn't say, we assume it can be replaced.
    static func focusedTextIsReadOnly() -> Bool {
        guard let el = focusedElement() else { return false }
        if let role = axString(el, kAXRoleAttribute),
           ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role) { return false }
        var settable: DarwinBoolean = false
        var known = false
        for attr in [kAXSelectedTextAttribute, kAXValueAttribute] {
            if AXUIElementIsAttributeSettable(el, attr as CFString, &settable) == .success {
                known = true
                if settable.boolValue { return false }
            }
        }
        return known
    }

    private static func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func axString(_ el: AXUIElement, _ attr: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func selectionRect(_ el: AXUIElement) -> CGRect? {
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
              let range else { return nil }
        var bounds: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            el, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success,
              let bounds, CFGetTypeID(bounds) == AXValueGetTypeID() else { return nil }
        var r = CGRect.zero
        guard AXValueGetValue(bounds as! AXValue, .cgRect, &r), r.width > 0 || r.height > 0 else { return nil }
        // AX uses top-left origin of the primary screen; Cocoa uses bottom-left.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    // MARK: - Clipboard fallback

    private static func copyViaClipboard() async -> String? {
        let pb = NSPasteboard.general
        let saved = snapshot(pb)
        let before = pb.changeCount
        postKey(8, flags: .maskCommand) // C
        for _ in 0..<20 {
            try? await Task.sleep(nanoseconds: 25_000_000)
            if pb.changeCount != before { break }
        }
        guard pb.changeCount != before else { return nil }
        let text = pb.string(forType: .string)
        // Web pages and documents also put HTML/RTF on the clipboard; keep bold/italic/links from it.
        let rich = await MainActor.run { RichText.markdown(from: NSPasteboard.general) }
        restore(saved, to: pb)
        return rich ?? text
    }

    private static func postKey(_ key: CGKeyCode, flags: CGEventFlags) {
        // Private state so modifier keys the user is still holding (e.g. ⌃⌥ from the hotkey,
        // or ⌘ from ⌘↩) do not mix into our synthetic keystroke.
        let src = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    private static func snapshot(_ pb: NSPasteboard) -> [NSPasteboardItem] {
        (pb.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    private static func restore(_ items: [NSPasteboardItem], to pb: NSPasteboard) {
        pb.clearContents()
        if !items.isEmpty { pb.writeObjects(items) }
    }

    private static func isBlank(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
#else
/// App Store edition: the sandbox blocks Accessibility and key simulation, so the text comes from the clipboard.
enum TextIO {
    static func isTrusted(prompt: Bool) -> Bool { true }

    @MainActor
    static func readSelection() async -> Selection? {
        let pb = NSPasteboard.general
        guard let text = pb.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return Selection(text: RichText.markdown(from: pb) ?? text, rect: nil)
    }

    @MainActor static func paste(_ text: String, into app: NSRunningApplication?) async {}
    static func currentSelectionRect() -> CGRect? { nil }
    static func axSelectedText() -> String? { nil }
    static func isTextLike(at point: NSPoint) -> Bool { false }
    static func focusedTextIsReadOnly() -> Bool { true }
}
#endif
