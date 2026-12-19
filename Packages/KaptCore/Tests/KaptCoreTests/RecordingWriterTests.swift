import AVFoundation
import Testing
@testable import KaptCore

private let small = PixelSize(width: 320, height: 200)
private let frame = 1.0 / 30

private func duration(_ url: URL) async throws -> Double {
    try await AVURLAsset(url: url).load(.duration).seconds
}

private func videoFrame(_ i: Int) -> CMSampleBuffer {
    TestMedia.videoSampleBuffer(pts: CMTime(value: CMTimeValue(i), timescale: 30), size: small, rgb: (UInt8(i % 255), 0, 0))
}

@Test func writesVideoOnlyFile() async throws {
    let url = try await TestMedia.makeRecording(at: tmp("a.mov"), size: small, fps: 30, seconds: 2, audio: [])
    let asset = AVURLAsset(url: url)
    #expect(abs(try await duration(url) - 2.0) <= frame + 0.001)
    #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
    #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
    let track = try await asset.loadTracks(withMediaType: .video)[0]
    #expect(try await track.load(.naturalSize) == CGSize(width: 320, height: 200))
}

@Test func pauseRemovesGap() async throws {
    let w = try RecordingWriter(url: tmp("p.mov"), size: small, fps: 30, audioSources: [], realTime: false)
    for i in 0...90 {
        if i == 30 { w.pause(at: .seconds(1)) }
        if i == 60 { w.resume(at: .seconds(2)) }
        w.appendVideo(videoFrame(i))
    }
    let url = try await w.finish(at: .seconds(3))
    #expect(abs(try await duration(url) - 2.0) <= frame + 0.001)
}

@Test func writesTwoAudioTracks() async throws {
    let url = try await TestMedia.makeRecording(at: tmp("t.mov"), size: small, fps: 30, seconds: 2, audio: [.system, .microphone])
    let tracks = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)
    #expect(tracks.count == 2)
    for track in tracks {
        let range = try await track.load(.timeRange)
        #expect(abs(range.duration.seconds - 2.0) <= 0.05)
    }
}

@Test func finishWithoutFramesThrows() async throws {
    let w = try RecordingWriter(url: tmp("e.mov"), size: PixelSize(width: 64, height: 64), fps: 30, audioSources: [])
    await #expect(throws: RecordingError.noFrames) { try await w.finish(at: nil) }
}

@Test func finishExtendsLastFrameToStopTime() async throws {
    let w = try RecordingWriter(url: tmp("s.mov"), size: small, fps: 30, audioSources: [], realTime: false)
    w.appendVideo(TestMedia.videoSampleBuffer(pts: .seconds(0), size: small, rgb: (10, 10, 10)))
    w.appendVideo(TestMedia.videoSampleBuffer(pts: .seconds(0.1), size: small, rgb: (20, 20, 20)))
    let url = try await w.finish(at: .seconds(3))
    #expect(abs(try await duration(url) - 3.0) <= frame + 0.001)
}

@Test func stopWhilePausedEndsAtPause() async throws {
    let w = try RecordingWriter(url: tmp("sp.mov"), size: small, fps: 30, audioSources: [], realTime: false)
    for i in 0..<30 { w.appendVideo(videoFrame(i)) }
    w.pause(at: .seconds(1.5))
    let url = try await w.finish(at: .seconds(4))
    #expect(abs(try await duration(url) - 1.5) <= frame + 0.001)
}

@Test func finishAfterAbruptStopIsPlayable() async throws {
    let w = try RecordingWriter(url: tmp("x.mov"), size: small, fps: 30, audioSources: [], realTime: false)
    for i in 0..<10 { w.appendVideo(videoFrame(i)) }
    let url = try await w.finish(at: nil)
    let asset = AVURLAsset(url: url)
    #expect(try await asset.load(.isPlayable))
    #expect(abs(try await duration(url) - 10 * frame) <= frame + 0.001)
}

@Test func abruptStopKeepsAudioOnStaticScreen() async throws {
    let w = try RecordingWriter(url: tmp("as.mov"), size: small, fps: 30, audioSources: [.microphone], realTime: false)
    w.appendVideo(TestMedia.videoSampleBuffer(pts: .zero, size: small, rgb: (10, 10, 10)))
    for i in 0..<(3 * 48_000 / 1_600) {
        w.appendAudio(TestMedia.audioSampleBuffer(pts: CMTime(value: CMTimeValue(i * 1_600), timescale: 48_000), frames: 1_600),
                      from: .microphone)
    }
    let url = try await w.finish(at: nil)
    #expect(abs(try await duration(url) - 3.0) <= frame + 0.001)
}

@Test func cancelRemovesFile() async throws {
    let url = tmp("c.mov")
    let w = try RecordingWriter(url: url, size: small, fps: 30, audioSources: [], realTime: false)
    for i in 0..<10 { w.appendVideo(videoFrame(i)) }
    w.cancel()
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
