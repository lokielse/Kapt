import Foundation

/// A finished export shown in Export History.
public struct ExportRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var fileURL: URL?
    public var bytes: Int64?
    public var createdAt: Date
    /// "done", "failed: <message>" or "cancelled".
    public var status: String

    public init(id: UUID, title: String, fileURL: URL?, bytes: Int64?, createdAt: Date, status: String) {
        self.id = id
        self.title = title
        self.fileURL = fileURL
        self.bytes = bytes
        self.createdAt = createdAt
        self.status = status
    }
}

/// Persists the newest 50 export records as JSON.
public struct ExportHistoryStore: Sendable {
    public static let limit = 50
    public let file: URL
    public private(set) var records: [ExportRecord]

    public init(file: URL) {
        self.file = file
        let data = try? Data(contentsOf: file)
        records = data.flatMap { try? JSONDecoder().decode([ExportRecord].self, from: $0) } ?? []
    }

    public mutating func add(_ record: ExportRecord) {
        records.removeAll { $0.id == record.id }
        records.insert(record, at: 0)
        if records.count > Self.limit { records.removeLast(records.count - Self.limit) }
    }

    public func save() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: file, options: .atomic)
    }
}
