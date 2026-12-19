import CoreMedia
import ScreenCaptureKit

public enum StreamConfigurationFactory {
    public static func make(target: CaptureTarget, options: RecordingOptions) -> SCStreamConfiguration {
        let c = SCStreamConfiguration()
        let pixels = CaptureGeometry.evenPixelSize(points: target.sourceRect.size, scale: target.scale)
        c.sourceRect = target.sourceRect
        c.width = pixels.width
        c.height = pixels.height
        c.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(options.fps))
        c.queueDepth = 8
        c.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        // Capture straight into BT.709 so the recording needs no transfer-function conversion later.
        c.colorSpaceName = CGColorSpace.itur_709
        c.colorMatrix = CGDisplayStream.yCbCrMatrix_ITU_R_709_2
        c.showsCursor = options.showsCursor
        c.showMouseClicks = options.highlightsClicks
        c.capturesAudio = options.capturesSystemAudio
        c.excludesCurrentProcessAudio = true
        c.sampleRate = 48_000
        c.channelCount = 2
        c.captureMicrophone = options.microphoneDeviceID != nil
        c.microphoneCaptureDeviceID = options.microphoneDeviceID
        return c
    }
}
