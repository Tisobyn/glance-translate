import AppKit
import Carbon.HIToolbox
import ComposableArchitecture
import SwiftUI

// MARK: - General pane

struct GeneralPane: View {
    let store: StoreOf<SettingsFeature>
    @Shared(.appSettings) private var settings = AppSettings.default
    private var trusted: Bool { store.trusted }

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
                        AccessibilityHint(size: 12)
                    }
                    Spacer(minLength: 8)
                    Button("Grant Access") { store.send(.grantAccessTapped) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.1)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.orange.opacity(0.35)))
                .padding(.bottom, 20)
            }

            Card(title: "How to translate") {
                Step(number: 1, title: Edition.isAppStore ? "Copy text" : "Select text", detail: Text("In any app — Safari, Chrome, Notes, Mail, PDFs…"))
                Step(number: 2, title: "Start translating — any of these:",
                     detail: Text(verbatim: howToDetail))
                Step(number: 3, title: "Use the popup",
                     detail: Edition.isAppStore ? Text("Shorter, Simpler, Formal… · Esc closes.")
                                                : Text("Shorter, Simpler, Formal… · ⌘↩ replaces the selected text · Esc closes."))
            }

            Card(title: "Ways to translate") {
                if !Edition.isAppStore {
                OptionRow(icon: "cursorarrow.click.2", color: .blue,
                          title: "Translate button after selecting",
                          detail: "A small button appears next to selected text. Click it to translate.",
                          isOn: Binding($settings.selectionButton))
                Divider()
                OptionRow(icon: "command", color: .purple,
                          title: "Press ⌘C twice",
                          detail: "Copy the text, then press ⌘C again quickly.",
                          isOn: Binding($settings.doubleCopy))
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
                    ShortcutRecorder(shortcut: Binding($settings.shortcut))
                }
                HStack(spacing: 6) {
                    Spacer()
                    Text("Quick picks:").font(.system(size: 11)).foregroundStyle(.secondary)
                    ForEach(Shortcut.presets, id: \.display) { preset in
                        Button(preset.display) { $settings.withLock { $0.shortcut = preset } }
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
                    ShortcutRecorder(shortcut: Binding($settings.screenshotShortcut), manager: .screenshot)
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
                    Picker("", selection: Binding($settings.popupPosition)) {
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
                Toggle("Open at login", isOn: Binding(
                    get: { store.launchAtLogin },
                    set: { store.send(.launchAtLoginChanged($0)) }))
                    .toggleStyle(.switch)
            }

            Card(title: "About") {
                HStack(spacing: 16) {
                    ForEach(LegalDocument.allCases, id: \.self) { document in
                        Button(document.title) { store.send(.documentSelected(document)) }
                            .buttonStyle(.link)
                    }
                    Spacer()
                    Text(String(localized: "Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")"))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .font(.system(size: 12))
            }

            #if !APPSTORE
            UpdatesCard(store: store.scope(state: \.update, action: \.update))

            Card(title: "Permissions") {
                HStack(spacing: 10) {
                    Image(systemName: trusted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(trusted ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trusted ? String(localized: "Accessibility access granted") : String(localized: "Accessibility access needed"))
                            .font(.system(size: 13, weight: .medium))
                        Text("Lets the app read your selected text and paste the result back.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !trusted {
                        Button("Grant Access") { store.send(.grantAccessTapped) }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            #endif
        }
        .task { await store.send(.generalAppeared).finish() }
    }
}


extension GeneralPane {
    var howToDetail: String {
        var ways: [String] = []
        if Edition.isAppStore {
            ways.append(String(localized: "copy the text, then press \(settings.shortcut.display)"))
            ways.append(String(localized: "right-click → Services → Translate with Glance Translate"))
            return ways.joined(separator: " · ")
        }
        if settings.selectionButton { ways.append(String(localized: "click the Translate button")) }
        if settings.doubleCopy { ways.append(String(localized: "press ⌘C twice")) }
        ways.append(String(localized: "press \(settings.shortcut.display)"))
        ways.append(String(localized: "right-click → Services → Translate with Glance Translate"))
        return ways.joined(separator: " · ")
    }
}

// MARK: - Privacy Policy and Terms of Use

extension LegalDocument {
    var title: String {
        switch self {
        case .privacy: return String(localized: "Privacy Policy")
        case .terms: return String(localized: "Terms of Use")
        }
    }

    /// The paragraphs of the bundled file. The text is in English only.
    var blocks: [String] {
        guard let url = Bundle.main.url(forResource: rawValue, withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        // Headings and list items are one line each, so a line is a block.
        // Lines marked like this are about the GitHub download, so the App Store edition leaves them out.
        let direct = " <!-- direct -->"
        return text.split(separator: "\n").map(String.init)
            .filter { !Edition.isAppStore || !$0.hasSuffix(direct) }
            .map { $0.replacingOccurrences(of: direct, with: "") }
    }
}

/// Shows one of the documents inside the app, with a way back.
struct LegalView: View {
    let document: LegalDocument
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: back) { Label(document.title, systemImage: "chevron.left") }
                .padding(.bottom, 6)
            ForEach(Array(document.blocks.enumerated()), id: \.offset) { _, line in
                block(line)
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func block(_ line: String) -> some View {
        if line.hasPrefix("## ") {
            Text(line.dropFirst(3)).font(.system(size: 14, weight: .semibold)).padding(.top, 8)
        } else if line.hasPrefix("# ") {
            Text(line.dropFirst(2)).font(.system(size: 22, weight: .bold))
        } else if line.hasPrefix("- ") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: "•")
                paragraph(String(line.dropFirst(2)))
            }
        } else {
            paragraph(line)
        }
    }

    private func paragraph(_ markdown: String) -> some View {
        Text((try? AttributedString(markdown: markdown)) ?? AttributedString(markdown))
            .font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)
    }
}
