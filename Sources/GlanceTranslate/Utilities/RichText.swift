import AppKit
import SwiftUI

/// Formatting support. Inside the app, formatted text is kept as simple Markdown
/// (**bold**, *italic*, [link](url), # heading, - list), because the AI models read and write it well.
/// - Reading: rich text from the selection (Accessibility or clipboard) → Markdown.
/// - Showing: Markdown → AttributedString for SwiftUI.
/// - Copy / Replace: Markdown → HTML + RTF + plain text on the clipboard.
enum RichText {

    // MARK: - Rich text → Markdown

    struct Run {
        var text: String
        var bold = false
        var italic = false
        var link: URL?
    }

    /// Turns styled runs into Markdown. Returns nil if nothing is styled (plain text is fine as is).
    static func markdown(from runs: [Run]) -> String? {
        guard runs.contains(where: { ($0.bold || $0.italic || $0.link != nil) && !isBlank($0.text) }) else { return nil }

        // Merge neighbours with the same style so we don't get **a****b**.
        var merged: [Run] = []
        for run in runs {
            if var last = merged.last, last.bold == run.bold, last.italic == run.italic, last.link == run.link {
                last.text += run.text
                merged[merged.count - 1] = last
            } else {
                merged.append(run)
            }
        }

        var out = ""
        for run in merged {
            // Style each line on its own; Markdown markers can't span line breaks.
            let lines = run.text.components(separatedBy: "\n")
            out += lines.map { wrap($0, run) }.joined(separator: "\n")
        }
        return normalizeLists(out)
    }

    private static func wrap(_ text: String, _ run: Run) -> String {
        guard run.bold || run.italic || run.link != nil, !isBlank(text) else { return text }
        // Markers must touch the words: "** word**" is not bold, so keep spaces outside.
        // List bullets from HTML ("\t•\t") stay outside the markers too.
        let lead = String(text.prefix { " \t•◦▪".contains($0) })
        let trail = String(text.reversed().prefix { $0 == " " || $0 == "\t" }.reversed())
        var core = String(text.dropFirst(lead.count).dropLast(trail.count))
        if let link = run.link { core = "[\(core)](\(link.absoluteString))" }
        if run.italic { core = "*\(core)*" }
        if run.bold { core = "**\(core)**" }
        return lead + core + trail
    }

    /// HTML lists come through as "\t•\titem"; turn them into Markdown list lines.
    private static func normalizeLists(_ s: String) -> String {
        s.components(separatedBy: "\n").map { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            for bullet in ["•", "◦", "▪", "–"] where t.hasPrefix(bullet) {
                return "- " + t.dropFirst().trimmingCharacters(in: .whitespaces)
            }
            return line
        }.joined(separator: "\n")
    }

    /// Runs from an AppKit attributed string (from RTF or HTML on the clipboard).
    static func runs(from attributed: NSAttributedString) -> [Run] {
        var runs: [Run] = []
        let full = NSRange(location: 0, length: attributed.length)
        attributed.enumerateAttributes(in: full) { attrs, range, _ in
            let text = (attributed.string as NSString).substring(with: range)
            var run = Run(text: text)
            if let font = attrs[.font] as? NSFont {
                (run.bold, run.italic) = style(fontName: font.fontName, traits: font.fontDescriptor.symbolicTraits)
            }
            if let url = attrs[.link] as? URL { run.link = url }
            else if let s = attrs[.link] as? String { run.link = URL(string: s) }
            runs.append(run)
        }
        return runs
    }

    static func style(fontName: String, traits: NSFontDescriptor.SymbolicTraits = []) -> (bold: Bool, italic: Bool) {
        let name = fontName.lowercased()
        let bold = traits.contains(.bold) || ["bold", "semibold", "heavy", "black"].contains { name.contains($0) }
        let italic = traits.contains(.italic) || name.contains("italic") || name.contains("oblique")
        return (bold, italic)
    }

    /// Formatted text on a pasteboard (after ⌘C) as Markdown, or nil if it's plain.
    @MainActor
    static func markdown(from pb: NSPasteboard) -> String? {
        let types = pb.types ?? []
        guard types.contains(.rtf) || types.contains(.html) || types.contains(.rtfd) else { return nil }
        guard let attributed = pb.readObjects(forClasses: [NSAttributedString.self])?.first as? NSAttributedString
        else { return nil }
        return markdown(from: runs(from: attributed))
    }

