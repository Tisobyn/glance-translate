import AppKit
import Carbon.HIToolbox
import ComposableArchitecture
import SwiftUI

// MARK: - Languages pane

struct LanguagesPane: View {
    @Shared(.appSettings) private var settings = AppSettings.default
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
                            $settings.withLock { $0.select(targetLanguage: lang.name) }
                        }
                    }
                }
                if filtered.isEmpty {
                    Text(String(localized: "No language matches “\(search)”.")).foregroundStyle(.secondary).font(.system(size: 12))
                }
            }

            Card(title: "When text is already in \(settings.targetLanguage)") {
                HStack {
                    Text("Translate it into")
                    Picker("", selection: Binding($settings.fallbackLanguage)) {
                        ForEach(languages) { Text("\($0.flag)  \($0.name)").tag($0.name) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 220)
                    Spacer()
                }
                Text("Handy if you read two languages: select English to get \(settings.targetLanguage), select \(settings.targetLanguage) to get \(settings.fallbackLanguage).")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct LanguageTile: View {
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
