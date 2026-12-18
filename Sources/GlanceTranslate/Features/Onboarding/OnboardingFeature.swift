import ComposableArchitecture
import Foundation

/// The welcome window, shown once on the first launch: what the app does, how to use it, what to allow.
@Reducer
struct OnboardingFeature {
    @ObservableState
    struct State: Equatable {
        var page = 0
    }

    enum Action: Equatable {
        case continueTapped
        case getStartedTapped
        case delegate(Delegate)

        enum Delegate: Equatable { case finished }
    }

    static let lastPage = 2


    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .continueTapped:
                state.page = min(state.page + 1, Self.lastPage)
                return .none

            case .getStartedTapped:
                return .send(.delegate(.finished))

            case .delegate:
                return .none
            }
        }
    }
}
