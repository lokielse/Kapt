import AVFoundation
import KaptCore
import Observation

/// One file open in the editor: playback, trim range and export options.
@MainActor @Observable
final class EditorDocument {
    enum Mode: Equatable { case editing, converting(UUID) }

    let sourceURL: URL
    let isNewRecording: Bool
    /// Backing scale of the display it was recorded on (1 for opened files): GIF defaults to 1× points.
    let pointScale: CGFloat
    let title: String
    @ObservationIgnored let player: AVPlayer
    @ObservationIgnored let asset: AVURLAsset

    private(set) var isLoaded = false
    private(set) var duration: CMTime = .zero
    private(set) var sourceSize = PixelSize(width: 2, height: 2)
    private(set) var sourceFPS = 30
    private(set) var hasAudio = false
    private(set) var currentTime: CMTime = .zero
    private(set) var isPlaying = false
    var trimStart: CMTime = .zero { didSet { updateBoundary() } }
    var trimEnd: CMTime = .zero { didSet { updateBoundary() } }
    var isMuted = false { didSet { player.isMuted = isMuted } }
    var mode: Mode = .editing
    var options = EditorOptions(size: PixelSize(width: 2, height: 2), fps: 30, format: .mp4H264, destination: .saveToDisk)
    /// Once the user edits size or fps, switching formats no longer resets them.
    var userEditedSize = false

    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var boundaryObserver: Any?

    init(sourceURL: URL, isNewRecording: Bool, pointScale: CGFloat, createdAt: Date = Date()) {
        self.sourceURL = sourceURL
        self.isNewRecording = isNewRecording
        self.pointScale = max(1, pointScale)
        let created = (try? sourceURL.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? createdAt
        title = isNewRecording ? RecordingName.make(date: created) : sourceURL.deletingPathExtension().lastPathComponent
        asset = AVURLAsset(url: sourceURL)
        player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        player.actionAtItemEnd = .pause
    }

    func load() async throws {
        let duration = try await asset.load(.duration)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.noVideoTrack }
        let (natural, transform, rate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let size = natural.applying(transform)
        hasAudio = try await !asset.loadTracks(withMediaType: .audio).isEmpty
        sourceSize = PixelSize(width: Int(abs(size.width).rounded()), height: Int(abs(size.height).rounded()))
        sourceFPS = max(1, Int(rate.rounded()))
        self.duration = duration
        trimStart = .zero
        trimEnd = duration
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                self?.currentTime = time
                self?.isPlaying = self?.player.rate != 0
            }
        }
        options = initialOptions()
        isLoaded = true
    }

    func close() {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let boundaryObserver { player.removeTimeObserver(boundaryObserver) }
        timeObserver = nil
        boundaryObserver = nil
    }

    // MARK: Playback (loops inside the trimmed range)

    func togglePlay() {
        if player.rate != 0 {
            player.pause()
        } else {
            if currentTime < trimStart || currentTime >= trimEnd - frameDuration { seek(to: trimStart) }
            player.play()
        }
        isPlaying = player.rate != 0
    }

    func seek(to time: CMTime) {
        let clamped = min(max(time, .zero), duration)
        currentTime = clamped
        player.seek(to: clamped, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func step(_ frames: Int) {
        player.pause()
        seek(to: currentTime + CMTimeMultiply(frameDuration, multiplier: Int32(frames)))
    }

    /// I / O: set the trim in/out point at the playhead.
    func setIn() { trimStart = min(currentTime, trimEnd - frameDuration) }
    func setOut() { trimEnd = max(currentTime, trimStart + frameDuration) }

    var frameDuration: CMTime { CMTime(value: 1, timescale: CMTimeScale(sourceFPS)) }

    private func updateBoundary() {
        if let boundaryObserver { player.removeTimeObserver(boundaryObserver) }
        boundaryObserver = nil
        guard trimEnd > trimStart else { return }
        boundaryObserver = player.addBoundaryTimeObserver(forTimes: [NSValue(time: trimEnd)], queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.player.rate != 0 else { return }
                self.seek(to: self.trimStart)
                self.player.play()
            }
        }
    }
}

extension CMTime {
    /// `m:ss`, as Kap shows times in the editor.
    var clockString: String {
        let s = max(0, Int(seconds.isFinite ? seconds.rounded(.down) : 0))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
