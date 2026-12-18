import AppKit
import AVFoundation
import KaptCore
import OSLog

private let log = Logger(subsystem: "dev.soo.kapt", category: "dev-harness")

/// Temporary harness (Plan 1): record the main display → export MP4 + GIF → reveal in Finder.
/// Replaced by the real selection/editor UI in Plan 2.
@MainActor
final class DevRecorderController: NSObject {
    private let statusItem: NSStatusItem
    private let recorder = ScreenRecorder()
    private var state: SessionState = .idle { didSet { updateMenu() } }
    private var timer: Timer?
    private var elapsedBeforePause: TimeInterval = 0
    private var runningSince: Date?

    private lazy var recordItem = NSMenuItem(title: "Record Main Display", action: #selector(record), keyEquivalent: "r")
    private lazy var pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "p")
    private lazy var stopItem = NSMenuItem(title: "Stop", action: #selector(stop), keyEquivalent: "s")

    init(statusItem: NSStatusItem) {
        self.statusItem = statusItem
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "record.circle", accessibilityDescription: "Kapt")
        statusItem.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        menu.autoenablesItems = false
        for item in [recordItem, pauseItem, stopItem] {
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Kapt", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        recorder.onError = { [weak self] error, partial in
            Task { @MainActor in self?.recordingStoppedUnexpectedly(error, partial: partial) }
        }
        updateMenu()
    }

    /// `--dev-record-seconds N`: record N seconds automatically, then export (for scripted end-to-end checks).
    func runAutomaticRecordingIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--dev-record-seconds"), index + 1 < args.count,
              let seconds = Double(args[index + 1]) else { return }
        record()
        Task {
            try? await Task.sleep(for: .seconds(seconds + 1))
            if self.state == .recording { self.stop() }
        }
    }

    // MARK: Actions

    @objc private func record() {
        guard state == .idle else { return }
        guard ScreenCapturePermission.isGranted else {
            ScreenCapturePermission.request()
            showPermissionAlert()
            return
        }
        guard let screen = NSScreen.main,
              let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            return alert("No display found.")
        }
        send(.beginSelection)
        send(.confirmSelection)
        let target = CaptureTarget(displayID: displayID, sourceRect: CGRect(origin: .zero, size: screen.frame.size),
                                   scale: screen.backingScaleFactor)
        let options = RecordingOptions(fps: 30, showsCursor: true, highlightsClicks: true, capturesSystemAudio: true)
        let url = Self.recordingsDirectory.appending(path: "\(UUID().uuidString).mov")
        let started = Date()
        Task {
            do {
                try await recorder.start(target: target, options: options, outputURL: url)
                log.info("Recording started in \(Date().timeIntervalSince(started), format: .fixed(precision: 2)) s")
                send(.recordingStarted)
                startTimer()
            } catch {
                send(.startFailed(error.localizedDescription))
                fail(error)
            }
        }
    }

    @objc private func togglePause() {
        switch state {
        case .recording:
            recorder.pause()
            elapsedBeforePause = elapsed
            runningSince = nil
            send(.pause)
        case .paused:
            recorder.resume()
            runningSince = Date()
            send(.resume)
        default:
            break
        }
        updateTitle()
    }

    @objc private func stop() {
        guard state == .recording || state == .paused else { return }
        send(.stop)
        stopTimer()
        Task {
            do {
                let url = try await recorder.stop()
                send(.recordingFinished(url))
                try await exportAndReveal(url)
            } catch {
                if state == .finishing { send(.recordingFailed(error.localizedDescription)) }
                fail(error)
            }
        }
    }

    // MARK: Export

    private func exportAndReveal(_ recording: URL) async throws {
        send(.export)
        defer {
            send(.exportFinished)
            send(.closeEditor)
            try? FileManager.default.removeItem(at: recording)
        }
        let asset = AVURLAsset(url: recording)
        let track = try await asset.loadTracks(withMediaType: .video)[0]
        let natural = try await track.load(.naturalSize)
        let duration = try await asset.load(.duration)
        let full = PixelSize(width: Int(natural.width), height: Int(natural.height))
        let range = CMTimeRange(start: .zero, duration: duration)

        let folder = URL.desktopDirectory.appending(path: "Kapt Dev", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)
            .timeSeparator(.omitted).dateTimeSeparator(.space))
        let mp4 = folder.appending(path: "\(stamp).mp4")
        let gif = folder.appending(path: "\(stamp).gif")

        let service = ExportService()
        try await service.export(source: recording,
                                 options: ExportOptions(format: .mp4H264, timeRange: range, fps: 30, size: full, isMuted: false),
                                 to: mp4) { _ in }
        try await service.export(source: recording,
                                 options: ExportOptions(format: .gif, timeRange: range, fps: 15,
                                                        size: CaptureGeometry.scaled(full, toWidth: full.width / 2), isMuted: true),
                                 to: gif) { _ in }
        log.info("Exported \(mp4.path, privacy: .public) and \(gif.path, privacy: .public)")
        NSWorkspace.shared.activateFileViewerSelecting([mp4, gif])
    }

    // MARK: State & UI

    private func send(_ event: SessionEvent) {
        state = SessionReducer.reduce(state, event)
    }

    private func recordingStoppedUnexpectedly(_ error: RecordingError, partial: URL?) {
        stopTimer()
        state = .idle
        alert(error.localizedDescription)
        if let partial { NSWorkspace.shared.activateFileViewerSelecting([partial]) }
    }

    private func fail(_ error: Error) {
        log.error("\(error.localizedDescription, privacy: .public)")
        stopTimer()
        alert(error.localizedDescription)
        state = .idle
    }

    private var elapsed: TimeInterval {
        elapsedBeforePause + (runningSince.map { Date().timeIntervalSince($0) } ?? 0)
    }

    private func startTimer() {
        elapsedBeforePause = 0
        runningSince = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateTitle() }
        }
        updateTitle()
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        runningSince = nil
        statusItem.button?.title = ""
    }

    private func updateTitle() {
        guard state == .recording || state == .paused else { return }
        let seconds = Int(elapsed)
        statusItem.button?.title = String(format: " %d:%02d", seconds / 60, seconds % 60)
        statusItem.button?.contentTintColor = state == .recording ? .systemRed : nil
    }

    private func updateMenu() {
        recordItem.isEnabled = state == .idle
        pauseItem.isEnabled = state == .recording || state == .paused
        pauseItem.title = state == .paused ? "Resume" : "Pause"
        stopItem.isEnabled = state == .recording || state == .paused
        if state == .idle { statusItem.button?.contentTintColor = nil }
    }

    private func showPermissionAlert() {
        let alert = NSAlert()
        alert.messageText = "Kapt needs Screen Recording permission"
        alert.informativeText = "Enable it in System Settings → Privacy & Security → Screen & System Audio Recording, then relaunch Kapt."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    private func alert(_ message: String) {
        let alert = NSAlert()
        alert.messageText = message
        NSApp.activate()
        alert.runModal()
    }

    private static var recordingsDirectory: URL {
        URL.cachesDirectory.appending(path: "Kapt/Recordings", directoryHint: .isDirectory)
    }
}
