import Foundation

/// Bookkeeping for running exports, so a new recording's intermediate file is deleted only once its editor
/// is closed **and** no export still reads it (UI spec §9.1).
public struct ExportBook: Sendable {
    private var running: [UUID: URL] = [:]
    private var disposable: Set<URL> = []

    public init() {}

    public mutating func add(id: UUID, source: URL) {
        running[id] = source
    }

    /// The export is done, failed or was cancelled.
    public mutating func finish(id: UUID) {
        running[id] = nil
    }

    /// The editor for a new recording closed: delete the source when nothing reads it any more.
    public mutating func markSourceDisposable(_ source: URL) {
        disposable.insert(source)
    }

    public func hasRunning(for source: URL) -> Bool {
        running.values.contains(source)
    }

    /// Disposable sources with no running exports. Each is returned once.
    public mutating func sourcesToDelete() -> [URL] {
        let ready = disposable.filter { !hasRunning(for: $0) }.sorted { $0.path < $1.path }
        disposable.subtract(ready)
        return ready
    }
}
