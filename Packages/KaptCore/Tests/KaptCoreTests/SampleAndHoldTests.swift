import CoreMedia
import Testing
@testable import KaptCore

@Test func scheduleFillsSlots() {
    var s = SampleAndHoldScheduler(start: .zero, end: .seconds(1), fps: 10)
    #expect(s.totalFrames == 10)
    let a = s.emitCount(beforeFrameAt: .seconds(0.25))
    let b = s.emitCount(beforeFrameAt: .seconds(0.9))
    let c = s.finalEmitCount()
    #expect([a, b, c] == [3, 6, 1] as [Int])
}

@Test func scheduleExactBoundaryGoesToNewFrame() {
    var s = SampleAndHoldScheduler(start: .zero, end: .seconds(1), fps: 10)
    let n = s.emitCount(beforeFrameAt: .seconds(0.2))
    #expect(n == 2)
}

@Test func scheduleStaticClipHoldsSingleFrame() {
    var s = SampleAndHoldScheduler(start: .zero, end: .seconds(3), fps: 15)
    let n = s.finalEmitCount()
    #expect(n == 45)
}

@Test func scheduleIgnoresFramesPastEnd() {
    var s = SampleAndHoldScheduler(start: .seconds(1), end: .seconds(2), fps: 10)
    let a = s.emitCount(beforeFrameAt: .seconds(5))
    let b = s.finalEmitCount()
    #expect([a, b] == [10, 0] as [Int])
}
