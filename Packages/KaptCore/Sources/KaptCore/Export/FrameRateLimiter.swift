import CoreMedia

/// Keeps the first frame of each `1/fps` slot; works for variable-frame-rate input.
public struct FrameRateLimiter: Sendable {
    private let fps: Double
    private let start: CMTime
    private var lastSlot = Int.min

    public init(fps: Int, start: CMTime) {
        self.fps = Double(fps)
        self.start = start
    }

    public mutating func shouldKeep(_ pts: CMTime) -> Bool {
        let slot = Int(((pts - start).seconds * fps + 1e-6).rounded(.down))
        guard slot > lastSlot else { return false }
        lastSlot = slot
        return true
    }
}
