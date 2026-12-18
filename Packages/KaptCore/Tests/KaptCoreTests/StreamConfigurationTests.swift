import CoreMedia
import ScreenCaptureKit
import Testing
@testable import KaptCore

@Test func streamConfigurationValues() {
    let c = StreamConfigurationFactory.make(
        target: CaptureTarget(displayID: 1, sourceRect: CGRect(x: 10, y: 20, width: 101, height: 57), scale: 2),
        options: RecordingOptions(fps: 60, showsCursor: false, highlightsClicks: true, capturesSystemAudio: true, microphoneDeviceID: "mic-1"))
    #expect(c.sourceRect == CGRect(x: 10, y: 20, width: 101, height: 57))
    #expect(c.width == 202 && c.height == 114)
    #expect(c.minimumFrameInterval == CMTime(value: 1, timescale: 60))
    #expect(!c.showsCursor)
    #expect(c.showMouseClicks)
    #expect(c.capturesAudio && c.excludesCurrentProcessAudio)
    #expect(c.sampleRate == 48_000 && c.channelCount == 2)
    #expect(c.captureMicrophone && c.microphoneCaptureDeviceID == "mic-1")
    #expect(c.pixelFormat == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
    #expect(c.queueDepth == 8)
}

@Test func microphoneOffWhenNoDevice() {
    let c = StreamConfigurationFactory.make(
        target: CaptureTarget(displayID: 1, sourceRect: CGRect(x: 0, y: 0, width: 100, height: 100), scale: 1),
        options: RecordingOptions())
    #expect(!c.captureMicrophone)
    #expect(!c.capturesAudio)
    #expect(c.showsCursor)
    #expect(c.minimumFrameInterval == CMTime(value: 1, timescale: 30))
}

@Test func capturesInBT709() {
    let c = StreamConfigurationFactory.make(
        target: CaptureTarget(displayID: 1, sourceRect: CGRect(x: 0, y: 0, width: 100, height: 100), scale: 1),
        options: RecordingOptions())
    #expect(c.colorSpaceName == CGColorSpace.itur_709)
    #expect(c.colorMatrix == CGDisplayStream.yCbCrMatrix_ITU_R_709_2)
}
