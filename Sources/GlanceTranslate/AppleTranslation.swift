import AppKit
import SwiftUI
import Translation

/// Apple's built-in translation (macOS 15+): on this Mac, free, no key. It is not an AI model.
/// It only translates. It can't rewrite text (shorter, formal…), so those buttons are hidden for it.
enum AppleTranslation {
    static var isSupported: Bool {
        if #available(macOS 15.0, *) { return true }
        return false
    }

    /// Our language names (see `languages`) → language codes Apple Translation uses.
    private static let codes: [String: String] = [
        "English": "en", "Spanish": "es", "French": "fr", "German": "de", "Italian": "it",
        "Portuguese": "pt-BR", "Dutch": "nl", "Polish": "pl", "Czech": "cs", "Swedish": "sv",
        "Greek": "el", "Russian": "ru", "Ukrainian": "uk", "Uzbek": "uz", "Kazakh": "kk",
        "Kyrgyz": "ky", "Tajik": "tg", "Azerbaijani": "az", "Turkish": "tr", "Arabic": "ar",
        "Hebrew": "he", "Persian": "fa", "Hindi": "hi", "Bengali": "bn", "Urdu": "ur",
        "Chinese (Simplified)": "zh-Hans", "Chinese (Traditional)": "zh-Hant",
        "Japanese": "ja", "Korean": "ko", "Indonesian": "id", "Malay": "ms",
        "Vietnamese": "vi", "Thai": "th", "Filipino": "fil",
    ]

    static func code(for language: String) -> String? { codes[language] }

    static let languageSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension")!

    /// Streams the translation: each value is the whole text so far.
    static func stream(_ text: String, to language: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                do {
                    guard #available(macOS 15.0, *) else {
                        throw AIError.api("Apple Translation needs macOS 15 or later.")
                    }
                    try await TranslationHost.shared.translate(text, to: language) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One-shot version, used by "Test connection" in Settings.
    static func translate(_ text: String, to language: String) async throws -> String {
        var last = ""
        for try await partial in stream(text, to: language) { last = partial }
        return last
    }
}

// MARK: - Hidden host for the system translation session

/// Apple only hands out a translation session to a SwiftUI view (`.translationTask`), so we keep a
/// small window with one. It stays invisible while translating. It is shown only when the user
/// downloads languages, so the system's download sheet has a place to appear.
@available(macOS 15.0, *)
@MainActor
private final class TranslationHostModel: ObservableObject {
    @Published var configuration: TranslationSession.Configuration?
    var job: ((TranslationSession) async -> Void)?
}

@available(macOS 15.0, *)
private struct TranslationHostView: View {
    @ObservedObject var model: TranslationHostModel

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "character.bubble").font(.system(size: 28)).foregroundStyle(.secondary)
            Text("Getting Apple Translation ready…").font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .translationTask(model.configuration) { session in
            let job = await MainActor.run { () -> ((TranslationSession) async -> Void)? in
                let j = model.job
                model.job = nil
                return j
            }
            await job?(session)
        }
    }
}

@available(macOS 15.0, *)
@MainActor
final class TranslationHost {
    static let shared = TranslationHost()

    private let model = TranslationHostModel()
    private var window: NSWindow?
    /// Lets us end a job that never started when a newer one replaces it.
    private var cancelPending: (() -> Void)?

    // MARK: Translate

    func translate(_ text: String, to targetName: String, emit: @escaping (String) -> Void) async throws {
        guard let targetCode = AppleTranslation.code(for: targetName) else {
            throw AIError.api("Apple Translation doesn't support \(targetName). Choose another provider in Settings.")
        }
        let target = Locale.Language(identifier: targetCode)
        let source = LanguageDetector.detect(text)
            .flatMap { AppleTranslation.code(for: $0) }
            .map { Locale.Language(identifier: $0) }

        let availability = LanguageAvailability()
        let status: LanguageAvailability.Status
        if let source {
            status = await availability.status(from: source, to: target)
        } else {
            status = (try? await availability.status(for: text, to: target)) ?? .supported
        }
        switch status {
        case .unsupported:
            throw AIError.api("Apple Translation can't translate this text into \(targetName). Choose another provider in Settings.")
        case .supported:
            // Not downloaded. We never start a download by ourselves: the user picks languages in Settings.
            throw AIError.api("The languages for this translation are not downloaded yet. "
                              + "Open Settings → Translation → Apple Translation and download them.")
        default:
            break
        }

        // Keep the line breaks. Empty lines stay empty and are not sent.
        let lines = text.components(separatedBy: "\n")
        let requests = lines.enumerated().compactMap { index, line -> TranslationSession.Request? in
            line.trimmingCharacters(in: .whitespaces).isEmpty
                ? nil : TranslationSession.Request(sourceText: line, clientIdentifier: String(index))
        }
        guard !requests.isEmpty else { throw AIError.empty }

        var done: [Int: String] = [:]
        let render = {
            lines.indices.compactMap { i -> String? in
                if let t = done[i] { return t }
                return lines[i].trimmingCharacters(in: .whitespaces).isEmpty ? lines[i] : nil
            }.joined(separator: "\n")
        }

        try await run(source: source, target: target, visible: false) { session in
            for try await response in session.translate(batch: requests) {
                guard let id = response.clientIdentifier.flatMap(Int.init) else { continue }
                done[id] = response.targetText
                emit(render())
            }
        }
    }

