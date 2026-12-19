import CoreGraphics

/// User-facing recording options.
public struct RecordingOptions: Codable, Equatable, Sendable {
    public var fps: Int
    public var showsCursor: Bool
    public var highlightsClicks: Bool
    public var capturesSystemAudio: Bool
    /// `nil` = microphone off.
    public var microphoneDeviceID: String?

    public init(fps: Int = 30, showsCursor: Bool = true, highlightsClicks: Bool = false,
                capturesSystemAudio: Bool = false, microphoneDeviceID: String? = nil) {
        self.fps = fps
        self.showsCursor = showsCursor
        self.highlightsClicks = highlightsClicks
        self.capturesSystemAudio = capturesSystemAudio
        self.microphoneDeviceID = microphoneDeviceID
    }

    var audioSources: Set<AudioSource> {
        var sources: Set<AudioSource> = []
        if capturesSystemAudio { sources.insert(.system) }
        if microphoneDeviceID != nil { sources.insert(.microphone) }
        return sources
    }
}

/// What to capture: a rect on one display.
public struct CaptureTarget: Sendable, Equatable {
    public var displayID: CGDirectDisplayID
    /// Display-local points, top-left origin (see ``CaptureGeometry/sourceRect(forGlobalRect:displayFrame:)``).
    public var sourceRect: CGRect
    /// The display's backing scale factor.
    public var scale: CGFloat

    public init(displayID: CGDirectDisplayID, sourceRect: CGRect, scale: CGFloat) {
        self.displayID = displayID
        self.sourceRect = sourceRect
        self.scale = scale
    }
}
