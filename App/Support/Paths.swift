import Foundation

enum Paths {
    /// Intermediate recordings (deleted when their editor closes).
    static var recordings: URL {
        URL.cachesDirectory.appending(path: "dev.soo.kapt/Recordings", directoryHint: .isDirectory)
    }

    /// Exports for destinations that don't ask for a location (Copy, Open With).
    static var exports: URL {
        URL.cachesDirectory.appending(path: "dev.soo.kapt/Exports", directoryHint: .isDirectory)
    }

    static var applicationSupport: URL {
        URL.applicationSupportDirectory.appending(path: "dev.soo.kapt", directoryHint: .isDirectory)
    }

    static func newRecordingURL() -> URL {
        recordings.appending(path: "\(UUID().uuidString).mov")
    }
}
