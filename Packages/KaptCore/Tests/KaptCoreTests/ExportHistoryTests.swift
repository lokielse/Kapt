import Foundation
import Testing
@testable import KaptCore

@Suite struct ExportHistoryTests {
    private func record(_ i: Int) -> ExportRecord {
        ExportRecord(id: UUID(), title: "Kapt \(i).gif", fileURL: URL(filePath: "/tmp/\(i).gif"), bytes: Int64(i),
                     createdAt: Date(timeIntervalSince1970: Double(i)), status: "done")
    }

    @Test func roundTripsNewestFirstCappedAtFifty() throws {
        let file = tmp("exports.json")
        var store = ExportHistoryStore(file: file)
        for i in 0..<60 { store.add(record(i)) }
        try store.save()
        let loaded = ExportHistoryStore(file: file)
        #expect(loaded.records.count == 50)
        #expect(loaded.records.first?.title == "Kapt 59.gif")
        #expect(loaded.records.last?.title == "Kapt 10.gif")
    }

    @Test func missingOrCorruptFileLoadsEmpty() throws {
        #expect(ExportHistoryStore(file: tmp("none.json")).records.isEmpty)
        let bad = tmp("bad.json")
        try Data("not json".utf8).write(to: bad)
        #expect(ExportHistoryStore(file: bad).records.isEmpty)
    }
}
