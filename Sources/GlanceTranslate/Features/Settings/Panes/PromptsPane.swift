import AppKit
import Carbon.HIToolbox
import ComposableArchitecture
import SwiftUI

struct PromptsPane: View {
    @Shared(.appSettings) private var settings = AppSettings.default
    @State private var action: PromptAction = .translate

    private var templateBinding: Binding<String> {
        Binding(
            get: { settings.template(for: action) },
            set: { value in $settings.withLock { $0.prompts[action.rawValue] = value } }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader(title: "Prompts", subtitle: "The exact instructions sent to the AI. Edit them to change its style.")

            Card(title: "Rules for every request") {
                PromptEditor(text: Binding($settings.systemPrompt), height: 70)
                HStack {
                    Text("Applies to all buttons.").font(.system(size: 11)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset to default") { $settings.withLock { $0.systemPrompt = AppSettings.defaultSystemPrompt } }
                        .controlSize(.small)
                        .disabled(settings.systemPrompt == AppSettings.defaultSystemPrompt)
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
                    Button("Reset to default") { $settings.withLock { $0.prompts[action.rawValue] = nil } }
                        .controlSize(.small)
                        .disabled(settings.prompts[action.rawValue] == nil)
                }
            }
        }
    }
}

struct PromptEditor: View {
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
