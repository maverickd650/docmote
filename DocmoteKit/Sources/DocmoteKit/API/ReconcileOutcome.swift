import Foundation

/// How far a reconcile got in the time allowed.
public enum ReconcileOutcome: Equatable, Sendable {
    case finished(Run)
    /// doco-cd accepted the reconcile, but its result wasn't known in time.
    case pending

    public var isFailure: Bool {
        if case .finished(let run) = self { run.status == .failed } else { false }
    }

    /// One sentence, fit to be read aloud.
    public func summary(of source: DeploymentSource) -> String {
        guard case .finished(let run) = self else {
            return "Started reconciling \(source.displayName). Check Docmote for the result."
        }
        let detail = run.message.flatMap { $0.isEmpty ? nil : ": \($0)" } ?? "."
        return switch run.status {
        case .succeeded: "Reconciled \(source.displayName)."
        case .failed: "Reconciling \(source.displayName) failed\(detail)"
        case .skipped: "Nothing was deployed from \(source.displayName)\(detail)"
        default: "Reconciling \(source.displayName) ended as \(run.status.rawValue)\(detail)"
        }
    }
}

extension DocoClient {
    /// Starts a reconcile, then waits up to `limit` for it to end.
    ///
    /// Throws only if it couldn't be started. After that it's running whether or not
    /// its progress can be read, so trouble reading it is reported as `pending`.
    public func reconcile(
        _ source: DeploymentSource, waitingUpTo limit: Duration, checkingEvery interval: Duration = .seconds(1)
    ) async throws -> ReconcileOutcome {
        let id = try await reconcile(source)
        let deadline = ContinuousClock.now + limit
        while ContinuousClock.now < deadline {
            if let run = try? await run(id: id), !run.status.isActive { return .finished(run) }
            do { try await Task.sleep(for: interval) } catch { break }
        }
        return .pending
    }
}
