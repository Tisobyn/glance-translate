#if !APPSTORE
import ComposableArchitecture
import Foundation

/// Checks GitHub Releases for a newer version and installs it in place.
@Reducer
struct UpdateFeature {
    @ObservableState
    struct State: Equatable {
        enum Status: Equatable {
            case idle
            case checking
            case upToDate
            case available(Release)
            case downloading(Double)
            case installing
            case failed(String)
        }

        var status: Status = .idle
        var lastChecked: Date?
        var autoCheck: Bool
        var currentVersion = ""

        var available: Release? {
            if case .available(let release) = status { return release }
            return nil
        }

        init() {
            autoCheck = UserDefaults.standard.object(forKey: "autoCheckUpdates") as? Bool ?? true
            lastChecked = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date
        }
    }

    enum Action: Equatable, BindableAction {
        case binding(BindingAction<State>)
        case onLaunch
        case checkTapped
        case installTapped
        case checked(Result<Release?, UpdateFailure>, quiet: Bool)
        case progress(Double)
        case installFailed(String)
    }

    private enum CancelID { case check, install }

    @Dependency(\.updater) var updater
    @Dependency(\.date) var date
    @Dependency(\.defaultAppStorage) var defaults

    var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .binding(\.autoCheck):
                defaults.set(state.autoCheck, forKey: "autoCheckUpdates")
                return .none

            case .binding:
                return .none

            case .onLaunch:
                state.currentVersion = updater.currentVersion()
                // Quiet check at launch, at most once a day.
                guard state.autoCheck else { return .none }
                if let last = state.lastChecked, date.now.timeIntervalSince(last) < 24 * 60 * 60 { return .none }
                return check(&state, quiet: true)

            case .checkTapped:
                state.currentVersion = updater.currentVersion()
                return check(&state, quiet: false)

            case .checked(let result, let quiet):
                switch result {
                case .success(let release):
                    state.lastChecked = date.now
                    defaults.set(state.lastChecked, forKey: "lastUpdateCheck")
                    if let release, Self.isNewer(release.version, than: state.currentVersion) {
                        state.status = .available(release)
                    } else {
                        state.status = .upToDate
                    }
                case .failure(let failure):
                    state.status = quiet ? .idle : .failed(failure.message)
                }
                return .none

            case .installTapped:
                guard let release = state.available else { return .none }
                guard !updater.isDevBuild() else {
                    state.status = .failed("This copy runs from the project folder. Use ./build.sh install, or install the DMG.")
                    return .none
                }
                state.status = .downloading(0)
                return .run { send in
                    do {
                        try await updater.install(release) { progress in
                            Task { await send(.progress(progress)) }
                        }
                    } catch {
                        await send(.installFailed(error.localizedDescription))
                    }
                }
                .cancellable(id: CancelID.install)

            case .progress(let value):
                guard case .downloading = state.status else { return .none }
                state.status = value >= 1 ? .installing : .downloading(value)
                return .none

            case .installFailed(let message):
                state.status = .failed(message)
                return .none
            }
        }
    }

    private func check(_ state: inout State, quiet: Bool) -> Effect<Action> {
        switch state.status {
        case .checking, .downloading, .installing: return .none
        default: break
        }
        state.status = .checking
        return .run { send in
            do {
                await send(.checked(.success(try await updater.fetchLatest()), quiet: quiet))
            } catch {
                await send(.checked(.failure(UpdateFailure(message: error.localizedDescription)), quiet: quiet))
            }
        }
        .cancellable(id: CancelID.check)
    }

    /// "1.10" > "1.9", "1.0.1" > "1.0", "1.0" == "1".
    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = UpdaterLive.clean(a).split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        let pb = UpdaterLive.clean(b).split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}

/// A failed check, in a form an action can carry.
struct UpdateFailure: Error, Equatable {
    let message: String
}
#endif
