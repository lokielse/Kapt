import CoreMedia
import Foundation

/// Video codecs Kapt can export.
public enum VideoCodec: String, Sendable, Codable {
    case h264
    case hevc
}

public enum ExportFormat: String, Codable, Sendable, CaseIterable {
    case gif
    case mp4H264
    case mp4HEVC

    public var fileExtension: String {
        switch self {
        case .gif: "gif"
        case .mp4H264, .mp4HEVC: "mp4"
        }
    }
}

public struct ExportOptions: Equatable, Sendable {
    public var format: ExportFormat
    /// Trim range in the source's timeline; clamped to the source duration on export.
    public var timeRange: CMTimeRange
    public var fps: Int
    /// Output size; each side is floored to even on export.
    public var size: PixelSize
    public var isMuted: Bool
    public var gifQuality: Int
    /// `nil` = gifski's default (no extra lossy compression).
    public var gifLossyQuality: Int?
    public var loops: Bool

    public init(format: ExportFormat, timeRange: CMTimeRange, fps: Int, size: PixelSize, isMuted: Bool,
                gifQuality: Int = 90, gifLossyQuality: Int? = nil, loops: Bool = true) {
        self.format = format
        self.timeRange = timeRange
        self.fps = fps
        self.size = size
        self.isMuted = isMuted
        self.gifQuality = gifQuality
        self.gifLossyQuality = gifLossyQuality
        self.loops = loops
    }

    /// The trim range clamped to `[0, duration]`.
    /// - Throws: ``ExportError/emptyRange`` if less than one output frame remains.
    func clampedRange(assetDuration: CMTime) throws -> CMTimeRange {
        let start = max(timeRange.start, .zero)
        let end = min(timeRange.end, assetDuration)
        guard end > start, (end - start).seconds >= 1.0 / Double(fps) - 1e-9 else { throw ExportError.emptyRange }
        return CMTimeRange(start: start, end: end)
    }
}

public typealias ExportProgress = @Sendable (Double) -> Void

public enum ExportError: Error, Equatable, Sendable {
    case noVideoTrack
    case emptyRange
    case writerFailed(String)
    case gifskiNotFound
    case gifskiFailed(status: Int32, stderr: String)
}

extension ExportError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .noVideoTrack: "The recording has no video."
        case .emptyRange: "The trimmed clip is too short to export."
        case let .writerFailed(reason): "The export failed: \(reason)"
        case .gifskiNotFound: "The GIF encoder (gifski) is missing from Kapt."
        case let .gifskiFailed(status, stderr): "The GIF encoder failed (\(status)): \(stderr)"
        }
    }
}
