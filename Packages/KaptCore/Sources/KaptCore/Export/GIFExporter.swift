import AVFoundation
import Synchronization

/// Exports GIF by streaming y4m frames into the bundled gifski executable (spec §5.3).
public struct GIFExporter: Sendable {
    public let gifskiURL: URL

    public init(gifskiURL: URL) { self.gifskiURL = gifskiURL }

    public static func arguments(options: ExportOptions, output: URL) -> [String] {
        let size = options.size.evened
        var args = ["--fps", "\(options.fps)", "--width", "\(size.width)", "--height", "\(size.height)",
                    "--quality", "\(options.gifQuality)"]
        if let lossy = options.gifLossyQuality { args += ["--lossy-quality", "\(lossy)"] }
        args += ["--repeat", options.loops ? "0" : "-1",
                 // gifski assumes BT.601 for ≤ 720×480 y4m; our frames are always BT.709.
                 "--y4m-color-override", "bt709",
                 "--quiet", "-o", output.path, "-"]
        return args
    }

    public func export(source: URL, options: ExportOptions, to destination: URL, progress: @escaping ExportProgress) async throws {
        guard FileManager.default.isExecutableFile(atPath: gifskiURL.path) else { throw ExportError.gifskiNotFound }
        let job = try await GIFExportJob(gifskiURL: gifskiURL, source: source, options: options,
                                         destination: destination, progress: progress)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(with: Result { try job.run() })
                }
            }
        } onCancel: {
            job.cancel()
        }
    }
}

private final class GIFExportJob: @unchecked Sendable {
    private let gifskiURL: URL
    private let options: ExportOptions
    private let destination: URL
    private let progress: ExportProgress
    private let range: CMTimeRange
    private let size: PixelSize
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private let scaler: PixelScaler?
    private let cancelled = Atomic<Bool>(false)
    private let process = Mutex<Process?>(nil)

    init(gifskiURL: URL, source: URL, options: ExportOptions, destination: URL, progress: @escaping ExportProgress) async throws {
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.noVideoTrack }
        range = try options.clampedRange(assetDuration: try await asset.load(.duration))
        size = options.size.evened
        let natural = try await track.load(.naturalSize)
        scaler = (Int(natural.width) == size.width && Int(natural.height) == size.height) ? nil : try PixelScaler()
        reader = try AVAssetReader(asset: asset)
        reader.timeRange = range
        output = AVAssetReaderTrackOutput(track: track, outputSettings: ReaderSettings.video)
        output.alwaysCopiesSampleData = false
        reader.add(output)
        self.gifskiURL = gifskiURL
        self.options = options
        self.destination = destination
        self.progress = progress
    }

    /// Also terminates gifski, so cancelling during its final encode takes effect immediately.
    func cancel() {
        cancelled.store(true, ordering: .relaxed)
        process.withLock { if let p = $0, p.isRunning { p.terminate() } }
    }
    private var isCancelled: Bool { cancelled.load(ordering: .relaxed) }

    /// Synchronous; runs on a background queue.
    func run() throws {
        signal(SIGPIPE, SIG_IGN) // gifski exiting early must surface as a write error, not kill Kapt
        try? FileManager.default.removeItem(at: destination)

        let process = Process()
        process.executableURL = gifskiURL
        process.arguments = GIFExporter.arguments(options: options, output: destination)
        let stdin = Pipe(), stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderr
        let errorOutput = Mutex(Data())
        stderr.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            errorOutput.withLock { $0.append(chunk) }
        }
        try process.run()
        self.process.withLock { $0 = process }
        if isCancelled { process.terminate() } // cancelled before the process existed

        func fail(_ error: Error) -> Error {
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            stderr.fileHandleForReading.readabilityHandler = nil
            reader.cancelReading()
            try? FileManager.default.removeItem(at: destination)
            return error
        }

        do {
            try feed(into: stdin.fileHandleForWriting)
        } catch {
            if isCancelled { throw fail(CancellationError()) }
            // A write error usually means gifski exited; report its status below.
            if !process.isRunning { process.waitUntilExit() } else { throw fail(error) }
        }
        try? stdin.fileHandleForWriting.close()
        process.waitUntilExit()
        stderr.fileHandleForReading.readabilityHandler = nil
        if isCancelled { throw fail(CancellationError()) }
        guard process.terminationStatus == 0 else {
            let message = String(decoding: errorOutput.withLock { $0 }, as: UTF8.self)
            throw fail(ExportError.gifskiFailed(status: process.terminationStatus, stderr: message))
        }
        progress(1.0)
    }

    private func feed(into pipe: FileHandle) throws {
        guard reader.startReading() else { throw ExportError.writerFailed(reader.error?.localizedDescription ?? "reader failed") }
        var scheduler = SampleAndHoldScheduler(start: range.start, end: range.end, fps: options.fps)
        let total = max(1, scheduler.totalFrames)
        var written = 0
        var previous: Data?

        func emit(_ frame: Data, times: Int) throws {
            for _ in 0..<times {
                guard !isCancelled else { throw CancellationError() }
                try pipe.write(contentsOf: frame)
                written += 1
                progress(min(0.999, Double(written) / Double(total)))
            }
        }

        try pipe.write(contentsOf: Y4MWriter.header(size: size, fps: options.fps))
        let pool = scaler == nil ? nil : try makePool()
        while let sample = output.copyNextSampleBuffer() {
            guard !isCancelled else { throw CancellationError() }
            guard let pixelBuffer = sample.imageBuffer else { continue }
            if let previous {
                try emit(previous, times: scheduler.emitCount(beforeFrameAt: sample.presentationTimeStamp))
            }
            previous = try Y4MWriter.frame(from: scale(pixelBuffer, pool: pool))
        }
        if reader.status == .failed { throw ExportError.writerFailed(reader.error?.localizedDescription ?? "read failed") }
        if let previous { try emit(previous, times: scheduler.finalEmitCount()) }
    }

    private func makePool() throws -> CVPixelBufferPool {
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, ReaderSettings.pixelBufferAttributes(size) as CFDictionary, &pool)
        guard let pool else { throw ExportError.writerFailed("Couldn't create a pixel buffer pool") }
        return pool
    }

    private func scale(_ buffer: CVPixelBuffer, pool: CVPixelBufferPool?) throws -> CVPixelBuffer {
        guard let scaler, let pool else { return buffer }
        var scaled: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &scaled)
        guard let scaled else { throw ExportError.writerFailed("Out of pixel buffers") }
        try scaler.transfer(buffer, to: scaled)
        return scaled
    }
}
