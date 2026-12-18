import Testing
@testable import KaptCore

@Test func timeoutThrowsGivenError() async {
    await #expect(throws: RecordingError.startTimedOut) {
        try await withTimeout(seconds: 0.1, error: RecordingError.startTimedOut) {
            try await Task.sleep(for: .seconds(5)); return 1
        }
    }
}

@Test func timeoutReturnsValue() async throws {
    #expect(try await withTimeout(seconds: 1, error: RecordingError.startTimedOut) { 42 } == 42)
}

@Test func timeoutPropagatesOperationError() async {
    await #expect(throws: RecordingError.displayNotFound) {
        try await withTimeout(seconds: 1, error: RecordingError.startTimedOut) { () async throws -> Int in
            throw RecordingError.displayNotFound
        }
    }
}