    // MARK: Download

    /// Downloads the languages for a pair. The system shows its own download sheet.
    func download(from source: Locale.Language, to target: Locale.Language) async throws {
        try await run(source: source, target: target, visible: true) { session in
            try await session.prepareTranslation()
        }
    }

    // MARK: Session plumbing

    private func run(source: Locale.Language?, target: Locale.Language, visible: Bool,
                     work: @escaping (TranslationSession) async throws -> Void) async throws {
        showWindow(visible: visible)
        defer { hideWindow() }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                cancelPending?()
                var finished = false
                let finish: (Error?) -> Void = { error in
                    guard !finished else { return }
                    finished = true
                    if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                }
                cancelPending = { finish(CancellationError()) }
                model.job = { session in
                    do {
                        try await work(session)
                        finish(nil)
                    } catch {
                        finish(error)
                    }
                }
                // A new configuration starts the session. If it is the same as last time, ask for a rerun.
                let configuration = TranslationSession.Configuration(source: source, target: target)
                if model.configuration == configuration {
                    model.configuration?.invalidate()
                } else {
                    model.configuration = configuration
                }
            }
        } onCancel: {
            Task { @MainActor in
                self.cancelPending?()
                self.model.job = nil
            }
        }
    }

    private func showWindow(visible: Bool) {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 420),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.contentView = NSHostingView(rootView: TranslationHostView(model: model))
            w.isReleasedWhenClosed = false
            window = w
        }
        guard let window else { return }
        if visible {
            window.title = "Apple Translation"
            window.alphaValue = 1
            window.ignoresMouseEvents = false
            window.setContentSize(NSSize(width: 760, height: 420))
            window.center()
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        } else {
            // Invisible, but still "on screen" so SwiftUI runs the translation task.
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.setContentSize(NSSize(width: 1, height: 1))
            window.setFrameOrigin(NSPoint(x: 0, y: 0))
            window.orderFrontRegardless()
        }
    }

    private func hideWindow() {
        window?.orderOut(nil)
    }
}

// MARK: - Which languages are on this Mac

enum LanguageState: Equatable {
    case downloaded, notDownloaded, unavailable
}

/// What the Settings screen shows: the state of every language, and downloading.
/// macOS has no way for an app to delete a language, so removing is done in System Settings.
@MainActor
final class TranslationLanguages: ObservableObject {
    static let shared = TranslationLanguages()

    /// nil until the first check finishes.
    @Published private(set) var states: [String: LanguageState]?
    /// Languages waiting for or in the middle of a download.
    @Published private(set) var downloading: [String] = []
    @Published var message: String?

    /// English is the pivot: a language counts as downloaded when English → it works.
    /// For English itself we look at Spanish → English.
    private static let pivot = "English"
    private static let pivotPartner = "Spanish"

    func refresh() async {
        guard #available(macOS 15.0, *) else {
            states = Dictionary(uniqueKeysWithValues: languages.map { ($0.name, LanguageState.unavailable) })
            return
        }
        let availability = LanguageAvailability()
        var result: [String: LanguageState] = [:]
        for language in languages {
            guard let code = AppleTranslation.code(for: language.name) else { result[language.name] = .unavailable; continue }
            let partner = language.name == Self.pivot ? Self.pivotPartner : Self.pivot
            let from = Locale.Language(identifier: AppleTranslation.code(for: partner)!)
            switch await availability.status(from: from, to: Locale.Language(identifier: code)) {
            case .installed: result[language.name] = .downloaded
            case .supported: result[language.name] = .notDownloaded
            default: result[language.name] = .unavailable
            }
        }
        states = result
    }

    /// Downloads the chosen languages one after another. Each one opens the system download sheet.
    func download(_ names: [String]) async {
        guard #available(macOS 15.0, *), downloading.isEmpty else { return }
        downloading = names
        message = nil
        for name in names {
            guard let code = AppleTranslation.code(for: name) else { continue }
            let partner = name == Self.pivot ? Self.pivotPartner : Self.pivot
            do {
                try await TranslationHost.shared.download(
                    from: Locale.Language(identifier: AppleTranslation.code(for: partner)!),
                    to: Locale.Language(identifier: code))
            } catch {
                if !(error is CancellationError) { message = "Could not download \(name): \(error.localizedDescription)" }
                break
            }
            downloading.removeAll { $0 == name }
        }
        downloading = []
        await refresh()
    }
}
