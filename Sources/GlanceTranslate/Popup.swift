import AppKit
import Combine
import SwiftUI

// MARK: - Actions

enum PromptAction: String, CaseIterable, Identifiable {
    case translate, shorter, simpler, formal, casual, explain
    var id: String { rawValue }

    var title: String {
        switch self {
        case .translate: return L("Translate")
        case .shorter: return L("Shorter")
        case .simpler: return L("Simpler")
        case .formal: return L("Formal")
        case .casual: return L("Casual")
        case .explain: return L("Explain")
        }
    }

    var icon: String {
        switch self {
        case .translate: return "character.bubble"
        case .shorter: return "arrow.down.right.and.arrow.up.left"
        case .simpler: return "text.badge.minus"
        case .formal: return "briefcase"
        case .casual: return "face.smiling"
        case .explain: return "questionmark.bubble"
        }
    }

    /// Default prompt. Placeholders: {language}, {fallback}, {text}. Users can edit these in Settings → Prompts.
    var defaultTemplate: String {
        switch self {
        case .translate:
            return "Translate the text below into {language}. If it is already in {language}, translate it into {fallback} instead.\n\n{text}"
        case .shorter:
            return "Make this text noticeably shorter while keeping the key meaning. Answer in {language}.\n\n{text}"
        case .simpler:
            return "Rewrite this text with simpler words and shorter sentences. Answer in {language}.\n\n{text}"
        case .formal:
            return "Rewrite this text in a polite, formal tone. Answer in {language}.\n\n{text}"
        case .casual:
            return "Rewrite this text in a friendly, casual tone. Answer in {language}.\n\n{text}"
        case .explain:
            return "Briefly explain in {language} what the text below means, including any idioms, slang or tricky words.\n\n{text}"
        }
    }

    /// The language to use when the text is already in the target language.
    static func fallback(for language: String) -> String {
        let fallback = Settings.shared.fallbackLanguage
        if fallback == language { return language == "English" ? "Spanish" : "English" }
        return fallback
    }

    func prompt(text: String, language: String) -> String {
        let s = Settings.shared
        let fallback = Self.fallback(for: language)
        var p = s.template(for: self)
            .replacingOccurrences(of: "{language}", with: language)
            .replacingOccurrences(of: "{fallback}", with: fallback)
        // If the user removed {text}, still send the text at the end.
        if p.contains("{text}") {
            p = p.replacingOccurrences(of: "{text}", with: text)
        } else {
            p += "\n\n" + text
        }
        if RichText.hasMarkdown(text) {
            p = "The text uses Markdown formatting (**bold**, *italic*, [links](url), lists). "
                + "Keep the same formatting on the matching words in your answer.\n\n" + p
        }
        return p
    }
}

// MARK: - Model

@MainActor
final class PopupModel: ObservableObject {
    /// The original text. Changes when you drop other text or a file on the popup.
    @Published private(set) var source: String
    /// False after a drop: the text did not come from the app that was in front, so Replace makes no sense.
    @Published private(set) var canReplace: Bool
    /// True while something is dragged over the popup.
    @Published var dropTargeted = false
    /// Visible area of the screen the popup is on; used to size the popup.
    let screenFrame: CGRect
    @Published var result = ""
    @Published var isLoading = false
    /// True until the first piece of a streamed answer arrives.
    @Published var waitingForFirstChunk = false
    /// Set once the user resizes the popup; then the layout fills the window instead of auto-sizing.
    @Published var manualSize = false
    @Published var error: String?
    @Published var showOriginal = false
    @Published var copied = false
    /// The language you picked.
    @Published var language: String
    /// The language of the text on screen. Differs from `language` when the text was already
    /// in the picked language, so we used the fallback language instead.
    @Published var resultLanguage: String
    /// Large side-by-side reader instead of the compact popup.
    @Published var expanded: Bool
    @Published var fontSize: CGFloat {
        didSet { Settings.shared.popupFontSize = Double(fontSize) }
    }
    @Published private(set) var history: [String] = []

    var onClose: () -> Void = {}
    var onReplace: (String) -> Void = { _ in }
    var onOpenSettings: () -> Void = {}
    /// Corner grip drag: `true` when the drag ends.
    var onGripDrag: (_ ended: Bool) -> Void = { _ in }
    private var task: Task<Void, Never>?
    /// The history entry for the translation on screen.
    private var historyID: UUID?

