import AppKit
import Carbon.HIToolbox
import ComposableArchitecture
import SwiftUI

// MARK: - AI pane

struct AIPane: View {
    let store: StoreOf<SettingsFeature>
    private var settings: AppSettings { store.settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader(title: "Translation", subtitle: "Choose how your text is translated.")

            HStack(spacing: 10) {
                EngineCard(icon: "character.bubble", color: .indigo, title: "Apple Translation",
                           tagline: "Not AI · on this Mac · free · translate only",
                           selected: settings.provider == .appleTranslate,
                           enabled: AppleTranslationSupport.isSupported) { store.send(.providerSelected(.appleTranslate)) }
                EngineCard(icon: "sparkles", color: .purple, title: "AI model",
                           tagline: "Translate, rewrite, explain · pick a provider",
                           selected: settings.provider != .appleTranslate,
                           enabled: true) { store.send(.providerSelected(settings.lastAIProvider)) }
            }
            .padding(.bottom, 22)

            if settings.provider == .appleTranslate {
                Card(title: "Languages") {
                    AppleTranslationSetup(store: store.scope(state: \.translation, action: \.translation))
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Provider.allCases.filter { $0 != .appleTranslate }) { p in
                        ProviderCard(provider: p, selected: settings.provider == p) { store.send(.providerSelected(p)) }
                    }
                }
                .padding(.bottom, 22)

                Card(title: "\(settings.provider.shortName) setup") {
                    switch settings.provider {
                    case .gemini, .claude, .openai: CloudSetup(store: store, provider: settings.provider).id(settings.provider)
                    case .apple: AppleSetup()
                    case .local: LocalSetup(store: store)
                    case .appleTranslate: EmptyView()
                    }
                }
            }

            Card(title: "Check") {
                TestConnectionRow(store: store).id(settings.provider)
            }
        }
    }
}

/// The first choice: Apple Translation (not AI) or an AI model.
struct EngineCard: View {
    let icon: String
    let color: Color
    let title: LocalizedStringResource
    let tagline: LocalizedStringResource
    let selected: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 9).fill(color.gradient))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(enabled ? tagline : "Needs macOS 15 or later")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary.opacity(0.4))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: selected ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

struct ProviderCard: View {
    let provider: Provider
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    private var icon: String {
        switch provider {
        case .gemini: return "sparkle"
        case .claude: return "asterisk"
        case .apple: return "apple.logo"
        case .appleTranslate: return "translate"
        case .local: return "desktopcomputer"
        case .openai: return "circle.hexagongrid.fill"
        }
    }
    private var color: Color {
        switch provider {
        case .gemini: return .blue
        case .claude: return .orange
        case .apple: return .pink
        case .appleTranslate: return .indigo
        case .local: return .green
        case .openai: return .teal
        }
    }
    private var tagline: String {
        switch provider {
        case .gemini: return String(localized: "Google cloud · needs API key")
        case .claude: return String(localized: "Anthropic cloud · needs API key")
        case .apple: return String(localized: "On this Mac · private · offline")
        case .appleTranslate: return String(localized: "On this Mac · no setup · translate only")
        case .local: return String(localized: "Ollama or LM Studio · private")
        case .openai: return String(localized: "OpenAI cloud · needs API key")
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 9).fill(color.gradient))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(provider.shortName).font(.system(size: 13, weight: .semibold))
                        if !Edition.isAppStore { // no price labels in the App Store (3.1.1)
                            switch provider {
                            case .gemini: Badge(text: "FREE + $", color: .green)
                            case .claude: Badge(text: "$", color: .orange)
                            case .openai: Badge(text: "$", color: .orange)
                            case .apple, .appleTranslate, .local: Badge(text: "FREE", color: .green)
                            }
                        }
                    }
                    Text(tagline).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary.opacity(0.4))
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: .black.opacity(hover ? 0.08 : 0), radius: 4, y: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: selected ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// API key with an explicit Save step and a clear "saved" state.
struct CloudSetup: View {
    let store: StoreOf<SettingsFeature>
    let provider: Provider
    @Shared(.appSettings) private var settings = AppSettings.default
    @State private var draft = ""
    @State private var editing = false
    @State private var justSaved = false
    private static let customTag = "__custom__"

