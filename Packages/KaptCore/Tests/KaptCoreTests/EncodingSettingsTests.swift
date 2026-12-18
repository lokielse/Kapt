import AVFoundation
import Testing
import VideoToolbox
@testable import KaptCore

private func compression(_ s: [String: Any]) -> [String: Any] { s[AVVideoCompressionPropertiesKey] as! [String: Any] }

@Test func exportH264Settings() {
    let s = EncodingSettings.exportVideo(codec: .h264, size: PixelSize(width: 1440, height: 900), fps: 30)
    #expect(s[AVVideoCodecKey] as? AVVideoCodecType == .h264)
    #expect(s[AVVideoWidthKey] as? Int == 1440)
    #expect(s[AVVideoHeightKey] as? Int == 900)
    let cp = compression(s)
    #expect(cp[AVVideoQualityKey] as? Double == 0.70)
    #expect(cp[AVVideoAllowFrameReorderingKey] as? Bool == false)
    #expect(cp[AVVideoMaxKeyFrameIntervalKey] as? Int == 300)
    #expect(cp[AVVideoMaxKeyFrameIntervalDurationKey] as? Double == 10)
    #expect(cp[AVVideoProfileLevelKey] as? String == AVVideoProfileLevelH264HighAutoLevel)
    let color = s[AVVideoColorPropertiesKey] as! [String: String]
    #expect(color[AVVideoColorPrimariesKey] == AVVideoColorPrimaries_ITU_R_709_2)
    #expect(color[AVVideoTransferFunctionKey] == AVVideoTransferFunction_ITU_R_709_2)
    #expect(color[AVVideoYCbCrMatrixKey] == AVVideoYCbCrMatrix_ITU_R_709_2)
}

@Test func exportHEVCSettingsOmitKeyframeDuration() {
    let s = EncodingSettings.exportVideo(codec: .hevc, size: PixelSize(width: 640, height: 400), fps: 60)
    #expect(s[AVVideoCodecKey] as? AVVideoCodecType == .hevc)
    let cp = compression(s)
    #expect(cp[AVVideoQualityKey] as? Double == 0.70)
    #expect(cp[AVVideoAllowFrameReorderingKey] as? Bool == false)
    #expect(cp[AVVideoMaxKeyFrameIntervalKey] as? Int == 600)
    #expect(cp[AVVideoMaxKeyFrameIntervalDurationKey] == nil)
    #expect(cp[AVVideoProfileLevelKey] as? String == kVTProfileLevel_HEVC_Main_AutoLevel as String)
}

@Test func intermediateSettings() {
    let s = EncodingSettings.intermediateVideo(size: PixelSize(width: 2880, height: 1800), fps: 60)
    #expect(s[AVVideoCodecKey] as? AVVideoCodecType == .hevc)
    #expect(s[AVVideoWidthKey] as? Int == 2880)
    let cp = compression(s)
    #expect(cp[AVVideoQualityKey] as? Double == 0.9)
    #expect(cp[AVVideoAllowFrameReorderingKey] as? Bool == false)
    #expect(cp[AVVideoMaxKeyFrameIntervalKey] as? Int == 60)
    #expect(s[AVVideoColorPropertiesKey] != nil)
}

@Test func audioSettings() {
    let i = EncodingSettings.intermediateAudio()
    #expect(i[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
    #expect(i[AVSampleRateKey] as? Double == 48_000)
    #expect(i[AVNumberOfChannelsKey] as? Int == 2)
    #expect(i[AVEncoderBitRateKey] as? Int == 192_000)
    let e = EncodingSettings.exportAudio()
    #expect(e[AVFormatIDKey] as? AudioFormatID == kAudioFormatMPEG4AAC)
    #expect(e[AVSampleRateKey] as? Double == 48_000)
    #expect(e[AVNumberOfChannelsKey] as? Int == 2)
    #expect(e[AVEncoderBitRateKey] as? Int == 128_000)
}