    /// Above this many characters the popup opens straight in reader mode.
    static let autoExpandLength = 1500

    init(source: String, screenFrame: CGRect, canReplace: Bool = true) {
        self.source = source
        self.canReplace = canReplace
        self.screenFrame = screenFrame
        self.language = Settings.shared.targetLanguage
        self.resultLanguage = Settings.shared.targetLanguage
        self.fontSize = CGFloat(Settings.shared.popupFontSize)
        self.expanded = source.count > Self.autoExpandLength
    }

    func run(_ action: PromptAction) {
        task?.cancel()
        // Rewrites work on the current translation; translate/explain work on the original.
        let input = (action == .translate || action == .explain || result.isEmpty) ? source : result
        let previous = result
        var target = language
        if input == source {
            // Decide on the Mac whether the text is already in the picked language.
            // We only use this to pick the target; the AI still sees the plain text.
            if action == .translate, LanguageDetector.detect(source) == language {
                target = PromptAction.fallback(for: language)
            }
        } else {
            target = resultLanguage // rewriting the translation: keep its language
        }
        if action == .translate { resultLanguage = target }
        isLoading = true
        waitingForFirstChunk = true
        error = nil
        task = Task {
            do {
                var started = false
                let stream = Settings.shared.provider == .appleTranslate
                    ? AppleTranslation.stream(input, to: target)
                    : AIClient.stream(action.prompt(text: input, language: target))
                for try await text in stream {
                    guard !Task.isCancelled else { return }
                    if !started {
                        started = true
                        waitingForFirstChunk = false
                        if !previous.isEmpty && action != .translate { history.append(previous) }
                    }
                    result = text
                }
                guard !Task.isCancelled else { return }
                if !started { throw AIError.empty }
                result = result.trimmingCharacters(in: .whitespacesAndNewlines)
                if action == .translate {
                    historyID = HistoryStore.shared.record(source: source, result: result, language: target)
                } else if let historyID {
                    HistoryStore.shared.update(id: historyID, result: result)
                }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
            if !Task.isCancelled {
                isLoading = false
                waitingForFirstChunk = false
            }
        }
    }

    /// Waiting for the text of a screenshot to be read.
    func startReading() {
        canReplace = false
        result = ""
        isLoading = true
        waitingForFirstChunk = true
        error = nil
    }

    /// Translates text (or a file's text) that was dropped on the popup.
    func drop(_ text: String) {
        task?.cancel()
        source = text
        canReplace = false
        result = ""
        history.removeAll()
        showOriginal = false
        expanded = text.count > Self.autoExpandLength
        run(.translate)
    }

    func showDropError(_ message: String) {
        task?.cancel()
        isLoading = false
        waitingForFirstChunk = false
        error = message
    }

    func changeLanguage(_ lang: String) {
        language = lang
        resultLanguage = lang
        Settings.shared.targetLanguage = lang
        history.removeAll()
        run(.translate)
    }

    func back() {
        guard let last = history.popLast() else { return }
        task?.cancel()
        isLoading = false
        result = last
    }

    func copy() {
        RichText.write(result, to: NSPasteboard.general)
        copied = true
        Task { try? await Task.sleep(nanoseconds: 1_200_000_000); copied = false }
    }

    func biggerText() { fontSize = min(fontSize + 1, 24) }
    func smallerText() { fontSize = max(fontSize - 1, 11) }

    func cancel() { task?.cancel() }

    /// Stops a running translation and keeps what has arrived so far.
    func stop() {
        task?.cancel()
        isLoading = false
        waitingForFirstChunk = false
    }

    // MARK: Sizing rules

    /// Compact popup width grows with the amount of text.
    var compactWidth: CGFloat {
        let chars = source.count // not the result: width shouldn't jump while text streams in
        let base: CGFloat = chars < 80 ? 380 : chars < 300 ? 460 : chars < 900 ? 560 : 660
        // Bigger font needs a bit more room.
        let scaled = base * max(1, fontSize / 14)
        return min(scaled, screenFrame.width - 40)
    }

    /// Text area may use most of the screen height before it starts scrolling.
    var maxTextHeight: CGFloat {
        max(160, screenFrame.height * 0.62 - (showOriginal ? 120 : 0))
    }

    /// Height the translated text needs at the compact width (measured with AppKit).
    var resultHeight: CGFloat {
        let text = RichText.nsAttributed(result, fontSize: fontSize, lineSpacing: fontSize * 0.25)
        let rect = text.boundingRect(with: CGSize(width: compactWidth - 28, height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading])
        return ceil(rect.height) + 6
    }

    var readerSize: CGSize {
        CGSize(width: min(1000, screenFrame.width * 0.8),
               height: min(760, screenFrame.height * 0.82))
    }
}

// MARK: - View

struct PopupView: View {
    @ObservedObject var model: PopupModel

