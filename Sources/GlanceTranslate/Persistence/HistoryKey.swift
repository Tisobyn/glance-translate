import Dependencies
import Foundation
import Sharing

/// Past translations, saved on this Mac between launches:
/// ~/Library/Application Support/Glance Translate/history.json (only your user account can read it).
/// Turn it off in Settings → History. Nothing is ever sent anywhere.
struct HistoryKey: SharedKey {
    var id: String { "History" }
    /// Tests and previews keep history in memory only.
    @Dependency(\.context) private var context

    func load(context loadContext: LoadContext<[HistoryEntry]>, continuation: LoadContinuation<[HistoryEntry]>) {
        guard context == .live else { continuation.resumeReturningInitialValue(); return }
        guard let data = try? Data(contentsOf: Self.file) else {
            continuation.resumeReturningInitialValue()
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        continuation.resume(returning: (try? decoder.decode([HistoryEntry].self, from: data)) ?? [])
    }

    func subscribe(context: LoadContext<[HistoryEntry]>, subscriber: SharedSubscriber<[HistoryEntry]>) -> SharedSubscription {
        SharedSubscription {}
    }

    func save(_ entries: [HistoryEntry], context saveContext: SaveContext, continuation: SaveContinuation) {
        guard context == .live else { continuation.resume(); return }
        let fm = FileManager.default
        if entries.isEmpty {
            try? fm.removeItem(at: Self.file)
            continuation.resume()
            return
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries) else {
            continuation.resume(throwing: CocoaError(.coderInvalidValue))
            return
        }
        try? fm.createDirectory(at: Self.directory, withIntermediateDirectories: true,
                                attributes: [.posixPermissions: 0o700])
        // Create the file private first, then write, so it is never readable by others.
        if !fm.fileExists(atPath: Self.file.path) {
            fm.createFile(atPath: Self.file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        do {
            try data.write(to: Self.file, options: .atomic)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.file.path)
            continuation.resume()
        } catch {
            continuation.resume(throwing: error)
        }
    }

    private static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Glance Translate", isDirectory: true)
    }
    private static var file: URL { directory.appendingPathComponent("history.json") }
}

extension SharedReaderKey where Self == HistoryKey {
    static var history: Self { HistoryKey() }
}

// MARK: - Changing the list

extension Array where Element == HistoryEntry {
    static let maxEntries = 200
    /// Very long texts are cut, so the file stays small.
    private static var maxCharacters: Int { 20_000 }

    /// Adds a translation (or moves it to the top if you translated the same text into the same language).
    /// Returns its id.
    mutating func record(source: String, result: String, language: String) -> UUID {
        let source = String(source.prefix(Self.maxCharacters))
        let result = String(result.prefix(Self.maxCharacters))
        removeAll { $0.source == source && $0.language == language }
        let entry = HistoryEntry(source: source, result: result, language: language)
        insert(entry, at: 0)
        if count > Self.maxEntries { removeLast(count - Self.maxEntries) }
        return entry.id
    }

    /// Keeps the entry in step when you rewrite a translation (Shorter, Formal…).
    mutating func update(id: UUID, result: String) {
        guard let i = firstIndex(where: { $0.id == id }) else { return }
        self[i].result = String(result.prefix(Self.maxCharacters))
    }
}
