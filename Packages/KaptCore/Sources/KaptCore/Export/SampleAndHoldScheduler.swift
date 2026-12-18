import CoreMedia

/// Maps variable-frame-rate source frames onto a constant-rate output (needed for y4m).
///
/// Output slot `k` is at `start + k/fps` and shows the latest source frame with PTS ≤ that time;
/// slots before the first frame show the first frame.
public struct SampleAndHoldScheduler: Sendable {
    private let start: Double
    private let fps: Double
    public let totalFrames: Int
    private var nextSlot = 0

    public init(start: CMTime, end: CMTime, fps: Int) {
        self.start = start.seconds
        self.fps = Double(fps)
        totalFrames = max(0, Int(((end - start).seconds * Double(fps) - 1e-9).rounded(.up)))
    }

    /// Call for every source frame except the first. Returns how many slots the *previous* frame fills.
    public mutating func emitCount(beforeFrameAt pts: CMTime) -> Int {
        let upTo = min(totalFrames, max(0, Int(((pts.seconds - start) * fps - 1e-9).rounded(.up))))
        let count = max(0, upTo - nextSlot)
        nextSlot += count
        return count
    }

    /// After the last source frame: how many slots it fills.
    public mutating func finalEmitCount() -> Int {
        let count = totalFrames - nextSlot
        nextSlot = totalFrames
        return count
    }
}