    private var modelName: String {
        let s = Settings.shared
        return s.provider.displayName(for: s.currentModel)
    }

    var body: some View {
        Group {
            if model.expanded { reader } else { compact }
        }
        .frame(maxWidth: model.manualSize ? .infinity : nil,
               maxHeight: model.manualSize ? .infinity : nil, alignment: .top)
        .overlay(alignment: .bottomTrailing) { ResizeGrip(model: model) }
        .background(VisualEffect())
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
        .overlay { if model.dropTargeted { DropHint() } }
        .fixedSize(horizontal: !model.manualSize, vertical: !model.manualSize)
    }

    // MARK: Compact popup

    private var compact: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

            if model.showOriginal {
                ScrollView {
                    Text(RichText.display(model.source))
                        .font(.system(size: model.fontSize - 2))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 110)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }

            compactContent
                .padding(.horizontal, 14)
                .padding(.bottom, 12)

            chips
                .padding(.horizontal, 14)
                .padding(.bottom, 12)

            Divider().opacity(0.6)
            footer
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
        }
        .frame(width: model.manualSize ? nil : model.compactWidth)
    }

    @ViewBuilder private var compactContent: some View {
        if let error = model.error {
            errorBox(error)
        } else if model.result.isEmpty {
            Skeleton(width: model.compactWidth - 28)
        } else {
            StreamingText(model: model, text: model.result, color: .primary)
                .frame(height: model.manualSize ? nil : min(max(model.resultHeight, 20), model.maxTextHeight))
                .frame(maxHeight: model.manualSize ? .infinity : nil)
                .opacity(model.waitingForFirstChunk ? 0.45 : 1)
            .overlay(alignment: .topTrailing) {
                if model.isLoading { ProgressView().controlSize(.small) }
            }
            .animation(.easeOut(duration: 0.15), value: model.isLoading)
        }
    }

    // MARK: Reader (expanded, side by side)

    private var reader: some View {
        let size = model.readerSize
        return VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 10)
            Divider().opacity(0.6)

            HStack(alignment: .top, spacing: 0) {
                readerColumn(title: L("Original")) {
                    Text(RichText.display(model.source))
                        .font(.system(size: model.fontSize))
                        .lineSpacing(model.fontSize * 0.3)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Divider().opacity(0.6)
                readerColumn(title: "\(flag(for: model.resultLanguage))  \(model.resultLanguage)") {
                    if let error = model.error {
                        errorBox(error)
                    } else if model.result.isEmpty {
                        Skeleton(width: size.width / 2 - 40, lines: 8)
                    } else {
                        Text(RichText.display(model.result))
                            .font(.system(size: model.fontSize))
                            .lineSpacing(model.fontSize * 0.3)
                            .textSelection(.enabled)
                            .opacity(model.waitingForFirstChunk ? 0.45 : 1)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if model.isLoading && !model.result.isEmpty {
                        ProgressView().controlSize(.small).padding(14)
                    }
                }
            }
            .frame(maxHeight: .infinity)

            Divider().opacity(0.6)
            HStack {
                chips
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            Divider().opacity(0.6)
            footer
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
        }
        .frame(width: model.manualSize ? nil : size.width, height: model.manualSize ? nil : size.height)
    }

    private func readerColumn<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 18)
                .padding(.top, 14)
            ScrollView {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Shared parts

    private var header: some View {
        HStack(spacing: 8) {
            Menu {
                let recents = Settings.shared.recentLanguages
                if !recents.isEmpty {
                    Section("Recent") {
                        ForEach(recents, id: \.self) { lang in
                            Button("\(flag(for: lang))  \(lang)") { model.changeLanguage(lang) }
                        }
                    }
                }
                Section("All languages") {
                    ForEach(languages) { lang in
                        Button("\(lang.flag)  \(lang.name) — \(lang.native)") { model.changeLanguage(lang.name) }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(flag(for: model.resultLanguage))
                    Text(model.resultLanguage)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.accentColor.opacity(0.12)))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()

            Spacer(minLength: 0)

            Text(modelName)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            IconButton(systemName: "textformat.size.smaller", help: L("Smaller text")) { model.smallerText() }
                .disabled(model.fontSize <= 11)
            IconButton(systemName: "textformat.size.larger", help: L("Larger text")) { model.biggerText() }
                .disabled(model.fontSize >= 24)
            IconButton(systemName: model.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                       help: model.expanded ? L("Compact view") : L("Expand: side-by-side reader")) {
                model.expanded.toggle()
            }
            IconButton(systemName: "xmark", help: L("Close (Esc)")) { model.onClose() }
        }
    }

    private func errorBox(_ error: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 6) {
                Text(error)
                    .font(.system(size: 12.5))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Try again") { model.run(.translate) }
                    Button("Settings…") { model.onOpenSettings() }
                }
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.1)))
    }

    @ViewBuilder private var chips: some View {
        if Settings.shared.provider.canRewrite {
            HStack(spacing: 6) {
                ForEach(PromptAction.allCases.filter { $0 != .translate }) { action in
                    ChipButton(title: action.title, systemName: action.icon) { model.run(action) }
                }
            }
            .disabled(model.isLoading)
        } else {
            // Apple Translation can't rewrite. Point to the providers that can.
            ChipButton(title: L("Rewrite with AI…"), systemName: "sparkles") { model.onOpenSettings() }
        }
    }

    private var footer: some View {
        HStack(spacing: 2) {
            IconButton(systemName: "arrow.uturn.backward", help: L("Back to previous version")) { model.back() }
                .disabled(model.history.isEmpty)
            if !model.expanded {
                IconButton(systemName: model.showOriginal ? "doc.text.fill" : "doc.text",
                           help: L("Show original text")) { model.showOriginal.toggle() }
            }
            if model.isLoading {
                IconButton(systemName: "stop.fill", help: L("Stop")) { model.stop() }
            } else {
                IconButton(systemName: "arrow.clockwise", help: L("Translate again")) { model.run(.translate) }
            }

            if !model.result.isEmpty {
                Text(Lf("%lld characters", RichText.plain(model.result).count))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 6)
            }

            Spacer()

            if model.canReplace {
                Button { model.copy() } label: {
                    Label(model.copied ? L("Copied") : L("Copy"),
                          systemImage: model.copied ? "checkmark" : "doc.on.doc")
                }
                .controlSize(.regular)
                .disabled(model.result.isEmpty)

                Button { model.onReplace(model.result) } label: {
                    Label("Replace", systemImage: "text.insert")
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(model.result.isEmpty || model.isLoading)
                .help("Paste over the selected text (⌘↩)")
                .padding(.leading, 4)
            } else {
                // Nothing to replace here (a book, a web page, a dropped file): Copy is the main action.
                Button { model.copy() } label: {
                    Label(model.copied ? L("Copied") : L("Copy"),
                          systemImage: model.copied ? "checkmark" : "doc.on.doc")
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(model.result.isEmpty)
            }
        }
    }
}


