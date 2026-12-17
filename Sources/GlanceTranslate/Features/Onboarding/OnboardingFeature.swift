import ComposableArchitecture
import Foundation

/// The welcome window, shown once on the first launch: what the app does, how to use it, what to allow.
@Reducer
struct OnboardingFeature {
    @ObservableState
    struct State: Equatable {
        var page = 0
        /// Is Accessibility allowed? Checked again every second.
        var trusted = true
    }

    enum Action: Equatable {
        case task
        case continueTapped
        case getStartedTapped
        case grantAccessTapped
        case trustedChecked(Bool)
        case delegate(Delegate)

        enum Delegate: Equatable { case finished }
    }

    static let lastPage = 2

    @Dependency(\.text) var text
    @Dependency(\.system) var system
    @Dependency(\.continuousClock) var clock

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .task:
                state.trusted = text.isTrusted(false)
                return .run { send in
                    for await _ in clock.timer(interval: .seconds(1)) {
                        await send(.trustedChecked(text.isTrusted(false)))
                    }
                }

            case .continueTapped:
                state.page = min(state.page + 1, Self.lastPage)
                return .none

            case .getStartedTapped:
                return .send(.delegate(.finished))

            case .grantAccessTapped:
                _ = text.isTrusted(true)
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    system.open(url)
                }
                return .none

            case .trustedChecked(let trusted):
                state.trusted = trusted
                return .none

            case .delegate:
                return .none
            }
        }
    }
}
