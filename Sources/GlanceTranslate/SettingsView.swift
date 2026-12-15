import Carbon.HIToolbox
import Combine
import ServiceManagement
import SwiftUI

// MARK: - Shell

enum SettingsPane: String, CaseIterable, Identifiable {
    case ai, languages, prompts, history, general
    var id: String { rawValue }

    var title: String {
        switch self {
        case .ai: return L("Translation")
        case .languages: return L("Languages")
        case .prompts: return L("Prompts")
        case .history: return L("History")
        case .general: return L("General")
        }
    }

    var icon: String {
        switch self {
        case .ai: return "character.bubble"
        case .languages: return "globe"
        case .prompts: return "text.quote"
        case .history: return "clock.arrow.circlepath"
        case .general: return "gearshape"
        }
    }

    var tint: Color {
        switch self {
        case .ai: return .purple
        case .languages: return .blue
        case .prompts: return .orange
        case .history: return .teal
        case .general: return .gray
        }
    }
}

/// Lets the app open Settings on a specific page.
final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()
    @Published var pane: SettingsPane = .ai
}

struct SettingsView: View {
    @ObservedObject private var nav = SettingsNavigation.shared
    private var pane: SettingsPane { nav.pane }

    init(initialPane: SettingsPane? = nil) {
        if let initialPane { SettingsNavigation.shared.pane = initialPane }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            ScrollView {
                Group {
                    switch pane {
                    case .ai: AIPane()
                    case .languages: LanguagesPane()
                    case .prompts: PromptsPane()
                    case .history: HistoryPane()
                    case .general: GeneralPane()
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 44)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 760, height: 580)
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Image(systemName: "character.bubble.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.tint)
                Text("Glance Translate").font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 10)
            .padding(.top, 44)
            .padding(.bottom, 14)

            ForEach(SettingsPane.allCases) { p in
                SidebarRow(pane: p, selected: pane == p) { nav.pane = p }
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .frame(width: 200)
        .background(VisualEffectSidebar())
    }
}

private struct SidebarRow: View {
    let pane: SettingsPane
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: pane.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6).fill(pane.tint.gradient))
                Text(pane.title).font(.system(size: 13))
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(selected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(hover ? 0.06 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

private struct VisualEffectSidebar: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .sidebar
        v.blendingMode = .behindWindow
        v.state = .followsWindowActiveState
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

// MARK: - Building blocks

private struct PaneHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L(title)).font(.system(size: 22, weight: .bold))
            Text(L(subtitle)).font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .padding(.bottom, 18)
    }
}

private struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(L(title).uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 12) { content }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
        }
        .padding(.bottom, 18)
    }
}

private struct Badge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(L(text))
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

// MARK: - AI pane

private struct AIPane: View {
    @ObservedObject var settings = Settings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader(title: "Translation", subtitle: "Choose how your text is translated.")

            HStack(spacing: 10) {
                EngineCard(icon: "character.bubble", color: .indigo, title: "Apple Translation",
                           tagline: "Not AI · on this Mac · free · translate only",
                           selected: settings.provider == .appleTranslate,
                           enabled: AppleTranslation.isSupported) { settings.provider = .appleTranslate }
                EngineCard(icon: "sparkles", color: .purple, title: "AI model",
                           tagline: "Translate, rewrite, explain · pick a provider",
                           selected: settings.provider != .appleTranslate,
                           enabled: true) { settings.provider = settings.lastAIProvider }
            }
            .padding(.bottom, 22)

            if settings.provider == .appleTranslate {
                Card(title: "Languages") { AppleTranslationSetup() }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Provider.allCases.filter { $0 != .appleTranslate }) { p in
                        ProviderCard(provider: p, selected: settings.provider == p) { settings.provider = p }
                    }
                }
                .padding(.bottom, 22)

                Card(title: Lf("%@ setup", settings.provider.shortName)) {
                    switch settings.provider {
                    case .gemini, .claude, .openai: CloudSetup(provider: settings.provider).id(settings.provider)
                    case .apple: AppleSetup()
                    case .local: LocalSetup()
                    case .appleTranslate: EmptyView()
                    }
                }
            }

            Card(title: "Check") {
                TestConnectionRow().id(settings.provider)
            }
        }
    }
}

