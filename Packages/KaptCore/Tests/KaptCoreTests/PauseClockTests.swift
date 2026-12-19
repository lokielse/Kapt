import CoreMedia
import Testing
@testable import KaptCore

@Test func adjustSubtractsPausedTime() {
    var c = PauseClock()
    c.pause(at: .seconds(1)); c.resume(at: .seconds(3))
    #expect(c.adjust(.seconds(0.5)) == nil)
    #expect(c.adjust(.seconds(4)) == .seconds(2))
}

@Test func adjustIsNilWhilePaused() {
    var c = PauseClock()
    c.pause(at: .seconds(1))
    #expect(c.isPaused)
    #expect(c.adjust(.seconds(1.5)) == nil)
}

@Test func adjustPassesThroughWhenNeverPaused() {
    #expect(PauseClock().adjust(.seconds(2)) == .seconds(2))
}

@Test func pausesAccumulate() {
    var c = PauseClock()
    c.pause(at: .seconds(1)); c.resume(at: .seconds(2))
    c.pause(at: .seconds(3)); c.resume(at: .seconds(5))
    #expect(c.adjust(.seconds(6)) == .seconds(3))
}