// MARK: - Small components

/// Scrollable result text that follows the newest words while they stream in.
struct StreamingText: View {
    @ObservedObject var model: PopupModel
    let text: String
    let color: Color

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(RichText.display(text))
                        .font(.system(size: model.fontSize))
                        .lineSpacing(model.fontSize * 0.25)
                        .foregroundStyle(color)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(height: 1).id("end")
                }
            }
            .onChange(of: text) { _, _ in
                if model.isLoading { proxy.scrollTo("end", anchor: .bottom) }
            }
        }
    }
}

/// Bottom-right corner handle to resize the popup.
struct ResizeGrip: View {
    @ObservedObject var model: PopupModel
    @State private var hover = false

    var body: some View {
        Canvas { ctx, size in
            for i in 0..<3 {
                let o = CGFloat(i) * 4 + 3
                var p = Path()
                p.move(to: CGPoint(x: size.width - o, y: size.height - 2))
                p.addLine(to: CGPoint(x: size.width - 2, y: size.height - o))
                ctx.stroke(p, with: .color(.primary.opacity(hover ? 0.55 : 0.28)), lineWidth: 1.2)
            }
        }
        .frame(width: 16, height: 16)
        .padding(3)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { _ in model.onGripDrag(false) }
                .onEnded { _ in model.onGripDrag(true) }
        )
        .help("Drag to resize")
    }
}