    // MARK: - Markdown → display

    static func hasMarkdown(_ s: String) -> Bool {
        s.contains("**") || s.contains("](") || s.range(of: #"(^|\n)(#{1,6} |[-*+] )"#, options: .regularExpression) != nil
            || s.range(of: #"(^|\s)\*[^*\s][^*\n]*\*"#, options: .regularExpression) != nil
    }

    /// Markdown → AttributedString with bold, italic, links and code. Headings become bold,
    /// list markers become bullets, and line breaks stay as they are.
    static func display(_ markdown: String) -> AttributedString {
        let prepared = markdown.components(separatedBy: "\n").map { line -> String in
            if let r = line.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
                let title = line[r.upperBound...].trimmingCharacters(in: .whitespaces)
                return title.isEmpty ? "" : "**\(title)**"
            }
            if let r = line.range(of: #"^(\s*)[-*+]\s+"#, options: .regularExpression) {
                let indent = line[..<r.lowerBound] + line[r].prefix { $0 == " " || $0 == "\t" }
                return indent + "•  " + line[r.upperBound...]
            }
            return line
        }.joined(separator: "\n")

        let options = AttributedString.MarkdownParsingOptions(
            allowsExtendedAttributes: false,
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible)
        return (try? AttributedString(markdown: prepared, options: options)) ?? AttributedString(markdown)
    }

    /// Text without the Markdown markers.
    static func plain(_ markdown: String) -> String {
        String(display(markdown).characters)
    }

    /// AppKit version, used to measure height and to make RTF.
    static func nsAttributed(_ markdown: String, fontSize: CGFloat, lineSpacing: CGFloat = 0) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        let base = NSFont.systemFont(ofSize: fontSize)
        let attributed = display(markdown)
        for run in attributed.runs {
            let text = String(attributed[run.range].characters)
            let intent = run.inlinePresentationIntent ?? []
            var font = intent.contains(.code) ? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular) : base
            var traits: NSFontDescriptor.SymbolicTraits = []
            if intent.contains(.stronglyEmphasized) { traits.insert(.bold) }
            if intent.contains(.emphasized) { traits.insert(.italic) }
            if !traits.isEmpty {
                font = NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: fontSize) ?? font
            }
            var attrs: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: style]
            if let link = run.link { attrs[.link] = link }
            out.append(NSAttributedString(string: text, attributes: attrs))
        }
        return out
    }

    // MARK: - Markdown → clipboard

    /// Puts the text on the pasteboard so bold stays bold when pasted, with plain text for apps that want it.
    static func write(_ markdown: String, to pb: NSPasteboard) {
        pb.clearContents()
        let plainText = plain(markdown)
        guard hasMarkdown(markdown) else {
            pb.setString(markdown, forType: .string)
            return
        }
        let item = NSPasteboardItem()
        item.setString(html(markdown), forType: .html)
        let ns = nsAttributed(markdown, fontSize: NSFont.systemFontSize)
        if let rtf = try? ns.data(from: NSRange(location: 0, length: ns.length),
                                  documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]) {
            item.setData(rtf, forType: .rtf)
        }
        item.setString(plainText, forType: .string)
        pb.writeObjects([item])
    }

    /// Minimal HTML (no fonts or colors) so the target app keeps its own text style.
    static func html(_ markdown: String) -> String {
        let attributed = display(markdown)
        var body = ""
        for run in attributed.runs {
            var t = String(attributed[run.range].characters)
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\n", with: "<br>")
            let intent = run.inlinePresentationIntent ?? []
            if intent.contains(.code) { t = "<code>\(t)</code>" }
            if intent.contains(.emphasized) { t = "<i>\(t)</i>" }
            if intent.contains(.stronglyEmphasized) { t = "<b>\(t)</b>" }
            if let link = run.link {
                let href = link.absoluteString.replacingOccurrences(of: "\"", with: "&quot;")
                t = "<a href=\"\(href)\">\(t)</a>"
            }
            body += t
        }
        return "<meta charset=\"utf-8\">" + body
    }

    private static func isBlank(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
