import AppKit
import KaptCore
import OSLog

private let log = Logger(subsystem: "dev.soo.kapt", category: "export")

/// All conversions of this session, newest first. Both the conversion view and Export History observe it.
@MainActor @Observable
final class ExportQueue {
    static let shared = ExportQueue()

    private(set) var jobs: [ExportJob] = []
    /// Called when a job finishes (any outcome), e.g. to persist history.
    @ObservationIgnored var onJobFinished: ((ExportJob) -> Void)?
    @ObservationIgnored private var book = ExportBook()
    @ObservationIgnored private let service = ExportService()

    /// Starts a conversion of the document's current options. `saveURL` is required for Save to Disk.
    func start(document: EditorDocument, saveURL: URL?) -> ExportJob {
        let options = document.exportOptions(document.options)
        let title = RecordingName.make(date: Date(), ext: options.format.fileExtension)
        let output = saveURL ?? Paths.exports.appending(path: UUID().uuidString, directoryHint: .isDirectory).appending(path: title)
        let job = ExportJob(source: document.sourceURL, options: options, destination: document.options.destination,
                            title: saveURL?.lastPathComponent ?? title, outputURL: output)
        jobs.insert(job, at: 0)
        run(job)
        return job
    }

    func retry(_ job: ExportJob) {
        guard !job.isRunning, FileManager.default.fileExists(atPath: job.source.path) else { return }
        job.status = .running(0)
        run(job)
    }

    func cancel(_ job: ExportJob) {
        job.task?.cancel()
    }

    func hasRunningJobs(for source: URL) -> Bool { book.hasRunning(for: source) }

    /// The editor for `source` closed; delete a new recording's file once no export reads it.
    func sourceEditorClosed(_ source: URL, isNewRecording: Bool) {
        guard isNewRecording else { return }
        book.markSourceDisposable(source)
        deleteDisposableSources()
    }

    /// Leftovers from earlier sessions (crashes, Copy / Open With exports) are removed at launch.
    static func cleanUpAtLaunch() {
        for dir in [Paths.recordings, Paths.exports] {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    // MARK: Running

    private func run(_ job: ExportJob) {
        book.add(id: job.id, source: job.source)
        let service = service
        job.task = Task { [weak self] in
            let output = job.outputURL
            do {
                try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
                try await service.export(source: job.source, options: job.options, to: output) { progress in
                    Task { @MainActor in
                        if job.isRunning { job.status = .running(progress) }
                    }
                }
                try Task.checkCancellation()
                let bytes = Int64((try? output.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
                job.status = .done(output, bytes)
                self?.deliver(job, output: output)
            } catch {
                try? FileManager.default.removeItem(at: output)
                if Task.isCancelled || error is CancellationError {
                    job.status = .cancelled
                } else {
                    log.error("Export failed: \(error.localizedDescription, privacy: .public)")
                    job.status = .failed(error.localizedDescription)
                }
            }
            self?.finished(job)
        }
    }

    private func finished(_ job: ExportJob) {
        book.finish(id: job.id)
        deleteDisposableSources()
        onJobFinished?(job)
    }

    private func deleteDisposableSources() {
        for url in book.sourcesToDelete() {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: Destinations

    private func deliver(_ job: ExportJob, output: URL) {
        switch job.destination {
        case .saveToDisk:
            Notifications.fileSaved(output)
        case .copyToClipboard:
            Self.copy(output)
        case let .openWith(app):
            NSWorkspace.shared.open([output], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Copies the file; GIFs also go on the pasteboard as GIF data so they paste animated (Kap #725).
    static func copy(_ url: URL) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString(url.absoluteString, forType: .fileURL)
        if url.pathExtension.lowercased() == "gif", let data = try? Data(contentsOf: url) {
            item.setData(data, forType: NSPasteboard.PasteboardType("com.compuserve.gif"))
        }
        pasteboard.writeObjects([item])
    }
}