/// Pill-shaped action button with a hover state.
struct ChipButton: View {
    let title: String
    let systemName: String
    let action: () -> Void
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemName).font(.system(size: 10, weight: .semibold))
                Text(title)
            }
            .font(.system(size: 11.5, weight: .medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.primary.opacity(hover && enabled ? 0.13 : 0.06)))
            .contentShape(Capsule())
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}

/// Shown over the popup while text or a file is dragged onto it.
struct DropHint: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.accentColor.opacity(0.14))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
            )
            .overlay {
                Label("Drop text or a file to translate", systemImage: "square.and.arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .allowsHitTesting(false)
    }
}

/// Small round icon button.
struct IconButton: View {
    let systemName: String
    let help: String
    let action: () -> Void
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.primary.opacity(hover && enabled ? 0.1 : 0)))
                .contentShape(Circle())
                .foregroundStyle(enabled ? .secondary : .tertiary)
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hover = $0 }
    }
}

/// Pulsing placeholder lines while the first result loads.
struct Skeleton: View {
    var width: CGFloat = 392
    var lines: Int = 3
    @State private var pulse = false

    private var fractions: [Double] {
        let pattern = [1.0, 0.92, 0.97, 0.85, 0.94, 0.78]
        return (0..<lines).map { $0 == lines - 1 ? 0.55 : pattern[$0 % pattern.count] }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(fractions.enumerated()), id: \.offset) { _, fraction in
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.primary.opacity(0.09))
                    .frame(width: max(40, width * fraction), height: 11)
            }
        }
        .opacity(pulse ? 0.4 : 1)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

private struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// Blurred background that also drags the popup when you press on any empty area.
final class DraggableEffectView: NSVisualEffectView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = DraggableEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}


// MARK: - Panel

/// Floating panel that does not activate our app.
final class PopupPanel: NSPanel, NSDraggingDestination {
    var onEscape: () -> Void = {}
    /// Called when something is dragged over (true) or away from (false) the popup.
    var onDragTargeted: (Bool) -> Void = { _ in }
    /// Called with what was dropped. Returns false if it could not be used.
    var onDrop: (NSPasteboard) -> Bool = { _ in false }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 420, height: 180),
                   styleMask: [.nonactivatingPanel, .borderless, .resizable],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        minSize = NSSize(width: 320, height: 160)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        registerForDraggedTypes(DroppedContent.types)
    }

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard DroppedContent.canRead(sender.draggingPasteboard) else { return [] }
        onDragTargeted(true)
        return .copy
    }

    func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        DroppedContent.canRead(sender.draggingPasteboard) ? .copy : []
    }

    func draggingExited(_ sender: NSDraggingInfo?) { onDragTargeted(false) }
    func draggingEnded(_ sender: NSDraggingInfo) { onDragTargeted(false) }

    func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onDragTargeted(false)
        return onDrop(sender.draggingPasteboard)
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape() }
}

@MainActor
final class PopupController {
    var onOpenSettings: () -> Void = {}
    private var panel: PopupPanel?
    private var model: PopupModel?
    private var anchor: CGRect = .zero
    private var screen: NSScreen?
    private var clickMonitor: Any?
    private var moveObserver: NSObjectProtocol?
    private var sizeSub: AnyCancellable?
    /// Set when the user drags the popup; then we keep their position.
    private var userMoved = false
    /// After the first placement in "center" mode, keep the top edge still while the text grows.
    private var placedOnce = false
    private var expandSub: AnyCancellable?
    /// Once the user resizes, we stop auto-sizing.
    private var userResized = false
    private var gripStart: (mouse: NSPoint, frame: NSRect)?
    private var liveResizeObserver: NSObjectProtocol?
    private var ignoreMovesUntil = Date.distantPast
    /// A mouse press outside the popup that we have not yet decided what to do with.
    private var outsidePress = false
    /// What the drag pasteboard held when that press started. It changes when a drag-and-drop begins.
    private var dragPasteboardCount = 0
    /// True while the user drags something from another app (so we must not close the popup).
    private var dragFromOutside = false
    /// Set when something was dropped on the popup.
    private var didDrop = false

