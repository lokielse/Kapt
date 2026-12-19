import AppKit
import KaptCore
import OSLog

private let log = Logger(subsystem: "dev.soo.kapt", category: "session")

/// What the coordinator needs from the selection overlay.
@MainActor
protocol OverlayPresenting: AnyObject {
    func show()
    func hide()
    func enterRecording()
    func exitRecordingStart()
    var hasSelection: Bool { get }
    func recordSelection()
}

/// Owns the capture lifecycle (`SessionState`): overlay → recording → finished file.
@MainActor @Observable
final class SessionCoordinator {
    private(set) var state: SessionState = .idle
    /// The finished `.mov` and the backing scale of the display it was recorded on.
    @ObservationIgnored var onRecordingFinished: ((URL, CGFloat) -> Void)?
    /// Checks run before the overlay opens (permissions); returns false to abort.
    @ObservationIgnored var canOpenOverlay: () -> Bool = { true }
    @ObservationIgnored weak var overlay: OverlayPresenting?

    @ObservationIgnored private let recorder = ScreenRecorder()
    @ObservationIgnored private var captureScale: CGFloat = 2
    @ObservationIgnored private var elapsedBeforePause: TimeInterval = 0
    @ObservationIgnored private var runningSince: Date?

    init() {
        recorder.onError = { [weak self] error, partial in
            Task { @MainActor in self?.recordingStoppedUnexpectedly(error, partial: partial) }
        }
    }

    /// Recorded time, excluding pauses.
    var elapsed: TimeInterval {
        elapsedBeforePause + (runningSince.map { Date().timeIntervalSince($0) } ?? 0)
    }

    // MARK: Overlay

    func toggleOverlay() {
        switch state {
        case .idle, .failed:
            guard canOpenOverlay() else { return }
            if case .failed = state { send(.dismissError) }
            send(.beginSelection)
            overlay?.show()
        case .selecting:
            cancelSelection()
        default:
            break
        }
    }

    func cancelSelection() {
        guard state == .selecting else { return }
        overlay?.hide()
        send(.cancel)
    }

    func handleShortcut() {
        guard let event = SessionReducer.shortcutEvent(for: state, hasSelection: overlay?.hasSelection ?? false) else {
            if state == .selecting { cancelSelection() } // Kap's shortcut toggles the overlay
            return
        }
        switch event {
        case .beginSelection: toggleOverlay()
        case .confirmSelection: overlay?.recordSelection()
        case .stop: stop()
        default: break
        }
    }

    // MARK: Recording

    /// Kap takes about 3 s to start recording: the overlay stays dimmed, then lightens and the menu bar icon
    /// changes when recording begins. Users rely on that pause to get ready, so Kapt waits too before
    /// starting (not recorded; Esc cancels it), a little shorter: 1 s.
    static let startDelay: Duration = .seconds(1)
    @ObservationIgnored private var startTask: Task<Void, Never>?

    func startRecording(target: CaptureTarget, delay: Duration = SessionCoordinator.startDelay) {
        guard state == .selecting else { return }
        send(.confirmSelection)
        captureScale = target.scale
        let options = RecordingOptions(fps: Defaults.record60fps ? 60 : 30,
                                       showsCursor: Defaults.showCursor,
                                       highlightsClicks: Defaults.highlightClicks,
                                       capturesSystemAudio: Defaults.systemAudio,
                                       microphoneDeviceID: Defaults.recordAudio ? AudioDevices.selectedInputID() : nil)
        let url = Paths.newRecordingURL()
        let started = Date()
        startTask = Task {
            do {
                try await Task.sleep(for: delay)
            } catch {
                return // cancelled by cancelStart()
            }
            do {
                try await recorder.start(target: target, options: options, outputURL: url)
                log.info("Recording started in \(Date().timeIntervalSince(started), format: .fixed(precision: 2)) s")
                elapsedBeforePause = 0
                runningSince = Date()
                send(.recordingStarted)
                overlay?.enterRecording()
            } catch {
                log.error("Start failed: \(error.localizedDescription, privacy: .public)")
                // Back to the overlay so the user can retry (the session stays in selecting).
                state = .selecting
                overlay?.exitRecordingStart()
                Alerts.show("Kapt couldn’t start recording.", info: error.localizedDescription)
            }
        }
    }

    /// Esc during the start delay: back to the overlay with the selection intact.
    func cancelStart() {
        guard state == .starting, let startTask, !startTask.isCancelled else { return }
        startTask.cancel()
        self.startTask = nil
        state = .selecting
        overlay?.exitRecordingStart()
    }

    func pause() {
        guard state == .recording else { return }
        recorder.pause()
        elapsedBeforePause = elapsed
        runningSince = nil
        send(.pause)
    }

    func resume() {
        guard state == .paused else { return }
        recorder.resume()
        runningSince = Date()
        send(.resume)
    }

    func stop() {
        guard state == .recording || state == .paused else { return }
        // Activate while the user's click or shortcut is still current: macOS (cooperative activation)
        // refuses a later request, and the editor would open behind the frontmost app.
        NSApp.activate()
        overlay?.hide()
        send(.stop)
        runningSince = nil
        Task {
            do {
                let url = try await recorder.stop()
                send(.recordingFinished(url))
                onRecordingFinished?(url, captureScale)
            } catch {
                send(.recordingFailed(error.localizedDescription))
                Alerts.show("The recording failed.", info: error.localizedDescription)
                send(.dismissError)
            }
            elapsedBeforePause = 0
        }
    }

    private func recordingStoppedUnexpectedly(_ error: RecordingError, partial: URL?) {
        guard state == .recording || state == .paused else { return }
        overlay?.hide()
        runningSince = nil
        elapsedBeforePause = 0
        state = .idle
        if let partial {
            onRecordingFinished?(partial, captureScale)
            Alerts.show("Recording stopped unexpectedly.", info: error.localizedDescription + " The part recorded so far was kept.")
        } else {
            Alerts.show("Recording stopped unexpectedly.", info: error.localizedDescription)
        }
    }

    private func send(_ event: SessionEvent) {
        state = SessionReducer.reduce(state, event)
    }

    // MARK: Scripted runs

    /// `--dev-record-seconds N`: records the main display for N seconds, then stops (end-to-end checks).
    func runAutomaticRecordingIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--dev-record-seconds"), index + 1 < args.count,
              let seconds = Double(args[index + 1]),
              let screen = NSScreen.screens.first,
              let displayID = screen.displayID else { return }
        send(.beginSelection)
        startRecording(target: CaptureTarget(displayID: displayID, sourceRect: CGRect(origin: .zero, size: screen.frame.size),
                                             scale: screen.backingScaleFactor), delay: .zero)
        Task {
            try? await Task.sleep(for: .seconds(seconds + 1))
            stop()
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    /// Stable identifier used to persist per-display state.
    var displayUUID: String {
        guard let id = displayID, let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "unknown" }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
