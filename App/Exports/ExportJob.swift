import AppKit
import KaptCore

/// One conversion (Kap's "export"): runs in the global queue, outlives its editor window.
@MainActor @Observable
final class ExportJob: Identifiable {
    enum Status: Equatable {
        case running(Double)
        case done(URL, Int64)
        case failed(String)
        case cancelled
    }

    let id = UUID()
    let source: URL
    let options: ExportOptions
    let destination: Destination
    /// File name with extension, e.g. `Kapt 2026-12-19 at 10.15.30.gif`.
    let title: String
    let createdAt = Date()
    /// Where the file is written: the chosen save location, or a cache folder for Copy / Open With.
    let outputURL: URL
    var status: Status = .running(0)
    var thumbnail: NSImage?
    @ObservationIgnored var task: Task<Void, Never>?

    init(source: URL, options: ExportOptions, destination: Destination, title: String, outputURL: URL) {
        self.source = source
        self.options = options
        self.destination = destination
        self.title = title
        self.outputURL = outputURL
    }

    var isRunning: Bool { if case .running = status { true } else { false } }
    var resultURL: URL? { if case let .done(url, _) = status { url } else { nil } }

    var formatTitle: String { options.format.title }
    var durationText: String { options.timeRange.duration.clockString }
}
