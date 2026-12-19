import Foundation
import Testing
@testable import KaptCore

private let u = URL(filePath: "/tmp/r.mov")

struct Transition: Sendable, CustomTestStringConvertible {
    let from: SessionState, event: SessionEvent, to: SessionState
    var testDescription: String { "\(from) + \(event) → \(to)" }
}

private let table: [Transition] = [
    .init(from: .idle, event: .beginSelection, to: .selecting),
    .init(from: .selecting, event: .cancel, to: .idle),
    .init(from: .selecting, event: .confirmSelection, to: .starting),
    .init(from: .starting, event: .recordingStarted, to: .recording),
    .init(from: .starting, event: .startFailed("x"), to: .failed("x")),
    .init(from: .recording, event: .pause, to: .paused),
    .init(from: .recording, event: .stop, to: .finishing),
    .init(from: .recording, event: .cancel, to: .idle),
    .init(from: .paused, event: .resume, to: .recording),
    .init(from: .paused, event: .stop, to: .finishing),
    .init(from: .paused, event: .cancel, to: .idle),
    .init(from: .finishing, event: .recordingFinished(u), to: .idle),
    .init(from: .finishing, event: .recordingFailed("y"), to: .failed("y")),
    .init(from: .failed("x"), event: .dismissError, to: .idle),
    // Invalid events are no-ops (double clicks on the menu bar while starting/finishing).
    .init(from: .starting, event: .stop, to: .starting),
    .init(from: .finishing, event: .stop, to: .finishing),
    .init(from: .finishing, event: .beginSelection, to: .finishing),
    .init(from: .recording, event: .beginSelection, to: .recording),
    .init(from: .idle, event: .stop, to: .idle),
    .init(from: .starting, event: .pause, to: .starting),
]

@Suite struct CaptureStateTests {
    @Test(arguments: table)
    func transition(_ t: Transition) {
        #expect(SessionReducer.reduce(t.from, t.event) == t.to)
    }

    @Test func shortcutMapping() {
        #expect(SessionReducer.shortcutEvent(for: .idle, hasSelection: false) == .beginSelection)
        #expect(SessionReducer.shortcutEvent(for: .selecting, hasSelection: true) == .confirmSelection)
        #expect(SessionReducer.shortcutEvent(for: .selecting, hasSelection: false) == nil)
        #expect(SessionReducer.shortcutEvent(for: .recording, hasSelection: true) == .stop)
        #expect(SessionReducer.shortcutEvent(for: .paused, hasSelection: true) == .stop)
        #expect(SessionReducer.shortcutEvent(for: .starting, hasSelection: true) == nil)
        #expect(SessionReducer.shortcutEvent(for: .finishing, hasSelection: true) == nil)
        #expect(SessionReducer.shortcutEvent(for: .failed("x"), hasSelection: true) == nil)
    }
}
