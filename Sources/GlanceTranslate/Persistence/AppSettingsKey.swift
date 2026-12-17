import Dependencies
import Foundation
import Sharing

/// Saves `AppSettings` in UserDefaults under the same names as the earlier versions,
/// so nobody loses their settings when they update.
struct AppSettingsKey: SharedKey {
    var id: String { "AppSettings" }
    /// The real preferences in the app. Tests get their own, so they never touch yours.
    @Dependency(\.defaultAppStorage) private var defaults

    func load(context: LoadContext<AppSettings>, continuation: LoadContinuation<AppSettings>) {
        continuation.resume(returning: Self.read(from: defaults, fallback: context.initialValue))
    }

    func subscribe(context: LoadContext<AppSettings>, subscriber: SharedSubscriber<AppSettings>) -> SharedSubscription {
        SharedSubscription {}
    }

    func save(_ value: AppSettings, context: SaveContext, continuation: SaveContinuation) {
        Self.write(value, to: defaults)
        continuation.resume()
    }

    // MARK: UserDefaults

    static func read(from d: UserDefaults, fallback: AppSettings?) -> AppSettings {
        let base = fallback ?? .default
        var s = base
        s.provider = d.string(forKey: "provider").flatMap(Provider.init(rawValue:)) ?? base.provider
        s.lastAIProvider = d.string(forKey: "lastAIProvider").flatMap(Provider.init(rawValue:))
            .flatMap { $0 == .appleTranslate ? nil : $0 } ?? base.lastAIProvider
        s.targetLanguage = d.string(forKey: "targetLanguage") ?? base.targetLanguage
        s.recentLanguages = d.stringArray(forKey: "recentLanguages") ?? []
        s.fallbackLanguage = d.string(forKey: "fallbackLanguage") ?? base.fallbackLanguage
        s.popupFontSize = d.object(forKey: "popupFontSize") as? Double ?? base.popupFontSize
        s.popupPosition = d.string(forKey: "popupPosition").flatMap(PopupPosition.init(rawValue:)) ?? base.popupPosition
        s.systemPrompt = d.string(forKey: "systemPrompt") ?? base.systemPrompt
        s.prompts = d.dictionary(forKey: "prompts") as? [String: String] ?? [:]
        s.shortcut = d.data(forKey: "shortcut").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? base.shortcut
        s.screenshotShortcut = d.data(forKey: "screenshotShortcut")
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? base.screenshotShortcut
        s.doubleCopy = d.object(forKey: "doubleCopy") as? Bool ?? base.doubleCopy
        s.selectionButton = d.object(forKey: "selectionButton") as? Bool ?? base.selectionButton
        s.saveHistory = d.object(forKey: "saveHistory") as? Bool ?? base.saveHistory
        let savedGemini = d.string(forKey: "geminiModel")
        // Old builds defaulted to an alias; move those users to the new default.
        s.geminiModel = (savedGemini == nil || savedGemini == "gemini-flash-latest") ? Provider.gemini.defaultModel : savedGemini!
        s.claudeModel = d.string(forKey: "claudeModel") ?? base.claudeModel
        s.openaiModel = d.string(forKey: "openaiModel") ?? base.openaiModel
        s.localBaseURL = d.string(forKey: "localBaseURL") ?? base.localBaseURL
        s.localModel = d.string(forKey: "localModel") ?? base.localModel
        return s
    }

    /// Writes only what changed. A default the user never picked stays unsaved,
    /// so it can still follow the Mac (for example after a macOS update).
    static func write(_ s: AppSettings, to d: UserDefaults) {
        let old = read(from: d, fallback: .default)
        func put<T: Equatable>(_ path: KeyPath<AppSettings, T>, _ key: String, _ encode: (T) -> Any?) {
            guard s[keyPath: path] != old[keyPath: path] else { return }
            d.set(encode(s[keyPath: path]), forKey: key)
        }
        put(\.provider, "provider") { $0.rawValue }
        put(\.lastAIProvider, "lastAIProvider") { $0.rawValue }
        put(\.targetLanguage, "targetLanguage") { $0 }
        put(\.recentLanguages, "recentLanguages") { $0 }
        put(\.fallbackLanguage, "fallbackLanguage") { $0 }
        put(\.popupPosition, "popupPosition") { $0.rawValue }
        put(\.popupFontSize, "popupFontSize") { $0 }
        put(\.systemPrompt, "systemPrompt") { $0 }
        put(\.prompts, "prompts") { $0 }
        put(\.shortcut, "shortcut") { try? JSONEncoder().encode($0) }
        put(\.screenshotShortcut, "screenshotShortcut") { try? JSONEncoder().encode($0) }
        put(\.doubleCopy, "doubleCopy") { $0 }
        put(\.selectionButton, "selectionButton") { $0 }
        put(\.saveHistory, "saveHistory") { $0 }
        put(\.geminiModel, "geminiModel") { $0 }
        put(\.claudeModel, "claudeModel") { $0 }
        put(\.openaiModel, "openaiModel") { $0 }
        put(\.localBaseURL, "localBaseURL") { $0 }
        put(\.localModel, "localModel") { $0 }
    }
}

extension SharedReaderKey where Self == AppSettingsKey {
    static var appSettings: Self { AppSettingsKey() }
}
