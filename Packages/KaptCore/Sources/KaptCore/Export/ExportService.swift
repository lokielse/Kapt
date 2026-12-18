import Foundation

/// Routes an export to the right encoder.
public struct ExportService: Sendable {
    public let gifskiURL: URL?

    public init(gifskiURL: URL? = Gifski.locate()) { self.gifskiURL = gifskiURL }

    public func export(source: URL, options: ExportOptions, to destination: URL, progress: @escaping ExportProgress) async throws {
        switch options.format {
        case .gif:
            guard let gifskiURL else { throw ExportError.gifskiNotFound }
            try await GIFExporter(gifskiURL: gifskiURL).export(source: source, options: options, to: destination, progress: progress)
        case .mp4H264, .mp4HEVC:
            try await VideoExporter().export(source: source, options: options, to: destination, progress: progress)
        }
    }
}
