import AppKit
import PDFKit

/// Reads text from something dropped on the popup or the menu bar icon:
/// a text file, a PDF, or text dragged from another app.
enum DroppedContent {
    /// Pasteboard types we accept.
    static let types: [NSPasteboard.PasteboardType] = [.fileURL, .string, .rtf, .html]

    /// Longest text we take. Longer text is cut, so one drop can't send a huge request.
    static let maxCharacters = 30_000
    private static let maxFileBytes = 5_000_000

    enum DropError: LocalizedError {
        case unreadable(String)
        var errorDescription: String? {
            switch self {
            case .unreadable(let name): return String(localized: "Can't read text from \"\(name)\".")
            }
        }
    }

    static func canRead(_ pb: NSPasteboard) -> Bool {
        let available = Set(pb.types ?? [])
        return !available.isDisjoint(with: types)
    }

    /// The text on the pasteboard. Files come first, then formatted text, then plain text.
    @MainActor
    static func read(from pb: NSPasteboard) throws -> String? {
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let url = urls.first {
            return clip(try text(of: url))
        }
        if let md = RichText.markdown(from: pb) { return clip(md) }
        if let plain = pb.string(forType: .string),
           !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return clip(plain)
        }
        return nil
    }

    private static func clip(_ s: String) -> String? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxCharacters))
    }

    private static func text(of url: URL) throws -> String {
        let fail = DropError.unreadable(url.lastPathComponent)
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= maxFileBytes else { throw fail }

        switch url.pathExtension.lowercased() {
        case "pdf":
            guard let text = PDFDocument(url: url)?.string, !text.isEmpty else { throw fail }
            return text
        case "rtf", "rtfd", "html", "htm", "doc", "docx", "odt", "webarchive":
            guard let attributed = try? NSAttributedString(url: url, options: [:], documentAttributes: nil)
            else { throw fail }
            return attributed.string
        default:
            // Plain text (txt, md, csv, json, source code…). Guess the encoding.
            var encoding = String.Encoding.utf8
            let text = (try? String(contentsOf: url, usedEncoding: &encoding))
                ?? (try? String(contentsOf: url, encoding: .windowsCP1252))
            // A zero byte means a binary file (image, app…), not text.
            guard let text, !text.contains("\0") else { throw fail }
            return text
        }
    }
}
