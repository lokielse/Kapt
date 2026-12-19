import AVFoundation
import CoreMedia

public enum AudioSource: Hashable, Sendable {
    case system
    case microphone
}

public enum RecordingError: Error, Equatable, Sendable {
    case noFrames
    case writerFailed(String)
    case startTimedOut
    case permissionDenied
    case displayNotFound
    case streamStopped(String)
}

extension RecordingError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .noFrames: "Nothing was recorded."
        case let .writerFailed(reason): "The recording couldn't be saved: \(reason)"
        case .startTimedOut: "The recording didn't start within 2 seconds."
        case .permissionDenied: "Kapt doesn't have Screen Recording permission."
        case .displayNotFound: "The selected display is no longer available."
        case let .streamStopped(reason): "Recording stopped unexpectedly: \(reason)"
        }
    }
}

/// Writes captured sample buffers to the intermediate HEVC `.mov` (spec §5.1).
///
/// Not thread-safe: the caller must serialize every call on one queue.
/// The first accepted video frame becomes time zero; paused intervals are removed.
/// System audio and microphone are written to separate AAC tracks.
public final class RecordingWriter: @unchecked Sendable {
    private let url: URL
    private let fps: Int
    private let realTime: Bool
    private let writer: AVAssetWriter
    private let videoInput: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let audioInputs: [AudioSource: AVAssetWriterInput]
    private var clock = PauseClock()
    private var startTime: CMTime?
    private var lastPixelBuffer: CVPixelBuffer?
    private var lastVideoTime: CMTime = .negativeInfinity
    private var lastAudioEnd: CMTime = .zero

    public var hasStarted: Bool { startTime != nil }

    public convenience init(url: URL, size: PixelSize, fps: Int, audioSources: Set<AudioSource>) throws {
        try self.init(url: url, size: size, fps: fps, audioSources: audioSources, realTime: true)
    }

    /// Inputs are always flagged real-time (non-real-time inputs stall on interleaving).
    /// - Parameter realTime: when `true` (capture), buffers are dropped if the writer is busy;
    ///   when `false` (tests, offline), appends wait until the writer is ready.
    init(url: URL, size: PixelSize, fps: Int, audioSources: Set<AudioSource>, realTime: Bool) throws {
        self.url = url
        self.fps = fps
        self.realTime = realTime
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)

        videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: EncodingSettings.intermediateVideo(size: size, fps: fps))
        videoInput.expectsMediaDataInRealTime = true
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: nil)
        guard writer.canAdd(videoInput) else { throw RecordingError.writerFailed("Can't add video input") }
        writer.add(videoInput)

        var inputs: [AudioSource: AVAssetWriterInput] = [:]
        for source in [AudioSource.system, .microphone] where audioSources.contains(source) {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: EncodingSettings.intermediateAudio())
            input.expectsMediaDataInRealTime = true
            guard writer.canAdd(input) else { throw RecordingError.writerFailed("Can't add audio input") }
            writer.add(input)
            inputs[source] = input
        }
        audioInputs = inputs

        guard writer.startWriting() else {
            throw RecordingError.writerFailed(writer.error?.localizedDescription ?? "startWriting failed")
        }
    }

    public func appendVideo(_ sampleBuffer: CMSampleBuffer) {
        guard writer.status == .writing,
              let pixelBuffer = sampleBuffer.imageBuffer,
              let adjusted = clock.adjust(sampleBuffer.presentationTimeStamp) else { return }
        if startTime == nil {
            startTime = adjusted
            writer.startSession(atSourceTime: .zero)
        }
        let time = adjusted - startTime!
        guard time > lastVideoTime, waitUntilReady(videoInput) else { return }
        if adaptor.append(pixelBuffer, withPresentationTime: time) {
            lastPixelBuffer = pixelBuffer
            lastVideoTime = time
        }
    }

    public func appendAudio(_ sampleBuffer: CMSampleBuffer, from source: AudioSource) {
        guard writer.status == .writing,
              let input = audioInputs[source],
              let start = startTime,
              let adjusted = clock.adjust(sampleBuffer.presentationTimeStamp) else { return }
        let offset = sampleBuffer.presentationTimeStamp - (adjusted - start)
        guard adjusted >= start,
              let retimed = Self.retime(sampleBuffer, by: offset),
              waitUntilReady(input) else { return }
        if input.append(retimed) {
            lastAudioEnd = max(lastAudioEnd, retimed.presentationTimeStamp + retimed.duration)
        }
    }

    /// Abandons the recording and deletes the file.
    public func cancel() {
        if writer.status == .writing { writer.cancelWriting() }
        try? FileManager.default.removeItem(at: url)
    }

    public func pause(at time: CMTime) { clock.pause(at: time) }
    public func resume(at time: CMTime) { clock.resume(at: time) }

    /// Finalizes the file.
    /// - Parameter end: the host time recording stopped. The last frame is held until then, so a static
    ///   screen keeps its full duration. `nil` (abrupt stop) ends at the later of one frame after the last
    ///   frame and the end of the last audio buffer, so narration over a static screen is kept.
    public func finish(at end: CMTime?) async throws -> URL {
        guard let start = startTime, let lastPixelBuffer else {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            throw RecordingError.noFrames
        }
        let frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        var endTime = max(lastVideoTime + frameDuration, lastAudioEnd)
        if end == nil, endTime > lastVideoTime + frameDuration, waitUntilReady(videoInput, force: true) {
            adaptor.append(lastPixelBuffer, withPresentationTime: endTime)
        }
        if let end {
            let requested = clock.adjustedStopTime(end) - start
            if requested > lastVideoTime {
                endTime = requested
                if waitUntilReady(videoInput, force: true) {
                    adaptor.append(lastPixelBuffer, withPresentationTime: requested)
                }
            } else {
                endTime = max(requested, .zero)
            }
        }
        videoInput.markAsFinished()
        audioInputs.values.forEach { $0.markAsFinished() }
        writer.endSession(atSourceTime: endTime)
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw RecordingError.writerFailed(writer.error?.localizedDescription ?? "unknown error")
        }
        return url
    }

    private func waitUntilReady(_ input: AVAssetWriterInput, force: Bool = false) -> Bool {
        if input.isReadyForMoreMediaData { return true }
        if realTime && !force { return false }
        let deadline = Date().addingTimeInterval(2)
        while !input.isReadyForMoreMediaData, writer.status == .writing, Date() < deadline {
            usleep(1_000)
        }
        return input.isReadyForMoreMediaData
    }

    private static func retime(_ sampleBuffer: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
        guard var timings = try? sampleBuffer.sampleTimingInfos() else { return nil }
        for i in timings.indices {
            timings[i].presentationTimeStamp = timings[i].presentationTimeStamp - offset
            if timings[i].decodeTimeStamp.isValid {
                timings[i].decodeTimeStamp = timings[i].decodeTimeStamp - offset
            }
        }
        return try? CMSampleBuffer(copying: sampleBuffer, withNewTiming: timings)
    }
}
