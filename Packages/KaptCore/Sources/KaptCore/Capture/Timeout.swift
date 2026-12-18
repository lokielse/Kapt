/// Runs `operation`, throwing `error` if it doesn't finish within `seconds`.
/// The operation must respond to cancellation, or the timeout can't return.
public func withTimeout<T: Sendable>(
    seconds: Double,
    error: any Error & Sendable,
    _ operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw error
        }
        defer { group.cancelAll() }
        return try await group.next()!
    }
}
