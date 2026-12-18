import AVFoundation
import Foundation
import Synchronization
import Testing
@testable import KaptCore

private let sourceSize = PixelSize(width: 640, height: 400)
private let frame = 1.0 / 30

private func makeSource(seconds: Double = 3) async throws -> URL {
    try await TestMedia.makeRecording(at: tmp("src.mov"), size: sourceSize, fps: 30, seconds: seconds, audio: [.system, .microphone])
}

private func options(_ format: ExportFormat = .mp4H264, from start: Double = 0, to end: Double = 3,
                     fps: Int = 30, size: PixelSize = sourceSize, muted: Bool = false) -> ExportOptions {
    ExportOptions(format: format,
                  timeRange: CMTimeRange(start: .seconds(start), end: .seconds(end)),
                  fps: fps, size: size, isMuted: muted)
}

private func export(_ source: URL, _ options: ExportOptions, to destination: URL = tmp("out.mp4"),
                    progress: @escaping ExportProgress = { _ in }) async throws -> URL {
    try await VideoExporter().export(source: source, options: options, to: destination, progress: progress)
    return destination
}

@Test func exportsTrimmedH264() async throws {
    let out = try await export(try await makeSource(), options(from: 0.5, to: 2.5))
    #expect(abs(try await MediaProbe.duration(out) - 2.0) <= frame + 0.001)
    #expect(try await MediaProbe.codec(out) == FourCharCode("avc1"))
    #expect(try await MediaProbe.size(out) == CGSize(width: 640, height: 400))
}

@Test func exportScalesAndDropsFps() async throws {
    let out = try await export(try await makeSource(), options(from: 0, to: 2, fps: 15, size: PixelSize(width: 320, height: 200)))
    #expect(try await MediaProbe.size(out) == CGSize(width: 320, height: 200))
    #expect(abs(try await MediaProbe.videoSampleCount(out) - 30) <= 1)
}

@Test func hevcUsesHvc1Tag() async throws {
    let out = try await export(try await makeSource(), options(.mp4HEVC))
    #expect(try await MediaProbe.codec(out) == FourCharCode("hvc1"))
}

@Test func unmutedMixesToOneAudioTrack() async throws {
    let out = try await export(try await makeSource(), options())
    #expect(try await MediaProbe.audioTrackCount(out) == 1)
}

@Test func mutedHasNoAudio() async throws {
    let out = try await export(try await makeSource(), options(muted: true))
    #expect(try await MediaProbe.audioTrackCount(out) == 0)
}

@Test func exportEvensOddRequestedSize() async throws {
    let out = try await export(try await makeSource(), options(size: PixelSize(width: 321, height: 201)))
    #expect(try await MediaProbe.size(out) == CGSize(width: 320, height: 200))
}

@Test func exportClampsRangeToDuration() async throws {
    let out = try await export(try await makeSource(), options(from: 2, to: 10))
    #expect(abs(try await MediaProbe.duration(out) - 1.0) <= frame + 0.001)
}

@Test func exportRejectsEmptyRange() async throws {
    let source = try await makeSource()
    await #expect(throws: ExportError.emptyRange) { _ = try await export(source, options(from: 1.0, to: 1.01)) }
}

@Test func exportOverwritesExistingFile() async throws {
    let destination = tmp("exists.mp4")
    try Data("junk".utf8).write(to: destination)
    let out = try await export(try await makeSource(), options(), to: destination)
    #expect(try await AVURLAsset(url: out).load(.isPlayable))
}

@Test func progressIsMonotonicAndEndsAtOne() async throws {
    let values = Mutex<[Double]>([])
    _ = try await export(try await makeSource(), options(), progress: { p in values.withLock { $0.append(p) } })
    let collected = values.withLock { $0 }
    #expect(collected.count > 2)
    #expect(collected == collected.sorted())
    #expect(collected.last == 1.0)
}

@Test func cancelDeletesFile() async throws {
    let source = try await makeSource(seconds: 3)
    let destination = tmp("cancel.mp4")
    let started = Mutex(false)
    let release = DispatchSemaphore(value: 0)
    let task = Task {
        try await VideoExporter().export(source: source, options: options(), to: destination) { _ in
            let first = started.withLock { s -> Bool in defer { s = true }; return !s }
            if first { _ = release.wait(timeout: .now() + 5) }
        }
    }
    while !started.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(5)) }
    task.cancel()
    release.signal()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(!FileManager.default.fileExists(atPath: destination.path))
}
