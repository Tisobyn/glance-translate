import Foundation

struct HistoryEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var source: String
    var result: String
    /// The language of `result`.
    var language: String
}

/// Past translations, saved on this Mac between launches:
/// ~/Library/Application Support/Glance Translate/history.json (only your user account can read it).
/// Turn it off in Settings → History. Nothing is ever sent anywhere.
@MainActor
final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    /// Newest first.
    @Published private(set) var entries: [HistoryEntry] = []
    /// Shows an entry in the popup without translating again. Set by the app.
    var onOpen: (HistoryEntry) -> Void = { _ in }

    static let maxEntries = 200
    /// Very long texts are cut, so the file stays small.
    private static let maxCharacters = 20_000

    private let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Glance Translate", isDirectory: true)
    private var file: URL { dir.appendingPathComponent("history.json") }

    private init() {
        load()
    }

    /// Adds a translation (or moves it to the top if you translated the same text into the same language).
    /// Returns its id, or nil when history is switched off.
    @discardableResult
    func record(source: String, result: String, language: String) -> UUID? {
        guard Settings.shared.saveHistory else { return nil }
        let source = String(source.prefix(Self.maxCharacters))
        let result = String(result.prefix(Self.maxCharacters))
        entries.removeAll { $0.source == source && $0.language == language }
        let entry = HistoryEntry(source: source, result: result, language: language)
        entries.insert(entry, at: 0)
        if entries.count > Self.maxEntries { entries.removeLast(entries.count - Self.maxEntries) }
        save()
        return entry.id
    }

    /// Keeps the entry in step when you rewrite a translation (Shorter, Formal…).
    func update(id: UUID, result: String) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].result = String(result.prefix(Self.maxCharacters))
        save()
    }

    func delete(id: UUID) {
        entries.removeAll { $0.id == id }
        save()
    }

    func clear() {
        entries.removeAll()
        save()
    }

    // MARK: Saving

    private func load() {
        guard let data = try? Data(contentsOf: file) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        entries = (try? decoder.decode([HistoryEntry].self, from: data)) ?? []
    }

    private func save() {
        let fm = FileManager.default
        if entries.isEmpty { try? fm.removeItem(at: file); return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries) else { return }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Create the file private first, then write, so it is never readable by others.
        if !fm.fileExists(atPath: file.path) {
            fm.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        try? data.write(to: file, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
