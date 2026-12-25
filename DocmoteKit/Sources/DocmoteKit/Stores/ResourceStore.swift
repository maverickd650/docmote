import Observation

/// Loads one value and remembers the last good copy, so a failed refresh doesn't blank the screen.
@MainActor @Observable
public final class ResourceStore<Value: Sendable & Equatable> {
    public private(set) var value: Value?
    public private(set) var error: DocoError?
    public private(set) var isLoading = false

    @ObservationIgnored private var generation = 0

    public init() {}

    /// If loads overlap, only the most recently started one is kept.
    public func load(_ fetch: @Sendable () async throws -> Value) async {
        generation += 1
        let current = generation
        isLoading = true
        do {
            let fresh = try await fetch()
            guard current == generation else { return }
            // Assigning redraws the screen even if nothing changed, and most refreshes change nothing.
            if value != fresh { value = fresh }
            if error != nil { error = nil }
        } catch {
            guard current == generation else { return }
            let error = DocoError.wrapping(error)
            if error != .cancelled, error != self.error { self.error = error }
        }
        isLoading = false
    }

    public func reset() {
        generation += 1
        value = nil
        error = nil
        isLoading = false
    }
}
