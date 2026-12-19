import Synchronization

/// Runs `operation`, throwing `error` if it doesn't finish within `seconds`.
///
/// Unlike a task group, this does **not** wait for the operation after the deadline: it is cancelled and
/// abandoned. That matters for bridged Objective-C calls (e.g. `SCStream.startCapture()`) that ignore
/// cancellation and may never call back. An abandoned operation keeps running; callers must make its
/// late side effects harmless (see `ScreenRecorder`'s `StartAttempt`).
public func withTimeout<T: Sendable>(
    seconds: Double,
    error: any Error & Sendable,
    _ operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    let gate = ResumeGate<T>()
    return try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { continuation in
            gate.install(continuation)
            let work = Task {
                do { gate.resume(with: .success(try await operation())) } catch { gate.resume(with: .failure(error)) }
            }
            gate.onDeadline { work.cancel() }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                if gate.resume(with: .failure(error)) { gate.fireDeadline() }
            }
        }
    } onCancel: {
        gate.resume(with: .failure(CancellationError()))
        gate.fireDeadline()
    }
}

/// Resumes a continuation at most once, from whichever side finishes first.
private final class ResumeGate<T: Sendable>: Sendable {
    private struct State {
        var continuation: CheckedContinuation<T, Error>?
        var pending: Result<T, Error>?
        var done = false
        var deadlineAction: (@Sendable () -> Void)?
    }
    private let state = Mutex(State())

    func install(_ continuation: CheckedContinuation<T, Error>) {
        let pending: Result<T, Error>? = state.withLock { s in
            if let p = s.pending { s.pending = nil; return p }
            s.continuation = continuation
            return nil
        }
        if let pending { continuation.resume(with: pending) }
    }

    /// Returns true if this call won.
    @discardableResult
    func resume(with result: Result<T, Error>) -> Bool {
        let continuation: CheckedContinuation<T, Error>?? = state.withLock { s in
            guard !s.done else { return .none }
            s.done = true
            if let c = s.continuation { s.continuation = nil; return .some(c) }
            s.pending = result // cancelled before the continuation was installed
            return .some(nil)
        }
        switch continuation {
        case .none: return false
        case .some(let c): c?.resume(with: result); return true
        }
    }

    func onDeadline(_ action: @escaping @Sendable () -> Void) { state.withLock { $0.deadlineAction = action } }
    func fireDeadline() { state.withLock { $0.deadlineAction }?() }
}
