import Observation

/// Stops an `observeChanges` loop.
@MainActor
final class ObservationToken {
    fileprivate var isCancelled = false
    func cancel() { isCancelled = true }
}

/// Runs `apply` now, and again each time something it read changes (like SwiftUI does for a view body).
/// This is how the AppKit windows follow the state of a store.
@MainActor
func observeChanges(_ apply: @escaping @MainActor () -> Void) -> ObservationToken {
    let token = ObservationToken()
    func run() {
        guard !token.isCancelled else { return }
        withObservationTracking {
            apply()
        } onChange: {
            // onChange fires just before the value changes: wait a moment so we see the new value.
            Task { @MainActor in run() }
        }
    }
    run()
    return token
}
