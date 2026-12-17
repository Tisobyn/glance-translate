import AppKit
import Carbon.HIToolbox
import ComposableArchitecture
import SwiftUI

struct HistoryPane: View {
    let store: StoreOf<SettingsFeature>
    @Shared(.appSettings) private var settings = AppSettings.default
    @State private var search = ""
    @State private var confirmClear = false

    private var shown: [HistoryEntry] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.history }
        return store.history.filter {
            $0.source.localizedCaseInsensitiveContains(q) || $0.result.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader(title: "History", subtitle: "Your last \(Array<HistoryEntry>.maxEntries) translations, saved on this Mac.")

            Card {
                OptionRow(icon: "clock.arrow.circlepath", color: .teal,
                          title: "Save translation history",
                          detail: "Kept only on this Mac in a private file. Never sent anywhere. Turn off to stop saving.",
                          isOn: Binding($settings.saveHistory))
            }

            if store.history.isEmpty {
                Card {
                    Text(settings.saveHistory ? String(localized: "Nothing here yet. Translations you make will show up here.")
                                              : String(localized: "History is off. Turn it on to keep your translations."))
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
                    Button("Delete All", role: .destructive) { store.send(.historyCleared) }
                }

                if shown.isEmpty {
                    Text("No matches.").font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(shown) { entry in HistoryRow(entry: entry, store: store) }
                    }
                }
            }
        }
    }
}

struct HistoryRow: View {
    let entry: HistoryEntry
    let store: StoreOf<SettingsFeature>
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
                IconButton(systemName: copied ? "checkmark" : "doc.on.doc", help: String(localized: "Copy translation")) {
                    store.send(.historyEntryCopied(entry))
                    copied = true
                    Task { try? await Task.sleep(nanoseconds: 1_200_000_000); copied = false }
                }
                IconButton(systemName: "arrow.up.forward.square", help: String(localized: "Open in popup")) {
                    store.send(.historyEntryOpened(entry))
                }
                IconButton(systemName: "trash", help: String(localized: "Delete")) {
                    store.send(.historyEntryDeleted(entry.id))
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
