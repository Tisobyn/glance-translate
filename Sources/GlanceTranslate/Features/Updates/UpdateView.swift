#if !APPSTORE
import ComposableArchitecture
import SwiftUI

/// The "Updates" card in Settings → General.
struct UpdatesCard: View {
    @Bindable var store: StoreOf<UpdateFeature>

    var body: some View {
        Card(title: "Updates") {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).font(.system(size: 13, weight: .medium))
                    Text(verbatim: detail)
                        .font(.system(size: 11))
                        .foregroundStyle(isError ? Color.red : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                actions
            }
            if case .downloading(let progress) = store.status {
                ProgressView(value: progress)
            }
            if let release = store.available, !release.notes.isEmpty {
                ScrollView {
                    Text(RichText.display(release.notes))
                        .font(.system(size: 11))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 90)
            }
            Divider()
            Toggle("Check for updates automatically", isOn: $store.autoCheck)
                .toggleStyle(.switch)
        }
    }

    private var isError: Bool {
        if case .failed = store.status { return true }
        return false
    }

    private var title: String {
        switch store.status {
        case .available(let r): return String(localized: "Version \(r.version) is available")
        case .downloading: return String(localized: "Downloading update…")
        case .installing: return String(localized: "Installing… the app will restart")
        default: return String(localized: "Glance Translate \(store.currentVersion)")
        }
    }

    private var detail: String {
        switch store.status {
        case .checking: return String(localized: "Checking…")
        case .upToDate: return String(localized: "You have the latest version.")
        case .available: return String(localized: "You have \(store.currentVersion).")
        case .failed(let msg): return msg
        case .downloading(let p): return "\(Int(p * 100))%"
        case .installing: return String(localized: "Replacing the app.")
        case .idle:
            if let last = store.lastChecked {
                return String(localized: "Last checked \(last.formatted(.relative(presentation: .named))).")
            }
            return String(localized: "Not checked yet.")
        }
    }

    @ViewBuilder private var actions: some View {
        switch store.status {
        case .available(let r):
            Button("Release Notes") { NSWorkspace.shared.open(r.pageURL) }
            Button("Install & Restart") { store.send(.installTapped) }
                .buttonStyle(.borderedProminent)
        case .checking, .downloading, .installing:
            ProgressView().controlSize(.small)
        default:
            Button("Check Now") { store.send(.checkTapped) }
        }
    }
}
#endif
