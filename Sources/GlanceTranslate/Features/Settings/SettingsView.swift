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
                Group {
                    switch store.pane {
                    case .ai: AIPane(store: store)
                    case .languages: LanguagesPane()
                    case .prompts: PromptsPane()
                    case .history: HistoryPane(store: store)
                    case .general: GeneralPane(store: store)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 44)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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
