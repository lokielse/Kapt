import AVFoundation
import Synchronization

/// Exports MP4 (H.264 or HEVC) with the tuned VideoToolbox settings (spec §5.2).
public struct VideoExporter: Sendable {
    public init() {}

    public func export(source: URL, options: ExportOptions, to destination: URL, progress: @escaping ExportProgress) async throws {
        precondition(options.format != .gif, "Use GIFExporter for GIF")
        let job = try await VideoExportJob(source: source, options: options, destination: destination, progress: progress)
        try await withTaskCancellationHandler {
            try await job.run()
        } onCancel: {
            job.cancel()
        }
    }
}

/// One export. Reader outputs and writer inputs are only touched on their pump queues.
private final class VideoExportJob: @unchecked Sendable {
    private let destination: URL
    private let range: CMTimeRange
    private let progress: ExportProgress
    private let reader: AVAssetReader
    private let writer: AVAssetWriter
    private let videoOutput: AVAssetReaderTrackOutput
    private let videoInput: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let audioOutput: AVAssetReaderAudioMixOutput?
    private let audioInput: AVAssetWriterInput?
    private let scaler: PixelScaler?
    private var limiter: FrameRateLimiter
    private let cancelled = Atomic<Bool>(false)

    init(source: URL, options: ExportOptions, destination: URL, progress: @escaping ExportProgress) async throws {
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.noVideoTrack }
        range = try options.clampedRange(assetDuration: try await asset.load(.duration))
        let size = options.size.evened
        let natural = try await track.load(.naturalSize)
        self.destination = destination
        self.progress = progress
        limiter = FrameRateLimiter(fps: options.fps, start: range.start)
        scaler = (Int(natural.width) == size.width && Int(natural.height) == size.height) ? nil : try PixelScaler()

        reader = try AVAssetReader(asset: asset)
        reader.timeRange = range
        videoOutput = AVAssetReaderTrackOutput(track: track, outputSettings: ReaderSettings.video)
        videoOutput.alwaysCopiesSampleData = false
        reader.add(videoOutput)

        try? FileManager.default.removeItem(at: destination)
        writer = try AVAssetWriter(outputURL: destination, fileType: .mp4)
        let codec: VideoCodec = options.format == .mp4HEVC ? .hevc : .h264
        videoInput = AVAssetWriterInput(mediaType: .video,
                                        outputSettings: EncodingSettings.exportVideo(codec: codec, size: size, fps: options.fps))
        videoInput.expectsMediaDataInRealTime = false
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput,
                                                       sourcePixelBufferAttributes: ReaderSettings.pixelBufferAttributes(size))
        writer.add(videoInput)

        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        if !options.isMuted, !audioTracks.isEmpty {
            let output = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 48_000.0,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsNonInterleaved: false,
                AVLinearPCMIsBigEndianKey: false,
            ])
            reader.add(output)
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: EncodingSettings.exportAudio())
            input.expectsMediaDataInRealTime = false
            writer.add(input)
            audioOutput = output
            audioInput = input
        } else {
            audioOutput = nil
            audioInput = nil
        }
    }

    func cancel() { cancelled.store(true, ordering: .relaxed) }
    private var isCancelled: Bool { cancelled.load(ordering: .relaxed) }

    func run() async throws {
        guard reader.startReading() else { throw ExportError.writerFailed(reader.error?.localizedDescription ?? "reader failed") }
        guard writer.startWriting() else { throw ExportError.writerFailed(writer.error?.localizedDescription ?? "writer failed") }
        writer.startSession(atSourceTime: .zero)

        async let video: Void = pump(videoInput, label: "video") { [self] in nextVideo() }
        async let audio: Void = pumpAudio()
        _ = await (video, audio)

        if isCancelled || Task.isCancelled {
            reader.cancelReading()
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: destination)
            throw CancellationError()
        }
        if reader.status == .failed {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: destination)
            throw ExportError.writerFailed(reader.error?.localizedDescription ?? "read failed")
        }
        writer.endSession(atSourceTime: range.duration)
        await writer.finishWriting()
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: destination)
            throw ExportError.writerFailed(writer.error?.localizedDescription ?? "write failed")
        }
        progress(1.0)
    }

    private func pumpAudio() async {
        guard let audioInput else { return }
        await pump(audioInput, label: "audio") { [self] in nextAudio() }
    }

    /// Feeds `input` until `next` returns false.
    private func pump(_ input: AVAssetWriterInput, label: String, next: @escaping @Sendable () -> Bool) async {
        let queue = DispatchQueue(label: "dev.soo.kapt.export.\(label)")
        let pumpState = PumpState(input)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            pumpState.input.requestMediaDataWhenReady(on: queue) {
                guard !pumpState.finished else { return }
                while pumpState.input.isReadyForMoreMediaData {
                    if !next() {
                        pumpState.finished = true
                        pumpState.input.markAsFinished()
                        continuation.resume()
                        return
                    }
                }
            }
        }
    }

    /// Appends at most one frame. Returns false when the video is done (or cancelled / failed).
    private func nextVideo() -> Bool {
        while true {
            guard !isCancelled, let sample = videoOutput.copyNextSampleBuffer() else { return false }
            let pts = sample.presentationTimeStamp
            guard let pixelBuffer = sample.imageBuffer, limiter.shouldKeep(pts) else { continue }
            var output = pixelBuffer
            if let scaler {
                guard let pool = adaptor.pixelBufferPool else { return false }
                var scaled: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &scaled)
                guard let scaled, (try? scaler.transfer(pixelBuffer, to: scaled)) != nil else { return false }
                output = scaled
            }
            guard adaptor.append(output, withPresentationTime: pts - range.start) else { return false }
            let fraction = (pts - range.start).seconds / range.duration.seconds
            progress(min(0.999, max(0, fraction)))
            return true
        }
    }

    private func nextAudio() -> Bool {
        guard let audioOutput, let audioInput else { return false }
        while true {
            guard !isCancelled, let sample = audioOutput.copyNextSampleBuffer() else { return false }
            guard sample.presentationTimeStamp >= range.start,
                  let retimed = Self.shift(sample, by: range.start) else { continue }
            return audioInput.append(retimed)
        }
    }

    private static func shift(_ sample: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
        guard var timings = try? sample.sampleTimingInfos() else { return nil }
        for i in timings.indices {
            timings[i].presentationTimeStamp = timings[i].presentationTimeStamp - offset
            timings[i].decodeTimeStamp = .invalid
        }
        return try? CMSampleBuffer(copying: sample, withNewTiming: timings)
    }
}

/// Per-input pump state; only touched on that input's serial pump queue.
private final class PumpState: @unchecked Sendable {
    let input: AVAssetWriterInput
    var finished = false
    init(_ input: AVAssetWriterInput) { self.input = input }
}
