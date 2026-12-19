import CoreMedia

/// Removes paused intervals from a stream of presentation timestamps.
public struct PauseClock: Sendable {
    public private(set) var isPaused = false
    private var pausedAt: CMTime = .invalid
    private var lastResume: CMTime = .invalid
    private var totalPaused: CMTime = .zero

    public init() {}

    public mutating func pause(at time: CMTime) {
        guard !isPaused else { return }
        isPaused = true
        pausedAt = time
    }

    public mutating func resume(at time: CMTime) {
        guard isPaused else { return }
        isPaused = false
        totalPaused = totalPaused + (time - pausedAt)
        lastResume = time
    }

    /// The timestamp with paused time removed, or `nil` if the buffer belongs to a paused interval
    /// (while paused, or an in-flight buffer older than the last resume).
    public func adjust(_ time: CMTime) -> CMTime? {
        if isPaused { return nil }
        if lastResume.isValid, time < lastResume { return nil }
        return time - totalPaused
    }

    /// The adjusted time at which a recording stopped at `time`. Stopping while paused ends at the pause.
    public func adjustedStopTime(_ time: CMTime) -> CMTime {
        (isPaused ? pausedAt : time) - totalPaused
    }
}