    private var storedKey: String { store.apiKeys[provider] ?? "" }
    private var modelBinding: Binding<String> {
        switch provider {
        case .gemini: return Binding($settings.geminiModel)
        case .openai: return Binding($settings.openaiModel)
        default: return Binding($settings.claudeModel)
        }
    }
    private var pickerBinding: Binding<String> {
        Binding(
            get: {
                let m = modelBinding.wrappedValue
                return provider.models.contains { $0.id == m } ? m : Self.customTag
            },
            set: { modelBinding.wrappedValue = ($0 == Self.customTag) ? "" : $0 }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("API key").font(.system(size: 12, weight: .medium))
                .onAppear { store.send(.keysRequested) }
            if !storedKey.isEmpty && !editing {
                savedKeyRow
            } else {
                editKeyRow
            }
            if let warning = keyWarning(editing || storedKey.isEmpty ? draft : storedKey) {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
            if !Edition.isAppStore, let url = provider.keyURL {
                Link("Get a \(provider.shortName) API key →", destination: url).font(.system(size: 11))
            }
        }

        Divider()

        VStack(alignment: .leading, spacing: 6) {
            Text("Model").font(.system(size: 12, weight: .medium))
            HStack {
                Picker(selection: pickerBinding) {
                    if Edition.isAppStore {
                        ForEach(provider.models) { Text($0.label).tag($0.id) }
                    } else {
                        let free = provider.models.filter(\.free)
                        let paid = provider.models.filter { !$0.free }
                        if !free.isEmpty {
                            Section("Free tier") { ForEach(free) { Text($0.label).tag($0.id) } }
                        }
                        Section("Paid") { ForEach(paid) { Text($0.label).tag($0.id) } }
                    }
                    Divider()
                    Text("Custom model ID…").tag(Self.customTag)
                } label: { EmptyView() }
                .labelsHidden()
                .fixedSize()
                Spacer()
            }

            if pickerBinding.wrappedValue == Self.customTag {
                TextField("Model ID", text: modelBinding, prompt: Text(provider.defaultModel))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 320)
            }
            if !Edition.isAppStore {
                Text(provider == .gemini
                     ? String(localized: "(free) works with a free AI Studio key, within daily limits. ($) needs billing on.")
                     : provider == .openai
                     ? String(localized: "OpenAI is paid per use. Pick “Custom” to type any model ID.")
                     : String(localized: "Claude is paid per use. Haiku is the cheapest and fastest."))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var savedKeyRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill").foregroundStyle(.green)
            Text(masked(storedKey))
                .font(.system(size: 12, design: .monospaced))
            if justSaved {
                Label("Saved", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.green)
                    .transition(.opacity)
            } else {
                Text("Saved on this Mac").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Change") { draft = ""; editing = true }
            Button("Remove", role: .destructive) { store.send(.keyRemoved(provider)) }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.green.opacity(0.08)))
    }

    private var editKeyRow: some View {
        HStack(spacing: 8) {
            SecureField("", text: $draft, prompt: Text("Paste your \(provider.shortName) API key"))
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            Button("Paste") {
                draft = NSPasteboard.general.string(forType: .string)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
            if editing {
                Button("Cancel") { editing = false; draft = "" }
            }
            Button("Save", action: save)
                .buttonStyle(.borderedProminent)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func save() {
        let key = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        store.send(.keySaved(provider, key))
        draft = ""
        editing = false
        withAnimation { justSaved = true }
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            withAnimation { justSaved = false }
        }
    }

    /// Catches the common mistake of pasting the wrong clipboard text.
    private func keyWarning(_ key: String) -> String? {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { return nil }
        let prefix = provider == .gemini ? "AIza" : provider == .openai ? "sk-" : "sk-ant-"
        if k.contains(" ") || !k.hasPrefix(prefix) {
            return String(localized: "This doesn't look like a \(provider.shortName) key. They start with “\(prefix)”.")
        }
        return nil
    }

    private func masked(_ key: String) -> String {
        guard key.count > 10 else { return String(repeating: "•", count: key.count) }
        return "\(key.prefix(4))••••••••\(key.suffix(4))"
    }
}

struct AppleSetup: View {
    @Dependency(\.aiClient) var aiClient

    var body: some View {
        let reason = aiClient.appleUnavailableReason()
        HStack(spacing: 10) {
            Image(systemName: reason == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 18))
                .foregroundStyle(reason == nil ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(reason ?? String(localized: "Apple on-device model is ready"))
                    .font(.system(size: 13, weight: .medium))
                Text("No key, no internet. Your text never leaves this Mac. Quality is lower than cloud models.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Choose which languages to download for Apple Translation. Nothing downloads until you press the button.
struct AppleTranslationSetup: View {
    let store: StoreOf<TranslationLanguagesFeature>

    var body: some View {
        if !AppleTranslationSupport.isSupported {
            Label("Apple Translation needs macOS 15 or later.", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.orange)
        } else {
            content
                .onAppear { store.send(.onAppear) }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Pick the languages you need, then download them. They work offline and stay on this Mac. Nothing is downloaded until you press Download. It translates only: for Shorter, Formal and the other rewrite buttons, use an AI model."))
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(languages) { language in
                        row(language)
                        Divider()
                    }
                }
            }
            .frame(height: 260)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.03)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))

            HStack(spacing: 8) {
                Button(store.downloading.isEmpty ? String(localized: "Download selected (\(store.selected.count))") : String(localized: "Downloading…")) {
                    store.send(.downloadTapped)
                }
                .disabled(store.selected.isEmpty || !store.downloading.isEmpty)
                Button("Select all") { store.send(.selectAllTapped) }
                    .disabled(store.notDownloaded.isEmpty || !store.downloading.isEmpty)
                Button("Clear") { store.send(.clearTapped) }
                    .disabled(store.selected.isEmpty)
                Spacer()
                Button("Remove languages…") { store.send(.removeTapped) }
                    .help("macOS removes languages in System Settings → General → Language & Region → Translation Languages")
            }
            .controlSize(.small)

            if let message = store.message {
                Text(message).font(.system(size: 11)).foregroundStyle(.orange)
            }
            Text(String(localized: "To remove languages, open System Settings → General → Language & Region → Translation Languages. macOS does not let apps remove them."))
                .font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }

    private func row(_ language: Language) -> some View {
        let state = store.states?[language.name]
        let isDownloading = store.downloading.contains(language.name)
        return HStack(spacing: 10) {
            if state == .notDownloaded && !isDownloading {
                Toggle("", isOn: Binding(
                    get: { store.selected.contains(language.name) },
                    set: { _ in store.send(.toggled(language.name)) }))
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(!store.downloading.isEmpty)
            } else {
                Color.clear.frame(width: 16, height: 16)
            }
            Text(language.flag)
            Text(language.name).font(.system(size: 12, weight: .medium))
            Text(language.native).font(.system(size: 11)).foregroundStyle(.secondary)
            Spacer()
            if isDownloading {
                ProgressView().controlSize(.small)
                Text("Downloading…").font(.system(size: 11)).foregroundStyle(.secondary)
            } else {
                switch state {
                case nil:
                    Text("Checking…").font(.system(size: 11)).foregroundStyle(.secondary)
                case .downloaded:
                    Label("Downloaded", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11)).foregroundStyle(.green)
                case .notDownloaded:
                    Text("Not downloaded").font(.system(size: 11)).foregroundStyle(.secondary)
                case .unavailable:
                    Text("Not available").font(.system(size: 11)).foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { store.send(.toggled(language.name)) }
    }
}

struct LocalSetup: View {
    let store: StoreOf<SettingsFeature>
    @Shared(.appSettings) private var settings = AppSettings.default

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Server").font(.system(size: 12, weight: .medium))
                Spacer()
                Button("Ollama") { store.send(.localServerChanged("http://localhost:11434/v1")); reload() }
                Button("LM Studio") { store.send(.localServerChanged("http://localhost:1234/v1")); reload() }
            }
            .controlSize(.small)
            TextField("", text: Binding($settings.localBaseURL), prompt: Text(AppSettings.defaultLocalURL))
                .textFieldStyle(.roundedBorder)
                .onSubmit(reload)
        }

        VStack(alignment: .leading, spacing: 6) {
            Text("Model").font(.system(size: 12, weight: .medium))
            HStack {
                Picker("", selection: Binding($settings.localModel)) {
                    Text("First available").tag("")
                    ForEach(store.local.models, id: \.self) { Text($0).tag($0) }
                    if !settings.localModel.isEmpty && !store.local.models.contains(settings.localModel) {
                        Text(settings.localModel).tag(settings.localModel)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 320)
                Button(action: reload) {
                    if store.local.isLoading { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") }
                }
                .help("Reload models from the server")
            }
            if let status = store.local.status {
                Text(status).font(.system(size: 11)).foregroundStyle(.orange)
            }
            if !Edition.isAppStore {
                Link("Get Ollama →", destination: URL(string: "https://ollama.com")!).font(.system(size: 11))
            }
        }
        .onAppear(perform: reload)
    }

    private func reload() { store.send(.localModelsRequested) }
}

/// Sends a tiny real request so the user can see the setup works.
struct TestConnectionRow: View {
    let store: StoreOf<SettingsFeature>

    private var settings: AppSettings { store.settings }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                store.send(.testTapped)
            } label: {
                Label("Test connection", systemImage: "bolt.fill")
            }
            .controlSize(.large)
            .disabled(store.test == .running)

            Group {
                switch store.test {
                case .idle:
                    Text(String(localized: "Sends “Hello! How are you today?” to \(settings.provider.displayName(for: settings.currentModel))."))
                        .foregroundStyle(.secondary)
                case .running:
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(String(localized: "Asking \(settings.provider.shortName)…")).foregroundStyle(.secondary)
                    }
                case .ok(let text, let seconds):
                    VStack(alignment: .leading, spacing: 3) {
                        Label("Working · \(String(format: "%.1f", seconds))s", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.system(size: 12, weight: .semibold))
                        Text(text).lineLimit(3).textSelection(.enabled)
                    }
                case .failed(let message):
                    VStack(alignment: .leading, spacing: 3) {
                        Label("Not working", systemImage: "xmark.octagon.fill")
                            .foregroundStyle(.red)
                            .font(.system(size: 12, weight: .semibold))
                        Text(message).lineLimit(4).textSelection(.enabled)
                    }
                }
            }
            .font(.system(size: 12))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: settings.currentModel) { _, _ in store.send(.testReset) }
    }
}