    /// `saved`: show this saved translation instead of translating again.
    /// `reading`: the text is not known yet (screenshot). Show the popup with a loader; `finishReading` fills it in.
    func show(_ selection: Selection, sourceApp: NSRunningApplication?, saved: HistoryEntry? = nil, reading: Bool = false) {
        close()
        anchor = selection.rect ?? CGRect(origin: NSEvent.mouseLocation, size: .zero)
        // Some apps (e.g. Arc) report odd selection bounds, so fall back to the mouse's screen.
        let mouse = NSEvent.mouseLocation
        screen = NSScreen.screens.first { $0.frame.contains(anchor.origin) }
            ?? NSScreen.screens.first { $0.frame.contains(mouse) }
            ?? NSScreen.main ?? NSScreen.screens.first
        if selection.rect == nil || !(screen?.frame.intersects(anchor) ?? false) {
            anchor = CGRect(origin: mouse, size: .zero)
        }
        userMoved = false
        placedOnce = false
        userResized = false

        outsidePress = false
        dragFromOutside = false
        didDrop = false

        // No source app (text came from a drop or the menu bar icon) → nothing to paste back into.
        let model = PopupModel(source: selection.text, screenFrame: screen?.visibleFrame ?? .zero,
                               canReplace: sourceApp != nil && !TextIO.focusedTextIsReadOnly())
        model.onClose = { [weak self] in self?.close() }
        model.onOpenSettings = { [weak self] in
            self?.close()
            self?.onOpenSettings()
        }
        model.onGripDrag = { [weak self] ended in self?.gripDrag(ended: ended) }
        model.onReplace = { [weak self] text in
            self?.close()
            Task { await TextIO.paste(text, into: sourceApp) }
        }

        // We size the panel ourselves from the SwiftUI content size.
        // (sizingOptions = [] stops the panel from resizing itself; we measure with sizeThatFits instead,
        // because fittingSize returns 0×0 without those sizing constraints.)
        let hosting = NSHostingController(rootView: PopupView(model: model))
        hosting.sizingOptions = []
        let measure = { [weak hosting] in
            hosting?.sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude,
                                             height: CGFloat.greatestFiniteMagnitude)) ?? .zero
        }
        let panel = PopupPanel()
        panel.contentViewController = hosting
        panel.onEscape = { [weak self] in self?.close() }
        panel.onDragTargeted = { [weak model] targeted in model?.dropTargeted = targeted }
        panel.onDrop = { [weak self, weak model] pasteboard in
            guard let model else { return false }
            self?.didDrop = true
            do {
                guard let text = try DroppedContent.read(from: pasteboard) else { return false }
                model.drop(text)
            } catch {
                model.showDropError(error.localizedDescription)
            }
            return true
        }

        self.panel = panel
        self.model = model

        resize(to: measure(), animated: false)

        // Any change (result arrives, expand, font size…) → measure and resize on the next run loop.
        sizeSub = model.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.resize(to: measure(), animated: true) }
            }

        // Expanding or collapsing → re-center the new layout.
        expandSub = model.$expanded.dropFirst().sink { [weak self] _ in
            self?.userMoved = false
            self?.placedOnce = false
            self?.userResized = false
            self?.model?.manualSize = false
        }

        // Resizing from the window edge (macOS's own resize) also switches to manual size.
        liveResizeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willStartLiveResizeNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.userResized = true
                self?.model?.manualSize = true
            }
        }

        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, Date() > self.ignoreMovesUntil else { return }
                self.userMoved = true
            }
        }

        // A click anywhere outside the popup closes it. (Global monitors never see clicks on our own window.)
        // A press that starts dragging text or a file from another app must NOT close it: the drop is the point.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseUp, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            MainActor.assumeIsolated { self?.outsideMouse(event.type) }
        }

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 1
        }
        if reading { model.startReading() } else { model.run(.translate) }
    }

    /// Screenshot taken: open the popup at once, while the text is still being read.
    func showReading() { show(Selection(text: "", rect: nil), sourceApp: nil, reading: true) }

    /// The text was read: translate it.
    func finishReading(_ text: String) { model?.drop(text) }

    func failReading(_ message: String) { model?.showDropError(message) }

    private var dragPasteboardChanged: Bool {
        let drag = NSPasteboard(name: .drag)
        return drag.changeCount != dragPasteboardCount && DroppedContent.canRead(drag)
    }

    private func outsideMouse(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown:
            outsidePress = true
            dragFromOutside = false
            dragPasteboardCount = NSPasteboard(name: .drag).changeCount
            // After a moment we know if this press became a drag-and-drop or a plain click or text selection.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                MainActor.assumeIsolated { self?.resolveOutsidePress() }
            }
        case .leftMouseUp:
            guard outsidePress else { return }
            if dragPasteboardChanged { dragFromOutside = true; resolveOutsidePress() } else { close() }
        default:
            close()
        }
    }

    private func resolveOutsidePress() {
        guard panel != nil, outsidePress else { return }
        if dragFromOutside || dragPasteboardChanged {
            dragFromOutside = true
            waitForDragEnd()
        } else if NSEvent.pressedMouseButtons & 1 == 0 {
            close() // plain click that we already saw end
        } else {
            close() // selecting text elsewhere
        }
    }

    /// Keeps the popup open until the mouse is released, then gives the drop a moment to land.
    private func waitForDragEnd() {
        guard panel != nil, dragFromOutside else { return }
        if NSEvent.pressedMouseButtons & 1 != 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                MainActor.assumeIsolated { self?.waitForDragEnd() }
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.panel != nil, self.dragFromOutside else { return }
                self.outsidePress = false
                self.dragFromOutside = false
                if !self.didDrop { self.close() }
            }
        }
    }

    func close() {
        outsidePress = false
        dragFromOutside = false
        model?.cancel()
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let moveObserver { NotificationCenter.default.removeObserver(moveObserver) }
        if let liveResizeObserver { NotificationCenter.default.removeObserver(liveResizeObserver) }
        liveResizeObserver = nil
        gripStart = nil
        clickMonitor = nil
        moveObserver = nil
        sizeSub = nil
        expandSub = nil
        panel?.orderOut(nil)
        panel = nil
        model = nil
    }

    /// Corner-grip resize: keeps the top-left corner fixed and follows the mouse.
    private func gripDrag(ended: Bool) {
        guard let panel, let model else { return }
        if gripStart == nil {
            gripStart = (NSEvent.mouseLocation, panel.frame)
            userResized = true
            model.manualSize = true
        }
        guard let start = gripStart else { return }
        let mouse = NSEvent.mouseLocation
        let vf = panel.screen?.visibleFrame ?? .zero
        let width = min(max(320, start.frame.width + (mouse.x - start.mouse.x)), vf.maxX - start.frame.minX)
        let height = min(max(160, start.frame.height - (mouse.y - start.mouse.y)), start.frame.maxY - vf.minY)
        ignoreMovesUntil = Date().addingTimeInterval(0.3)
        panel.setFrame(NSRect(x: start.frame.minX, y: start.frame.maxY - height, width: width, height: height),
                       display: true)
        if ended { gripStart = nil }
    }

    /// Resizes the panel to `size` and places it: centered for the reader,
    /// where the user dragged it, or just below (or above) the selection.
    private func resize(to size: CGSize, animated: Bool) {
        guard let panel, let model, !userResized,
              size.width > 10, size.height > 10, size.width < 100_000, size.height < 100_000 else { return }
        var vf = screen?.visibleFrame ?? panel.screen?.visibleFrame ?? .zero
        if vf.width < 100 { vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? vf }
        let gap: CGFloat = 8
        var origin: NSPoint
        // Never bigger than the screen.
        let size = CGSize(width: min(size.width, vf.width - gap * 2), height: min(size.height, vf.height - gap * 2))

        let centered = model.expanded || Settings.shared.popupPosition == .center
        if userMoved || (centered && placedOnce) {
            // Keep the top-left corner still (where the user dragged it, or where we first put it),
            // so the popup grows downward as text streams in.
            origin = NSPoint(x: panel.frame.minX, y: panel.frame.maxY - size.height)
        } else if centered {
            // Slightly above the middle reads more naturally than dead center.
            origin = NSPoint(x: vf.midX - size.width / 2,
                             y: vf.midY - size.height / 2 + min(vf.height * 0.08, 80))
        } else {
            origin = NSPoint(x: anchor.minX, y: anchor.minY - gap - size.height)
            if origin.y < vf.minY { origin.y = anchor.maxY + gap } // no room below → above
        }
        origin.x = min(max(origin.x, vf.minX + gap), vf.maxX - size.width - gap)
        origin.y = min(max(origin.y, vf.minY + gap), vf.maxY - size.height - gap)

        placedOnce = true
        let frame = NSRect(origin: origin, size: size)
        guard frame != panel.frame else { return }
        ignoreMovesUntil = Date().addingTimeInterval(0.4)
        // Grow instantly while text streams in; animate other changes.
        if animated && panel.isVisible && !model.isLoading {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }
}
