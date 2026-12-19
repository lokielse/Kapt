import AVFoundation
import AppKit

/// Hover thumbnails for the trim bar, cached per 0.1 s (LRU, 200 entries).
@MainActor
final class ThumbnailCache {
    private let generator: AVAssetImageGenerator
    private var images: [Int: NSImage] = [:]
    private var order: [Int] = []
    private static let limit = 200

    init(asset: AVAsset) {
        generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 264, height: 176)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)
    }

    func image(at seconds: Double) async -> NSImage? {
        let key = Int((seconds * 10).rounded())
        if let image = images[key] { return image }
        guard let cgImage = await Self.generate(GeneratorBox(generator: generator), at: Double(key) / 10) else { return nil }
        let image = NSImage(cgImage: cgImage, size: .zero)
        images[key] = image
        order.append(key)
        if order.count > Self.limit { images[order.removeFirst()] = nil }
        return image
    }

    /// A sharp frame for the conversion preview (370 × 300 pt at 2×), exact time, not cached.
    func previewImage(at seconds: Double) async -> NSImage? {
        let generator = AVAssetImageGenerator(asset: self.generator.asset)
        generator.maximumSize = CGSize(width: 740 * 2, height: 600 * 2) // headroom for 3× / zoomed displays
        generator.appliesPreferredTrackTransform = true
        guard let cgImage = await Self.generate(GeneratorBox(generator: generator), at: seconds) else { return nil }
        return NSImage(cgImage: cgImage, size: .zero)
    }

    /// AVAssetImageGenerator is thread-safe for image requests but not marked Sendable.
    private struct GeneratorBox: @unchecked Sendable { let generator: AVAssetImageGenerator }

    nonisolated private static func generate(_ box: GeneratorBox, at seconds: Double) async -> CGImage? {
        try? await box.generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    }
}