/// The first choice: Apple Translation (not AI) or an AI model.
private struct EngineCard: View {
    let icon: String
    let color: Color
    let title: String
    let tagline: String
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
                    Text(L(title)).font(.system(size: 13, weight: .semibold))
                    Text(L(enabled ? tagline : "Needs macOS 15 or later"))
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

private struct ProviderCard: View {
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
        case .gemini: return L("Google cloud · needs API key")
        case .claude: return L("Anthropic cloud · needs API key")
        case .apple: return L("On this Mac · private · offline")
        case .appleTranslate: return L("On this Mac · no setup · translate only")
        case .local: return L("Ollama or LM Studio · private")
        case .openai: return L("OpenAI cloud · needs API key")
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
                        switch provider {
                        case .gemini: Badge(text: "FREE + $", color: .green)
                        case .claude: Badge(text: "$", color: .orange)
                        case .openai: Badge(text: "$", color: .orange)
                        case .apple, .appleTranslate, .local: Badge(text: "FREE", color: .green)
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
private struct CloudSetup: View {
    let provider: Provider
    @ObservedObject var settings = Settings.shared
    @State private var draft = ""
    @State private var editing = false
    @State private var justSaved = false
    private static let customTag = "__custom__"

    private var storedKey: Binding<String> {
        switch provider {
        case .gemini: return $settings.geminiKey
        case .openai: return $settings.openaiKey
        default: return $settings.claudeKey
        }
    }
    private var modelBinding: Binding<String> {
        switch provider {
        case .gemini: return $settings.geminiModel
        case .openai: return $settings.openaiModel
        default: return $settings.claudeModel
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
                .onAppear { settings.loadKeys() }
            if !storedKey.wrappedValue.isEmpty && !editing {
                savedKeyRow
            } else {
                editKeyRow
            }
            if let warning = keyWarning(editing || storedKey.wrappedValue.isEmpty ? draft : storedKey.wrappedValue) {
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
            if let url = provider.keyURL {
                Link("Get a \(provider.shortName) API key →", destination: url).font(.system(size: 11))
            }
        }

        Divider()

        VStack(alignment: .leading, spacing: 6) {
            Text("Model").font(.system(size: 12, weight: .medium))
            HStack {
                Picker(selection: pickerBinding) {
                    let free = provider.models.filter(\.free)
                    let paid = provider.models.filter { !$0.free }
                    if !free.isEmpty {
                        Section("Free tier") { ForEach(free) { Text($0.label).tag($0.id) } }
                    }
                    Section("Paid") { ForEach(paid) { Text($0.label).tag($0.id) } }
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
            Text(provider == .gemini
                 ? L("(free) works with a free AI Studio key, within daily limits. ($) needs billing on.")
                 : provider == .openai
                 ? L("OpenAI is paid per use. Pick “Custom” to type any model ID.")
                 : L("Claude is paid per use. Haiku is the cheapest and fastest."))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private var savedKeyRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill").foregroundStyle(.green)
            Text(masked(storedKey.wrappedValue))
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
            Button("Remove", role: .destructive) { storedKey.wrappedValue = "" }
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
        storedKey.wrappedValue = key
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
            return Lf("This doesn't look like a %@ key. They start with “%@”.", provider.shortName, prefix)
        }
        return nil
    }

    private func masked(_ key: String) -> String {
        guard key.count > 10 else { return String(repeating: "•", count: key.count) }
        return "\(key.prefix(4))••••••••\(key.suffix(4))"
    }
}

private struct AppleSetup: View {
    var body: some View {
        let reason = AIClient.appleUnavailableReason()
        HStack(spacing: 10) {
            Image(systemName: reason == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 18))
                .foregroundStyle(reason == nil ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(reason ?? L("Apple on-device model is ready"))
                    .font(.system(size: 13, weight: .medium))
                Text("No key, no internet. Your text never leaves this Mac. Quality is lower than cloud models.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Choose which languages to download for Apple Translation. Nothing downloads until you press the button.
private struct AppleTranslationSetup: View {
    @ObservedObject var langs = TranslationLanguages.shared
    @State private var selected: Set<String> = []

    var body: some View {
        if !AppleTranslation.isSupported {
            Label("Apple Translation needs macOS 15 or later.", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.orange)
        } else {
            content
                .task { await langs.refresh() }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Pick the languages you need, then download them. They work offline and stay on this Mac. Nothing is downloaded until you press Download. It translates only: for Shorter, Formal and the other rewrite buttons, use an AI model."))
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
                Button(langs.downloading.isEmpty ? Lf("Download selected (%lld)", selected.count) : L("Downloading…")) {
                    let names = languages.map(\.name).filter { selected.contains($0) }
                    selected.removeAll()
                    Task { await langs.download(names) }
                }
                .disabled(selected.isEmpty || !langs.downloading.isEmpty)
                Button("Select all") { selected = Set(notDownloaded) }
                    .disabled(notDownloaded.isEmpty || !langs.downloading.isEmpty)
                Button("Clear") { selected.removeAll() }
                    .disabled(selected.isEmpty)
                Spacer()
                Button("Remove languages…") { NSWorkspace.shared.open(AppleTranslation.languageSettingsURL) }
                    .help("macOS removes languages in System Settings → General → Language & Region → Translation Languages")
            }
            .controlSize(.small)

            if let message = langs.message {
                Text(message).font(.system(size: 11)).foregroundStyle(.orange)
            }
            Text(L("To remove languages, open System Settings → General → Language & Region → Translation Languages. macOS does not let apps remove them."))
                .font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }

    private var notDownloaded: [String] {
        languages.map(\.name).filter { langs.states?[$0] == .notDownloaded }
    }

    private func row(_ language: Language) -> some View {
        let state = langs.states?[language.name]
        let isDownloading = langs.downloading.contains(language.name)
        return HStack(spacing: 10) {
            if state == .notDownloaded && !isDownloading {
                Toggle("", isOn: Binding(
                    get: { selected.contains(language.name) },
                    set: { on in if on { selected.insert(language.name) } else { selected.remove(language.name) } }))
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(!langs.downloading.isEmpty)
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
        .onTapGesture {
            guard state == .notDownloaded, langs.downloading.isEmpty else { return }
            if selected.contains(language.name) { selected.remove(language.name) } else { selected.insert(language.name) }
        }
    }
}

private struct LocalSetup: View {
    @ObservedObject var settings = Settings.shared
    @State private var models: [String] = []
    @State private var status: String?
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Server").font(.system(size: 12, weight: .medium))
                Spacer()
                Button("Ollama") { settings.localBaseURL = "http://localhost:11434/v1"; reload() }
                Button("LM Studio") { settings.localBaseURL = "http://localhost:1234/v1"; reload() }
            }
            .controlSize(.small)
            TextField("", text: $settings.localBaseURL, prompt: Text(Settings.defaultLocalURL))
                .textFieldStyle(.roundedBorder)
                .onSubmit(reload)
        }

        VStack(alignment: .leading, spacing: 6) {
            Text("Model").font(.system(size: 12, weight: .medium))
            HStack {
                Picker("", selection: $settings.localModel) {
                    Text("First available").tag("")
                    ForEach(models, id: \.self) { Text($0).tag($0) }
                    if !settings.localModel.isEmpty && !models.contains(settings.localModel) {
                        Text(settings.localModel).tag(settings.localModel)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 320)
                Button(action: reload) {
                    if loading { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") }
                }
                .help("Reload models from the server")
            }
            if let status {
                Text(status).font(.system(size: 11)).foregroundStyle(.orange)
            }
            Link("Get Ollama →", destination: URL(string: "https://ollama.com")!).font(.system(size: 11))
        }
        .task { await load() }
    }

    private func reload() { Task { await load() } }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            models = try await AIClient.localModels(baseURL: settings.localBaseURL)
            status = models.isEmpty ? L("Server is running but has no models. Run `ollama pull gemma3`.") : nil
        } catch {
            models = []
            status = L("Can't reach the server. Start Ollama or LM Studio, then press reload.")
        }
    }
}

/// Sends a tiny real request so the user can see the setup works.
private struct TestConnectionRow: View {
    @ObservedObject var settings = Settings.shared

    enum Status: Equatable {
        case idle, running
        case ok(text: String, seconds: Double)
        case failed(String)
    }
    @State private var status: Status = .idle

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                Task { await run() }
            } label: {
                Label("Test connection", systemImage: "bolt.fill")
            }
            .controlSize(.large)
            .disabled(status == .running)

            Group {
                switch status {
                case .idle:
                    Text(Lf("Sends “Hello! How are you today?” to %@.", settings.provider.displayName(for: settings.currentModel)))
                        .foregroundStyle(.secondary)
                case .running:
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(Lf("Asking %@…", settings.provider.shortName)).foregroundStyle(.secondary)
                    }
                case .ok(let text, let seconds):
                    VStack(alignment: .leading, spacing: 3) {
                        Label(Lf("Working · %.1fs", seconds), systemImage: "checkmark.circle.fill")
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
        .onChange(of: settings.currentModel) { _, _ in status = .idle }
    }

    @MainActor
    private func run() async {
        status = .running
        let start = Date()
        do {
            let text: String
            if settings.provider == .appleTranslate {
                let target = settings.targetLanguage == "English" ? "Spanish" : settings.targetLanguage
                text = try await AppleTranslation.translate("Hello! How are you today?", to: target)
            } else {
                let prompt = PromptAction.translate.prompt(text: "Hello! How are you today?", language: settings.targetLanguage)
                text = try await AIClient.generate(prompt)
            }
            status = .ok(text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                         seconds: Date().timeIntervalSince(start))
        } catch {
            status = .failed(error.localizedDescription)
        }
    }
}

// MARK: - Languages pane

private struct LanguagesPane: View {
    @ObservedObject var settings = Settings.shared
    @State private var search = ""

    private var filtered: [Language] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return languages }
        return languages.filter { $0.name.lowercased().contains(q) || $0.native.lowercased().contains(q) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader(title: "Languages", subtitle: "Pick the language you want to read. You can also switch it in the popup.")

            Card(title: "Translate into") {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search languages", text: $search).textFieldStyle(.plain)
                    if !search.isEmpty {
                        Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                    ForEach(filtered) { lang in
                        LanguageTile(language: lang, selected: settings.targetLanguage == lang.name) {
                            settings.targetLanguage = lang.name
                        }
                    }
                }
                if filtered.isEmpty {
                    Text(Lf("No language matches “%@”.", search)).foregroundStyle(.secondary).font(.system(size: 12))
                }
            }

            Card(title: Lf("When text is already in %@", settings.targetLanguage)) {
                HStack {
                    Text("Translate it into")
                    Picker("", selection: $settings.fallbackLanguage) {
                        ForEach(languages) { Text("\($0.flag)  \($0.name)").tag($0.name) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 220)
                    Spacer()
                }
                Text(Lf("Handy if you read two languages: select English to get %1$@, select %1$@ to get %2$@.", settings.targetLanguage, settings.fallbackLanguage))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct LanguageTile: View {
    let language: Language
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(language.flag).font(.system(size: 20))
                VStack(alignment: .leading, spacing: 1) {
                    Text(language.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Text(language.native).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(hover ? 0.06 : 0.025))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Prompts pane

private struct HistoryPane: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var store = HistoryStore.shared
    @State private var search = ""
    @State private var confirmClear = false

    private var shown: [HistoryEntry] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.entries }
        return store.entries.filter {
            $0.source.localizedCaseInsensitiveContains(q) || $0.result.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader(title: "History", subtitle: Lf("Your last %lld translations, saved on this Mac.", HistoryStore.maxEntries))

            Card {
                OptionRow(icon: "clock.arrow.circlepath", color: .teal,
                          title: "Save translation history",
                          detail: "Kept only on this Mac in a private file. Never sent anywhere. Turn off to stop saving.",
                          isOn: $settings.saveHistory)
            }

            if store.entries.isEmpty {
                Card {
                    Text(settings.saveHistory ? L("Nothing here yet. Translations you make will show up here.")
                                              : L("History is off. Turn it on to keep your translations."))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 8) {
                    TextField("Search", text: $search)
                        .textFieldStyle(.roundedBorder)
                    Button("Clear All…", role: .destructive) { confirmClear = true }
                }
                .padding(.bottom, 12)
                .confirmationDialog("Delete all saved translations?", isPresented: $confirmClear) {
                    Button("Delete All", role: .destructive) { store.clear() }
                }

                if shown.isEmpty {
                    Text("No matches.").font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(shown) { entry in HistoryRow(entry: entry) }
                    }
                }
            }
        }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry
    @State private var hover = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("\(flag(for: entry.language))  \(entry.language)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(entry.date.formatted(.relative(presentation: .named)))
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Spacer()
                IconButton(systemName: copied ? "checkmark" : "doc.on.doc", help: "Copy translation") {
                    RichText.write(entry.result, to: NSPasteboard.general)
                    copied = true
                    Task { try? await Task.sleep(nanoseconds: 1_200_000_000); copied = false }
                }
                IconButton(systemName: "arrow.up.forward.square", help: "Open in popup") {
                    HistoryStore.shared.onOpen(entry)
                }
                IconButton(systemName: "trash", help: "Delete") {
                    HistoryStore.shared.delete(id: entry.id)
                }
            }
            Text(RichText.display(entry.source))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Text(RichText.display(entry.result))
                .font(.system(size: 13))
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(hover ? 0.18 : 0.08)))
        .onHover { hover = $0 }
        .textSelection(.enabled)
    }
}

private struct PromptsPane: View {
    @ObservedObject var settings = Settings.shared
    @State private var action: PromptAction = .translate

    private var templateBinding: Binding<String> {
        Binding(
            get: { settings.template(for: action) },
            set: { settings.prompts[action.rawValue] = $0 }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader(title: "Prompts", subtitle: "The exact instructions sent to the AI. Edit them to change its style.")

            Card(title: "Rules for every request") {
                PromptEditor(text: $settings.systemPrompt, height: 70)
                HStack {
                    Text("Applies to all buttons.").font(.system(size: 11)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset to default") { settings.systemPrompt = AIClient.defaultSystemPrompt }
                        .controlSize(.small)
                        .disabled(settings.systemPrompt == AIClient.defaultSystemPrompt)
                }
            }

            Card(title: "Button prompts") {
                Picker("", selection: $action) {
                    ForEach(PromptAction.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                PromptEditor(text: templateBinding, height: 110)

                HStack(spacing: 6) {
                    Text("Placeholders:").font(.system(size: 11)).foregroundStyle(.secondary)
                    ForEach(["{language}", "{fallback}", "{text}"], id: \.self) { token in
                        Text(token)
                            .font(.system(size: 11, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.07)))
                    }
                    Spacer()
                    Button("Reset to default") { settings.prompts[action.rawValue] = nil }
                        .controlSize(.small)
                        .disabled(settings.prompts[action.rawValue] == nil)
                }
            }
        }
    }
}

private struct PromptEditor: View {
    @Binding var text: String
    let height: CGFloat

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: 12, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(6)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
    }
}

// MARK: - General pane

private struct GeneralPane: View {
    @ObservedObject var settings = Settings.shared
    @State private var trusted = TextIO.isTrusted(prompt: false)
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader(title: "General", subtitle: "How to use the app, shortcut and permissions.")

            if !trusted {
                HStack(spacing: 14) {
                    Image(systemName: "hand.raised.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.gradient))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("One step left: allow Accessibility")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Glance Translate needs it to read the text you select and paste translations back. Click the button, then turn on Glance Translate in the list.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button("Grant Access", action: requestAccess)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.1)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.orange.opacity(0.35)))
                .padding(.bottom, 20)
            }

            Card(title: "How to translate") {
                Step(number: 1, title: "Select text", detail: "In any app — Safari, Chrome, Notes, Mail, PDFs…")
                Step(number: 2, title: "Start translating — any of these:",
                     detail: howToDetail)
                Step(number: 3, title: "Use the popup",
                     detail: Edition.isAppStore ? "Shorter, Simpler, Formal… · Esc closes."
                                                : "Shorter, Simpler, Formal… · ⌘↩ replaces the selected text · Esc closes.")
            }

            Card(title: "Ways to translate") {
                if !Edition.isAppStore {
                OptionRow(icon: "cursorarrow.click.2", color: .blue,
                          title: "Translate button after selecting",
                          detail: "A small button appears next to selected text. Click it to translate.",
                          isOn: $settings.selectionButton)
                Divider()
                OptionRow(icon: "command", color: .purple,
                          title: "Press ⌘C twice",
                          detail: "Copy the text, then press ⌘C again quickly.",
                          isOn: $settings.doubleCopy)
                Divider()
                }
                HStack(spacing: 12) {
                    OptionIcon(icon: "keyboard", color: .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keyboard shortcut").font(.system(size: 13, weight: .medium))
                        Text("Click the box and press the keys you want.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorder(shortcut: $settings.shortcut)
                }
                HStack(spacing: 6) {
                    Spacer()
                    Text("Quick picks:").font(.system(size: 11)).foregroundStyle(.secondary)
                    ForEach(Shortcut.presets, id: \.display) { preset in
                        Button(preset.display) { settings.shortcut = preset }
                            .controlSize(.small)
                            .disabled(settings.shortcut == preset)
                    }
                }
                Divider()
                HStack(spacing: 12) {
                    OptionIcon(icon: "viewfinder", color: .blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Translate a screenshot").font(.system(size: 13, weight: .medium))
                        Text("Press the keys, drag a box around any text on the screen (images, videos, PDFs). Needs Screen Recording permission.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorder(shortcut: $settings.screenshotShortcut, manager: .screenshot)
                }
                Divider()
                HStack(spacing: 12) {
                    OptionIcon(icon: "contextualmenu.and.cursorarrow", color: .green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Right-click menu").font(.system(size: 13, weight: .medium))
                        Text("Right-click selected text → Services → Translate with Glance Translate. Always on.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }

            Card(title: "Popup") {
                HStack {
                    Text("Where the popup opens")
                    Spacer()
                    Picker("", selection: $settings.popupPosition) {
                        ForEach(PopupPosition.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                Text("You can always drag the popup anywhere by its background.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Card(title: "Startup") {
                Toggle("Open at login", isOn: $launchAtLogin)
                    .toggleStyle(.switch)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            }

            Card(title: "About") {
                HStack(spacing: 16) {
                    Link("Privacy Policy", destination: URL(string: "https://github.com/Tisobyn/glance-translate/blob/main/PRIVACY.md")!)
                    Link("Terms of Use", destination: URL(string: "https://github.com/Tisobyn/glance-translate/blob/main/TERMS.md")!)
                    Spacer()
                    Text(Lf("Version %@", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .font(.system(size: 12))
            }

            #if !APPSTORE
            UpdatesCard()

            Card(title: "Permissions") {
                HStack(spacing: 10) {
                    Image(systemName: trusted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(trusted ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trusted ? L("Accessibility access granted") : L("Accessibility access needed"))
                            .font(.system(size: 13, weight: .medium))
                        Text("Lets the app read your selected text and paste the result back.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !trusted {
                        Button("Grant Access", action: requestAccess)
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            #endif
        }
        .onReceive(timer) { _ in trusted = TextIO.isTrusted(prompt: false) }
    }
}

#if !APPSTORE
private struct UpdatesCard: View {
    @ObservedObject var updater = Updater.shared

    var body: some View {
        Card(title: "Updates") {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L(title)).font(.system(size: 13, weight: .medium))
                    Text(L(detail))
                        .font(.system(size: 11))
                        .foregroundStyle(isError ? Color.red : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                actions
            }
            if case .downloading(let progress) = updater.state {
                ProgressView(value: progress)
            }
            if let release = updater.available, !release.notes.isEmpty {
                ScrollView {
                    Text(RichText.display(release.notes))
                        .font(.system(size: 11))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 90)
            }
            Divider()
            Toggle("Check for updates automatically", isOn: $updater.autoCheck)
                .toggleStyle(.switch)
        }
    }

    private var isError: Bool {
        if case .failed = updater.state { return true }
        return false
    }

    private var title: String {
        switch updater.state {
        case .available(let r): return Lf("Version %@ is available", r.version)
        case .downloading: return L("Downloading update…")
        case .installing: return L("Installing… the app will restart")
        default: return Lf("Glance Translate %@", updater.currentVersion)
        }
    }

    private var detail: String {
        switch updater.state {
        case .checking: return L("Checking…")
        case .upToDate: return L("You have the latest version.")
        case .available: return Lf("You have %@.", updater.currentVersion)
        case .failed(let msg): return msg
        case .downloading(let p): return "\(Int(p * 100))%"
        case .installing: return L("Replacing the app.")
        case .idle:
            if let last = updater.lastChecked {
                return Lf("Last checked %@.", last.formatted(.relative(presentation: .named)))
            }
            return L("Not checked yet.")
        }
    }

    @ViewBuilder private var actions: some View {
        switch updater.state {
        case .available(let r):
            Button("Release Notes") { NSWorkspace.shared.open(r.pageURL) }
            Button("Install & Restart") { Task { await updater.install() } }
                .buttonStyle(.borderedProminent)
        case .checking, .downloading, .installing:
            ProgressView().controlSize(.small)
        default:
            Button("Check Now") { Task { await updater.check() } }
        }
    }
}

#endif

private extension GeneralPane {
    /// The only place the app asks macOS for Accessibility — and only when the user clicks.
    func requestAccess() {
        _ = TextIO.isTrusted(prompt: true)
        NSWorkspace.shared.open(URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    var howToDetail: String {
        var ways: [String] = []
        if Edition.isAppStore {
            ways.append(Lf("copy the text, then press %@", settings.shortcut.display))
            ways.append(L("right-click → Services → Translate with Glance Translate"))
            return ways.joined(separator: " · ")
        }
        if settings.selectionButton { ways.append(L("click the Translate button")) }
        if settings.doubleCopy { ways.append(L("press ⌘C twice")) }
        ways.append(Lf("press %@", settings.shortcut.display))
        ways.append(L("right-click → Services → Translate with Glance Translate"))
        return ways.joined(separator: " · ")
    }
}

private struct OptionIcon: View {
    let icon: String
    let color: Color
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(RoundedRectangle(cornerRadius: 7).fill(color.gradient))
    }
}

private struct OptionRow: View {
    let icon: String
    let color: Color
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            OptionIcon(icon: icon, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(L(title)).font(.system(size: 13, weight: .medium))
                Text(L(detail)).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $isOn).toggleStyle(.switch).labelsHidden()
        }
    }
}

/// Click, then press a key combination to set the global shortcut.
struct ShortcutRecorder: View {
    @Binding var shortcut: Shortcut
    var manager: HotKeyManager = .shared
    @State private var recording = false
    @State private var monitor: Any?
    @State private var hint: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            Button(action: toggle) {
                HStack(spacing: 6) {
                    if recording {
                        Circle().fill(.red).frame(width: 7, height: 7)
                        Text("Press keys…")
                    } else {
                        Text(shortcut.display).font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                }
                .frame(minWidth: 110)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(recording ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(recording ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: recording ? 1.5 : 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let hint {
                Text(hint).font(.system(size: 10)).foregroundStyle(.orange)
            } else if recording {
                Text("Esc to cancel").font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .onDisappear(perform: stop)
    }

    private func toggle() { recording ? stop() : start() }

    private func start() {
        hint = nil
        recording = true
        manager.unregister() // so the old shortcut doesn't fire while recording
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) { stop(); return nil }
            if let new = Shortcut(event: event) {
                shortcut = new
                stop()
            } else {
                hint = L("Add ⌘, ⌥ or ⌃ to the key")
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        manager.register(shortcut)
    }
}

extension Shortcut {
    /// Builds a shortcut from a key press. Needs ⌘, ⌥ or ⌃ unless it's an F-key.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = Shortcut.keyName(for: event)
        let isFunctionKey = key.hasPrefix("F") && key.count > 1
        guard !flags.intersection([.command, .option, .control]).isEmpty || isFunctionKey else { return nil }

        var carbon: Int = 0
        var symbols = ""
        if flags.contains(.control) { carbon |= controlKey; symbols += "⌃" }
        if flags.contains(.option) { carbon |= optionKey; symbols += "⌥" }
        if flags.contains(.shift) { carbon |= shiftKey; symbols += "⇧" }
        if flags.contains(.command) { carbon |= cmdKey; symbols += "⌘" }
        self.init(keyCode: UInt32(event.keyCode), modifiers: UInt32(carbon), display: symbols + key)
    }

    private static func keyName(for event: NSEvent) -> String {
        let special: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        if let name = special[Int(event.keyCode)] { return name }
        // Use the unmodified key so ⌥T shows "T", not "†".
        return (event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? "?").uppercased()
    }
}

private struct Step: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 2) {
                Text(L(title)).font(.system(size: 13, weight: .semibold))
                Text(L(detail)).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }
}
