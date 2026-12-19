import CoreMedia
import Foundation

/// Estimates the export size by really exporting a 2 s sample from the middle of the trimmed range
/// and extrapolating linearly (MVP spec §5.4).
public struct SizeEstimator: Sendable {
    public static let sampleSeconds = 2.0
    private let service: ExportService

    public init(service: ExportService) { self.service = service }

    public func estimate(source: URL, options: ExportOptions) async throws -> Int64 {
        let range = options.timeRange
        let total = range.duration.seconds
        var sample = options
        if total > Self.sampleSeconds {
            let start = range.start.seconds + (total - Self.sampleSeconds) / 2
            sample.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                           duration: CMTime(seconds: Self.sampleSeconds, preferredTimescale: 600))
        }
        let dir = FileManager.default.temporaryDirectory.appending(path: "kapt-estimate-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let output = dir.appending(path: "sample.\(options.format.fileExtension)")
        try await service.export(source: source, options: sample, to: output) { _ in }
        try Task.checkCancellation()
        let bytes = Double(try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        let sampled = sample.timeRange.duration.seconds
        return Int64((bytes * (total > Self.sampleSeconds ? total / sampled : 1)).rounded())
    }
}
