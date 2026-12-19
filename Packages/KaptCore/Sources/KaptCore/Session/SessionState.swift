import Foundation

/// The capture lifecycle: selecting an area, recording it, and finishing the file.
/// Editing and exporting are separate per-file lifecycles (UI spec §9.1), so a new selection can
/// start while editors are open or exports run.
public enum SessionState: Equatable, Sendable {
    case idle
    case selecting
    case starting
    case recording
    case paused
    case finishing
    case failed(String)
}

public enum SessionEvent: Equatable, Sendable {
    case beginSelection
    case cancel
    case confirmSelection
    case recordingStarted
    case startFailed(String)
    case pause
    case resume
    case stop
    case recordingFinished(URL)
    case recordingFailed(String)
    case dismissError
}

/// Pure transition function for ``SessionState``. Events that are invalid for a state leave it unchanged.
public enum SessionReducer {
    public static func reduce(_ state: SessionState, _ event: SessionEvent) -> SessionState {
        switch (state, event) {
        case (.idle, .beginSelection): .selecting
        case (.selecting, .cancel): .idle
        case (.selecting, .confirmSelection): .starting
        case (.starting, .recordingStarted): .recording
        case let (.starting, .startFailed(message)): .failed(message)
        case (.recording, .pause): .paused
        case (.paused, .resume): .recording
        case (.recording, .stop), (.paused, .stop): .finishing
        case (.recording, .cancel), (.paused, .cancel): .idle
        case (.finishing, .recordingFinished): .idle
        case let (.finishing, .recordingFailed(message)): .failed(message)
        case (.failed, .dismissError): .idle
        default: state
        }
    }

    /// The event the global "Toggle Kapt" shortcut triggers in a given state, if any.
    /// While selecting it starts recording only when a selection exists (Kap behaviour).
    public static func shortcutEvent(for state: SessionState, hasSelection: Bool) -> SessionEvent? {
        switch state {
        case .idle: .beginSelection
        case .selecting: hasSelection ? .confirmSelection : nil
        case .recording, .paused: .stop
        default: nil
        }
    }
}
