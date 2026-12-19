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
    .init(from: .finishing, event: .recordingFinished(u), to: .editing(u)),
    .init(from: .finishing, event: .recordingFailed("y"), to: .failed("y")),
    .init(from: .editing(u), event: .export, to: .exporting(u)),
    .init(from: .editing(u), event: .closeEditor, to: .idle),
    .init(from: .exporting(u), event: .exportFinished, to: .editing(u)),
    .init(from: .exporting(u), event: .exportFailed("z"), to: .editing(u)),
    .init(from: .exporting(u), event: .cancel, to: .editing(u)),
    .init(from: .failed("x"), event: .dismissError, to: .idle),
]

@Test(arguments: table)
func transition(_ t: Transition) {
    #expect(SessionReducer.reduce(t.from, t.event) == t.to)
}

@Test func invalidEventKeepsState() {
    #expect(SessionReducer.reduce(.idle, .stop) == .idle)
    #expect(SessionReducer.reduce(.editing(u), .beginSelection) == .editing(u))
    #expect(SessionReducer.reduce(.starting, .pause) == .starting)
}

@Test func shortcutMapping() {
    #expect(SessionReducer.shortcutEvent(for: .idle) == .beginSelection)
    #expect(SessionReducer.shortcutEvent(for: .selecting) == .confirmSelection)
    #expect(SessionReducer.shortcutEvent(for: .recording) == .stop)
    #expect(SessionReducer.shortcutEvent(for: .paused) == .stop)
    #expect(SessionReducer.shortcutEvent(for: .finishing) == nil)
    #expect(SessionReducer.shortcutEvent(for: .editing(u)) == nil)
}
