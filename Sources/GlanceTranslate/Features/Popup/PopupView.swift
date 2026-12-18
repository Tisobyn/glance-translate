import AppKit
import ComposableArchitecture
import SwiftUI

// MARK: - View

struct PopupView: View {
    let store: StoreOf<PopupFeature>
    /// Corner grip drag: `true` when the drag ends. Handled by the window.
    var onGripDrag: (_ ended: Bool) -> Void = { _ in }

    var body: some View {
        Group {
            if store.expanded { reader } else { compact }
        }
        .frame(maxWidth: store.manualSize ? .infinity : nil,
               maxHeight: store.manualSize ? .infinity : nil, alignment: .top)
        .overlay(alignment: .bottomTrailing) { ResizeGrip(onDrag: onGripDrag) }
        .background(VisualEffect())
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
        .overlay { if store.dropTargeted { DropHint() } }
        .fixedSize(horizontal: !store.manualSize, vertical: !store.manualSize)
    }

    // MARK: Compact popup

    private var compact: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

            if store.showOriginal {
                ScrollView {
                    Text(RichText.display(store.source))
                        .font(.system(size: store.fontSize - 2))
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
        .frame(width: store.manualSize ? nil : store.compactWidth)
    }

    @ViewBuilder private var compactContent: some View {
        if let error = store.error {
            errorBox(error)
        } else if store.result.isEmpty {
            Skeleton(width: store.compactWidth - 28)
        } else {
            StreamingText(store: store, text: store.result, color: .primary)
                .frame(height: store.manualSize ? nil : min(max(store.resultHeight, 20), store.maxTextHeight))
                .frame(maxHeight: store.manualSize ? .infinity : nil)
                .opacity(store.waitingForFirstChunk ? 0.45 : 1)
            .overlay(alignment: .topTrailing) {
                if store.isLoading { ProgressView().controlSize(.small) }
            }
            .animation(.easeOut(duration: 0.15), value: store.isLoading)
        }
    }

    // MARK: Reader (expanded, side by side)

    private var reader: some View {
        let size = store.readerSize
        return VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 10)
            Divider().opacity(0.6)

            HStack(alignment: .top, spacing: 0) {
                readerColumn(title: String(localized: "Original")) {
                    Text(RichText.display(store.source))
                        .font(.system(size: store.fontSize))
                        .lineSpacing(store.fontSize * 0.3)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Divider().opacity(0.6)
                readerColumn(title: "\(flag(for: store.resultLanguage))  \(store.resultLanguage)") {
                    if let error = store.error {
                        errorBox(error)
                    } else if store.result.isEmpty {
                        Skeleton(width: size.width / 2 - 40, lines: 8)
                    } else {
                        Text(RichText.display(store.result))
                            .font(.system(size: store.fontSize))
                            .lineSpacing(store.fontSize * 0.3)
                            .textSelection(.enabled)
                            .opacity(store.waitingForFirstChunk ? 0.45 : 1)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if store.isLoading && !store.result.isEmpty {
                        ProgressView().controlSize(.small).padding(14)
                    }
                }
            }
            .frame(maxHeight: .infinity)

            Divider().opacity(0.6)
            chips
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            Divider().opacity(0.6)
            footer
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
        }
        .frame(width: store.manualSize ? nil : size.width, height: store.manualSize ? nil : size.height)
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
                let recents = store.settings.recentLanguages
                if !recents.isEmpty {
                    Section("Recent") {
                        ForEach(recents, id: \.self) { lang in
                            Button("\(flag(for: lang))  \(lang)") { store.send(.languagePicked(lang)) }
                        }
                    }
                }
                Section("All languages") {
                    ForEach(languages) { lang in
                        Button("\(lang.flag)  \(lang.name) — \(lang.native)") { store.send(.languagePicked(lang.name)) }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(flag(for: store.resultLanguage))
                    Text(store.resultLanguage)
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

            Text(store.modelName)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            IconButton(systemName: "textformat.size.smaller", help: String(localized: "Smaller text")) { store.send(.smallerTextTapped) }
                .disabled(store.fontSize <= 11)
            IconButton(systemName: "textformat.size.larger", help: String(localized: "Larger text")) { store.send(.biggerTextTapped) }
                .disabled(store.fontSize >= 24)
            IconButton(systemName: store.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                       help: store.expanded ? String(localized: "Compact view") : String(localized: "Expand: side-by-side reader")) {
                store.send(.expandToggled)
            }
            IconButton(systemName: "xmark", help: String(localized: "Close (Esc)")) { store.send(.closeTapped) }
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
                    Button("Try again") { store.send(.runTapped(.translate)) }
                    Button("Settings…") { store.send(.settingsTapped) }
                }
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.1)))
    }

    @ViewBuilder private var chips: some View {
        if store.settings.provider.canRewrite {
            FlowLayout(spacing: 6) {
                ForEach(PromptAction.allCases.filter { $0 != .translate }) { action in
                    ChipButton(title: action.title, systemName: action.icon) { store.send(.runTapped(action)) }
                }
            }
            .disabled(store.isLoading)
        } else {
            // Apple Translation can't rewrite. Point to the providers that can.
            ChipButton(title: String(localized: "Rewrite with AI…"), systemName: "sparkles") { store.send(.settingsTapped) }
        }
    }

    private var footer: some View {
        HStack(spacing: 2) {
            IconButton(systemName: "arrow.uturn.backward", help: String(localized: "Back to previous version")) { store.send(.backTapped) }
                .disabled(store.versions.isEmpty)
            if !store.expanded {
                IconButton(systemName: store.showOriginal ? "doc.text.fill" : "doc.text",
                           help: String(localized: "Show original text")) { store.send(.showOriginalToggled) }
            }
            if store.isLoading {
                IconButton(systemName: "stop.fill", help: String(localized: "Stop")) { store.send(.stopTapped) }
            } else {
                IconButton(systemName: "arrow.clockwise", help: String(localized: "Translate again")) { store.send(.runTapped(.translate)) }
            }

            // The count gives way to the buttons: it's left out when there is no room for all of it.
            ViewThatFits(in: .horizontal) {
                if !store.result.isEmpty {
                    Text(String(localized: "\(RichText.plain(store.result).count) characters"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .padding(.leading, 6)
                }
                Color.clear.frame(width: 0, height: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if store.canReplace {
                Button { store.send(.copyTapped) } label: {
                    Label(store.copied ? String(localized: "Copied") : String(localized: "Copy"),
                          systemImage: store.copied ? "checkmark" : "doc.on.doc")
                }
                .controlSize(.regular)
                .disabled(store.result.isEmpty)
                .fixedSize()

                Button { store.send(.replaceTapped) } label: {
                    Label("Replace", systemImage: "text.insert")
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(store.result.isEmpty || store.isLoading)
                .help("Paste over the selected text (⌘↩)")
                .fixedSize()
                .padding(.leading, 4)
            } else {
                // Nothing to replace here (a book, a web page, a dropped file): Copy is the main action.
                Button { store.send(.copyTapped) } label: {
                    Label(store.copied ? String(localized: "Copied") : String(localized: "Copy"),
                          systemImage: store.copied ? "checkmark" : "doc.on.doc")
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(store.result.isEmpty)
                .fixedSize()
            }
        }
    }
}


