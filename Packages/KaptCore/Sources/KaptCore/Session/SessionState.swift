import Foundation

/// The lifecycle of one recording session. Only one session exists at a time.
public enum SessionState: Equatable, Sendable {
    case idle
    case selecting
    case starting
    case recording
    case paused
    case finishing
    case editing(URL)
    case exporting(URL)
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
    case export
    case exportFinished
    case exportFailed(String)
    case closeEditor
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
        case let (.finishing, .recordingFinished(url)): .editing(url)
        case let (.finishing, .recordingFailed(message)): .failed(message)
        case let (.editing(url), .export): .exporting(url)
        case (.editing, .closeEditor): .idle
        case let (.exporting(url), .exportFinished),
             let (.exporting(url), .exportFailed),
             let (.exporting(url), .cancel): .editing(url)
        case (.failed, .dismissError): .idle
        default: state
        }
    }

    /// The event the global start/stop shortcut triggers in a given state, if any.
    public static func shortcutEvent(for state: SessionState) -> SessionEvent? {
        switch state {
        case .idle: .beginSelection
        case .selecting: .confirmSelection
        case .recording, .paused: .stop
        default: nil
        }
    }
}
