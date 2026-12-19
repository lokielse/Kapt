import CoreMedia
import Foundation
import Testing
@testable import KaptCore

private let hd = PixelSize(width: 1920, height: 1080)

@Suite struct OutputSizeTests {
    @Test func presetsFollowKapRounding() {
        #expect(OutputSize.preset(percent: 50, source: hd) == PixelSize(width: 960, height: 540))
        #expect(OutputSize.preset(percent: 33, source: hd) == PixelSize(width: 634, height: 357)) // ceil for landscape
        #expect(OutputSize.preset(percent: 50, source: PixelSize(width: 1080, height: 1920)) == PixelSize(width: 540, height: 960))
        #expect(OutputSize.preset(percent: 33, source: PixelSize(width: 1080, height: 1920)) == PixelSize(width: 356, height: 632)) // floor for portrait
        #expect(OutputSize.percents == [100, 75, 50, 33, 25, 20, 10])
    }

    @Test func fittingClamps() {
        #expect(OutputSize.fitting(width: 99999, source: hd) == (PixelSize(width: 1920, height: 1080), true))
        #expect(OutputSize.fitting(width: 0, source: hd) == (PixelSize(width: 2, height: 2), true))
        #expect(OutputSize.fitting(width: 1280, source: hd) == (PixelSize(width: 1280, height: 720), false))
        #expect(OutputSize.fitting(height: 720, source: hd) == (PixelSize(width: 1280, height: 720), false))
        #expect(OutputSize.fitting(height: -5, source: hd).clamped)
    }

    @Test func labels() {
        #expect(OutputSize.label(for: hd, source: hd) == "1920 x 1080 (Original)")
        #expect(OutputSize.label(for: PixelSize(width: 960, height: 540), source: hd) == "960 x 540 (50%)")
        #expect(OutputSize.percentLabel(width: 960, source: hd) == "50%")
    }
}

@Suite struct FrameRateOptionsTests {
    @Test func cappedAtSource() {
        #expect(FrameRateOptions.values(sourceFPS: 30) == [5, 10, 12, 15, 20, 24, 25, 30])
        #expect(Array(FrameRateOptions.values(sourceFPS: 60).suffix(2)) == [50, 60])
        #expect(FrameRateOptions.values(sourceFPS: 48).contains(48))
        #expect(FrameRateOptions.values(sourceFPS: 48).last == 48)
        #expect(FrameRateOptions.values(sourceFPS: 0) == [5])
    }
}

@Suite struct RecordingNameTests {
    @Test func kapFormat() {
        let date = Date(timeIntervalSince1970: 1_797_675_330) // 2026-12-19 10:15:30 UTC
        let utc = TimeZone(identifier: "UTC")!
        #expect(RecordingName.make(date: date, ext: "gif", timeZone: utc) == "Kapt 2026-12-19 at 10.15.30.gif")
        #expect(RecordingName.make(date: date, timeZone: utc) == "Kapt 2026-12-19 at 10.15.30")
    }
}

@Suite(.serialized) struct SizeEstimatorTests {
    private func options(_ range: CMTimeRange) -> ExportOptions {
        ExportOptions(format: .mp4H264, timeRange: range, fps: 30, size: PixelSize(width: 320, height: 240), isMuted: true)
    }

    private func actualSize(source: URL, range: CMTimeRange) async throws -> Int64 {
        let out = tmp("actual.mp4")
        try await ExportService().export(source: source, options: options(range), to: out) { _ in }
        return try Int64(out.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
    }

    @Test func extrapolatesWithinForty() async throws {
        let src = try await TestMedia.makeRecording(at: tmp("est.mov"), size: PixelSize(width: 320, height: 240), fps: 30,
                                                     seconds: 6, audio: [])
        let range = CMTimeRange(start: .zero, duration: .seconds(6))
        let estimate = try await SizeEstimator(service: ExportService()).estimate(source: src, options: options(range))
        let actual = try await actualSize(source: src, range: range)
        #expect(Double(estimate) > Double(actual) * 0.6)
        #expect(Double(estimate) < Double(actual) * 1.4)
    }

    @Test func shortClipExportsWholeRange() async throws {
        let src = try await TestMedia.makeRecording(at: tmp("short.mov"), size: PixelSize(width: 320, height: 240), fps: 30,
                                                     seconds: 1.5, audio: [])
        let range = CMTimeRange(start: .zero, duration: .seconds(1.5))
        let estimate = try await SizeEstimator(service: ExportService()).estimate(source: src, options: options(range))
        let actual = try await actualSize(source: src, range: range)
        #expect(abs(Double(estimate) - Double(actual)) <= Double(actual) * 0.05)
    }
}
