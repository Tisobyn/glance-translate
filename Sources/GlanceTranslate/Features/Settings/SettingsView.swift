import AppKit
import ComposableArchitecture
import SwiftUI

// MARK: - Shell

extension SettingsPane {
    var title: String {
        switch self {
        case .ai: return String(localized: "Translation")
        case .languages: return String(localized: "Languages")
        case .prompts: return String(localized: "Prompts")
        case .history: return String(localized: "History")
        case .general: return String(localized: "General")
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

struct SettingsView: View {
    static let size = NSSize(width: 760, height: 580)

    @Bindable var store: StoreOf<SettingsFeature>

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            ScrollView {
                PaneContent(store: store)
                    .padding(.horizontal, 28)
                    .padding(.top, 44)
                    .padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(store.document) // a document opens at its top
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: Self.size.width, height: Self.size.height)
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

            ForEach(SettingsPane.allCases) { pane in
                SidebarRow(pane: pane, selected: store.pane == pane) { store.send(.paneSelected(pane)) }
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .frame(width: 200)
        .background(VisualEffectSidebar())
    }
}

/// The page that is open, shared by the Settings window and the menu bar panel.
private struct PaneContent: View {
    let store: StoreOf<SettingsFeature>

    var body: some View {
        if store.pane == .general, let document = store.document {
            LegalView(document: document) { store.send(.documentSelected(nil)) }
        } else {
            page
        }
    }

    @ViewBuilder private var page: some View {
        switch store.pane {
        case .ai: AIPane(store: store)
        case .languages: LanguagesPane()
        case .prompts: PromptsPane()
        case .history: HistoryPane(store: store)
        case .general: GeneralPane(store: store)
        }
    }
}

// MARK: - Menu bar panel

/// What opens under the menu bar icon: the two translate actions and every page of Settings as a tab.
struct MenuBarPanel: View {
    /// As wide as the text column of the Settings window, so the pages fit unchanged.
    static let size = NSSize(width: 540, height: 620)

    let store: StoreOf<SettingsFeature>
    let onTranslate: () -> Void
    let onScreenshot: () -> Void
    let onSettings: () -> Void
    @Shared(.appSettings) private var settings = AppSettings.default

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    actionButton(Edition.isAppStore ? String(localized: "Translate Clipboard") : String(localized: "Translate Selection"),
                                 icon: "text.cursor", shortcut: settings.shortcut.display, action: onTranslate)
                    actionButton(String(localized: "Translate Screenshot"),
                                 icon: "viewfinder", shortcut: settings.screenshotShortcut.display, action: onScreenshot)
                }
                HStack(spacing: 4) {
                    ForEach(SettingsPane.allCases) { pane in
                        PanelTab(pane: pane, selected: store.pane == pane) { store.send(.paneSelected(pane)) }
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
            }
            .padding([.horizontal, .top], 18)
            .padding(.bottom, 12)
            Divider()
            ScrollView {
                PaneContent(store: store)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id("\(store.pane) \(store.document?.rawValue ?? "")") // each page starts at the top
            Divider()
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            footerButton(String(localized: "Settings…"), icon: "gearshape", action: onSettings)
            #if !APPSTORE
            if let release = store.update.available {
                footerButton(String(localized: "Update to \(release.version)…"), icon: "arrow.down.circle") {
                    store.send(.paneSelected(.general))
                }
            }
            #endif
            footerButton(String(localized: "Quit Glance Translate"), icon: "power") { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private func actionButton(_ title: String, icon: String, shortcut: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(shortcut).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
    }

    private func footerButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).lineLimit(1).frame(maxWidth: .infinity)
        }
        .controlSize(.large)
    }
}

private struct PanelTab: View {
    let pane: SettingsPane
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: pane.icon).font(.system(size: 15, weight: .medium))
                Text(pane.title).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 9).fill(selected ? Color.accentColor.opacity(0.18) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
