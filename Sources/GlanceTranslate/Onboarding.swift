import SwiftUI
import AppKit

/// Shown once, the first time the app is opened: what it does, how to use it, what to allow.
struct OnboardingView: View {
    var onFinish: () -> Void

    @State private var page = 0
    @State private var trusted = TextIO.isTrusted(prompt: false)
    private let lastPage = 2
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch page {
                case 0: welcome.transition(slide)
                case 1: howTo.transition(slide)
                default: ready.transition(slide)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            HStack {
                HStack(spacing: 7) {
                    ForEach(0...lastPage, id: \.self) { i in
                        Circle()
                            .fill(i == page ? Color.accentColor : Color.primary.opacity(0.18))
                            .frame(width: 7, height: 7)
                    }
                }
                Spacer()
                Button(page == lastPage ? "Get Started" : "Continue") {
                    if page == lastPage { onFinish() } else { withAnimation(.easeInOut(duration: 0.3)) { page += 1 } }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 20)
        }
        .frame(width: 600, height: 560)
        .onReceive(timer) { _ in trusted = TextIO.isTrusted(prompt: false) }
    }

    private var slide: AnyTransition {
        .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity))
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(spacing: 22) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 84, height: 84)
                .padding(.top, 40)
            VStack(spacing: 6) {
                Text("Welcome to Glance Translate").font(.system(size: 28, weight: .bold))
                Text("Translate anything on your Mac in a glance.")
                    .font(.system(size: 15)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 18) {
                FeatureRow(icon: "text.cursor", color: .blue,
                           title: "Translate text anywhere",
                           detail: "Select text in any app and see the translation in a popup.")
                FeatureRow(icon: "viewfinder", color: .teal,
                           title: "Translate a screenshot",
                           detail: "Drag a box around text in an image, video or PDF.")
                FeatureRow(icon: "wand.and.stars", color: .purple,
                           title: "Rewrite with AI",
                           detail: "Make it shorter, simpler, formal or casual in one click.")
                FeatureRow(icon: "lock.shield", color: .green,
                           title: "Private by default",
                           detail: "Apple Translation runs on your Mac. No account and no key needed.")
            }
            .padding(.horizontal, 48)
            Spacer(minLength: 0)
        }
    }

    private var howTo: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("How to translate").font(.system(size: 28, weight: .bold))
                .padding(.top, 48)
            VStack(alignment: .leading, spacing: 20) {
                OnboardingStep(number: 1, title: "Select text",
                               detail: "In any app — Safari, Chrome, Notes, Mail, PDFs…")
                OnboardingStep(number: 2, title: "Start translating — any of these:", detail: ways)
                OnboardingStep(number: 3, title: "Use the popup",
                               detail: Edition.isAppStore ? "Shorter, Simpler, Formal… · Esc closes."
                                                          : "Shorter, Simpler, Formal… · ⌘↩ replaces the selected text · Esc closes.")
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08)))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 48)
    }

    private var ready: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)
                .padding(.top, 70)
            Text("You're ready").font(.system(size: 28, weight: .bold))
            Text("Choose a translation engine in Settings. You can change it any time.")
                .font(.system(size: 14)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            if !Edition.isAppStore && !trusted {
                HStack(spacing: 14) {
                    Image(systemName: "hand.raised.fill")
                        .font(.system(size: 20)).foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.gradient))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("One step left: allow Accessibility").font(.system(size: 13, weight: .semibold))
                        Text("Glance Translate needs it to read the text you select and paste translations back. Click the button, then turn on Glance Translate in the list.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button("Grant Access") {
                        _ = TextIO.isTrusted(prompt: true)
                        NSWorkspace.shared.open(URL(string:
                            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.1)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.orange.opacity(0.35)))
                .padding(.horizontal, 40)
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
    }

    private var ways: String {
        let shortcut = Settings.shared.shortcut.display
        var list: [String] = []
        if Edition.isAppStore {
            list.append(Lf("copy the text, then press %@", shortcut))
        } else {
            list.append(L("click the Translate button"))
            list.append(L("press ⌘C twice"))
            list.append(Lf("press %@", shortcut))
        }
        list.append(L("right-click → Services → Translate with Glance Translate"))
        return list.joined(separator: " · ")
    }
}

private struct FeatureRow: View {
    let icon: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(color.gradient))
            VStack(alignment: .leading, spacing: 2) {
                Text(L(title)).font(.system(size: 14, weight: .semibold))
                Text(L(detail)).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct OnboardingStep: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 3) {
                Text(L(title)).font(.system(size: 14, weight: .semibold))
                Text(L(detail)).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
