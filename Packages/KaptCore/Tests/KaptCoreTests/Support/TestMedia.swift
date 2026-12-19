import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
@testable import KaptCore

extension CMTime {
    static func seconds(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: 600) }
}

/// A fresh file URL in a unique temporary directory.
func tmp(_ name: String) -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appending(path: "kapt-tests", directoryHint: .isDirectory)
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appending(path: name)
}

enum TestMedia {
    typealias RGB = (UInt8, UInt8, UInt8)

    /// A solid-colour 32BGRA video sample buffer.
    static func videoSampleBuffer(pts: CMTime, size: PixelSize, rgb: RGB) -> CMSampleBuffer {
        var pixelBuffer: CVPixelBuffer?
        let attrs = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        CVPixelBufferCreate(nil, size.width, size.height, kCVPixelFormatType_32BGRA, attrs, &pixelBuffer)
        let pb = pixelBuffer!
        CVPixelBufferLockBaseAddress(pb, [])
        let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pb)
        for y in 0..<size.height {
            let row = base + y * bytesPerRow
            for x in 0..<size.width {
                row[x * 4] = rgb.2; row[x * 4 + 1] = rgb.1; row[x * 4 + 2] = rgb.0; row[x * 4 + 3] = 255
            }
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pb, formatDescriptionOut: &format)
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: pts, decodeTimeStamp: .invalid)
        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pb, formatDescription: format!,
                                                 sampleTiming: &timing, sampleBufferOut: &sampleBuffer)
        return sampleBuffer!
    }

    /// Float32 interleaved stereo 48 kHz PCM containing a 440 Hz sine.
    static func audioSampleBuffer(pts: CMTime, frames: Int = 1024) -> CMSampleBuffer {
        var asbd = AudioStreamBasicDescription(
            mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8,
            mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
        var format: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0,
                                       magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
        let byteCount = frames * 8
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: byteCount, blockAllocator: nil,
                                           customBlockSource: nil, offsetToData: 0, dataLength: byteCount,
                                           flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        let start = pts.seconds * 48_000
        var samples = [Float](repeating: 0, count: frames * 2)
        for i in 0..<frames {
            let v = Float(sin((start + Double(i)) / 48_000 * 2 * .pi * 440)) * 0.2
            samples[2 * i] = v; samples[2 * i + 1] = v
        }
        samples.withUnsafeBytes { raw in
            _ = CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: byteCount)
        }
        var sampleBuffer: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block!, formatDescription: format!,
                                                             sampleCount: frames, presentationTimeStamp: pts,
                                                             packetDescriptions: nil, sampleBufferOut: &sampleBuffer)
        return sampleBuffer!
    }

    /// Writes a synthetic recording through ``RecordingWriter`` (non-real-time, so nothing is dropped).
    /// Frame `i` uses `colors[i % colors.count]`; by default a varying grey so consecutive frames differ.
    @discardableResult
    static func makeRecording(at url: URL, size: PixelSize, fps: Int, seconds: Double,
                              audio: Set<AudioSource>, colors: [RGB]? = nil) async throws -> URL {
        let writer = try RecordingWriter(url: url, size: size, fps: fps, audioSources: audio, realTime: false)
        let frameCount = Int((seconds * Double(fps)).rounded())
        let audioFramesPerVideoFrame = 48_000 / fps
        for i in 0..<frameCount {
            let color: RGB = colors.map { $0[i % $0.count] } ?? {
                let g = UInt8((i * 7) % 200 + 30); return (g, g, g)
            }()
            writer.appendVideo(videoSampleBuffer(pts: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps)), size: size, rgb: color))
            let audioPTS = CMTime(value: CMTimeValue(i * audioFramesPerVideoFrame), timescale: 48_000)
            for source in audio {
                writer.appendAudio(audioSampleBuffer(pts: audioPTS, frames: audioFramesPerVideoFrame), from: source)
            }
        }
        return try await writer.finish(at: .seconds(seconds))
    }
}

enum MediaProbe {
    static func duration(_ url: URL) async throws -> Double {
        try await AVURLAsset(url: url).load(.duration).seconds
    }

    static func videoTrack(_ url: URL) async throws -> AVAssetTrack {
        try await AVURLAsset(url: url).loadTracks(withMediaType: .video)[0]
    }

    static func audioTrackCount(_ url: URL) async throws -> Int {
        try await AVURLAsset(url: url).loadTracks(withMediaType: .audio).count
    }

    static func size(_ url: URL) async throws -> CGSize {
        try await videoTrack(url).load(.naturalSize)
    }

    static func codec(_ url: URL) async throws -> FourCharCode {
        let formats = try await videoTrack(url).load(.formatDescriptions)
        return CMFormatDescriptionGetMediaSubType(formats[0])
    }

    static func videoSampleCount(_ url: URL) async throws -> Int {
        let asset = AVURLAsset(url: url)
        let reader = try AVAssetReader(asset: asset)
        let track = try await asset.loadTracks(withMediaType: .video)[0]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        reader.startReading()
        var count = 0
        while let buffer = output.copyNextSampleBuffer() {
            if CMSampleBufferGetNumSamples(buffer) > 0 { count += 1 }
        }
        return count
    }
}

extension FourCharCode {
    init(_ string: String) {
        self = string.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }
}
