import CoreMedia
import Testing
@testable import KaptCore

@Test func halvesThirtyToFifteen() {
    var limiter = FrameRateLimiter(fps: 15, start: .zero)
    let kept = (0..<30).filter { limiter.shouldKeep(CMTime(value: CMTimeValue($0), timescale: 30)) }
    #expect(kept.count == 15)
}

@Test func variableRateGaps() {
    var limiter = FrameRateLimiter(fps: 15, start: .zero)
    let kept = [0, 0.5, 0.51].map { limiter.shouldKeep(.seconds($0)) }
    #expect(kept == [true, true, false])
}

@Test func respectsStartOffset() {
    var limiter = FrameRateLimiter(fps: 10, start: .seconds(1))
    let kept = [1.0, 1.05, 1.1].map { limiter.shouldKeep(.seconds($0)) }
    #expect(kept == [true, false, true])
}
