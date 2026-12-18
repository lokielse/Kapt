import CoreMedia
import Foundation
import ScreenCaptureKit
import Synchronization

/// Marks a start attempt that timed out, so its late side effects are undone.
private final class StartAttempt: Sendable {
    private let abandoned = Atomic<Bool>(false)
    func abandon() { abandoned.store(true, ordering: .relaxed) }
    var isAbandoned: Bool { abandoned.load(ordering: .relaxed) }
}

/// SCStream is thread-safe for start/stop but not marked Sendable.
private struct StreamBox: @unchecked Sendable { let stream: SCStream }

/// Records a ``CaptureTarget`` with ScreenCaptureKit into the intermediate `.mov` (spec §5.1).
public final class ScreenRecorder: NSObject, @unchecked Sendable {
    /// Called (on an arbitrary queue) when capture stops unexpectedly. The partial recording is finalized first.
    public var onError: (@Sendable (RecordingError, URL?) -> Void)?

    private let queue = DispatchQueue(label: "dev.soo.kapt.capture")
    // State below is only touched on `queue`.
    private var stream: SCStream?
    private var writer: RecordingWriter?
    private var firstFrame: CheckedContinuation<Void, Never>?

    public override init() { super.init() }

    public func start(target: CaptureTarget, options: RecordingOptions, outputURL: URL) async throws {
        guard ScreenCapturePermission.isGranted else { throw RecordingError.permissionDenied }
        try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        // The whole start (shareable content, stream setup, first frame) must finish within 2 s (spec §5.1).
        // On timeout the attempt is abandoned rather than awaited, because SCK calls can hang (Kap #921).
        let attempt = StartAttempt()
        do {
            try await withTimeout(seconds: 2, error: RecordingError.startTimedOut) {
                try await self.startCapture(target: target, options: options, outputURL: outputURL, attempt: attempt)
            }
        } catch {
            attempt.abandon()
            if let (box, writer) = await take() {
                writer.cancel()
                Task { try? await box.stream.stopCapture() } // may itself hang; don't wait for it
            }
            try? FileManager.default.removeItem(at: outputURL)
            throw (error as? RecordingError) ?? RecordingError.streamStopped(error.localizedDescription)
        }
    }

    private func startCapture(target: CaptureTarget, options: RecordingOptions, outputURL: URL,
                              attempt: StartAttempt) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == target.displayID }) else {
            throw RecordingError.displayNotFound
        }
        let ownApps = content.applications.filter { $0.processID == getpid() }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        let configuration = StreamConfigurationFactory.make(target: target, options: options)
        let writer = try RecordingWriter(url: outputURL,
                                         size: PixelSize(width: configuration.width, height: configuration.height),
                                         fps: options.fps, audioSources: options.audioSources)
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        if options.capturesSystemAudio { try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue) }
        if options.microphoneDeviceID != nil { try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue) }

        let box = StreamBox(stream: stream)
        let installed = await onQueue { () -> Bool in
            guard !attempt.isAbandoned else { return false }
            self.stream = box.stream
            self.writer = writer
            return true
        }
        guard installed else {
            writer.cancel()
            throw CancellationError()
        }
        try await box.stream.startCapture()
        if attempt.isAbandoned { // timed out while startCapture was pending: undo the late start
            try? await box.stream.stopCapture()
            throw CancellationError()
        }
        await waitForFirstFrame()
        try Task.checkCancellation()
    }

    public func pause() {
        let now = Self.hostNow()
        queue.async { self.writer?.pause(at: now) }
    }

    public func resume() {
        let now = Self.hostNow()
        queue.async { self.writer?.resume(at: now) }
    }

    /// Stops capture and finalizes the recording.
    public func stop() async throws -> URL {
        let end = Self.hostNow()
        guard let (box, writer) = await take() else { throw RecordingError.noFrames }
        try? await box.stream.stopCapture()
        await onQueue {} // drain buffers already queued
        return try await writer.finish(at: end)
    }

    /// Stops capture and deletes the recording.
    public func cancel() async {
        if let url = try? await stop() { try? FileManager.default.removeItem(at: url) }
    }

    // MARK: - Private

    private func take() async -> (StreamBox, RecordingWriter)? {
        await onQueue {
            guard let stream = self.stream, let writer = self.writer else { return nil }
            self.stream = nil
            self.writer = nil
            return (StreamBox(stream: stream), writer)
        }
    }

    private func waitForFirstFrame() async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                queue.async {
                    if self.writer?.hasStarted == true { continuation.resume() } else { self.firstFrame = continuation }
                }
            }
        } onCancel: {
            queue.async {
                self.firstFrame?.resume()
                self.firstFrame = nil
            }
        }
    }

    private func onQueue<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in queue.async { continuation.resume(returning: work()) } }
    }

    private static func hostNow() -> CMTime { CMClockGetTime(CMClockGetHostTimeClock()) }

    private static func isComplete(_ sampleBuffer: CMSampleBuffer) -> Bool {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int else { return false }
        return SCFrameStatus(rawValue: raw) == .complete
    }
}

extension ScreenRecorder: SCStreamOutput {
    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sampleBuffer.isValid, let writer else { return }
        switch type {
        case .screen:
            guard Self.isComplete(sampleBuffer) else { return }
            writer.appendVideo(sampleBuffer)
            if writer.hasStarted, let continuation = firstFrame {
                firstFrame = nil
                continuation.resume()
            }
        case .audio:
            writer.appendAudio(sampleBuffer, from: .system)
        case .microphone:
            writer.appendAudio(sampleBuffer, from: .microphone)
        @unknown default:
            break
        }
    }
}

extension ScreenRecorder: SCStreamDelegate {
    public func stream(_ stream: SCStream, didStopWithError error: any Error) {
        let message = error.localizedDescription
        let end = Self.hostNow() // keep everything recorded up to now, even if the screen was static
        Task {
            guard let (_, writer) = await take() else { return }
            let url = try? await writer.finish(at: end)
            onError?(.streamStopped(message), url)
        }
    }
}
