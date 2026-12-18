import AVFoundation
import VideoToolbox

/// AVAssetWriter output settings. Values are justified in docs/research/2026-12-18-encoder-benchmark.md.
public enum EncodingSettings {
    /// Export quality for VideoToolbox's constant-quality mode (≈ Kap's x264 CRF 23 at equal or smaller size).
    static let exportQuality = 0.70
    /// Working-copy quality for recordings (visually lossless; re-encoded once on export).
    static let intermediateQuality = 0.9
    /// Long GOP: screen content is mostly static, so keyframes dominate size at short intervals.
    static let exportKeyFrameSeconds = 10

    private static let bt709: [String: String] = [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
    ]

    public static func intermediateVideo(size: PixelSize, fps: Int) -> [String: Any] {
        [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
            AVVideoColorPropertiesKey: bt709,
            AVVideoCompressionPropertiesKey: [
                AVVideoQualityKey: intermediateQuality,
                AVVideoAllowFrameReorderingKey: false,
                AVVideoMaxKeyFrameIntervalKey: fps,
                AVVideoExpectedSourceFrameRateKey: fps,
            ] as [String: Any],
        ]
    }

    public static func intermediateAudio() -> [String: Any] { aac(bitRate: 192_000) }

    public static func exportVideo(codec: VideoCodec, size: PixelSize, fps: Int) -> [String: Any] {
        // B-frames off: on screen content they cost ~2.2× at equal quality (see research doc).
        var compression: [String: Any] = [
            AVVideoQualityKey: exportQuality,
            AVVideoAllowFrameReorderingKey: false,
            AVVideoMaxKeyFrameIntervalKey: fps * exportKeyFrameSeconds,
            AVVideoExpectedSourceFrameRateKey: fps,
        ]
        switch codec {
        case .h264:
            compression[AVVideoMaxKeyFrameIntervalDurationKey] = Double(exportKeyFrameSeconds)
            compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel
        case .hevc:
            compression[AVVideoProfileLevelKey] = kVTProfileLevel_HEVC_Main_AutoLevel as String
        }
        return [
            AVVideoCodecKey: codec == .h264 ? AVVideoCodecType.h264 : AVVideoCodecType.hevc,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
            AVVideoColorPropertiesKey: bt709,
            AVVideoCompressionPropertiesKey: compression,
        ]
    }

    public static func exportAudio() -> [String: Any] { aac(bitRate: 128_000) }

    private static func aac(bitRate: Int) -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000.0,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: bitRate,
        ]
    }
}
