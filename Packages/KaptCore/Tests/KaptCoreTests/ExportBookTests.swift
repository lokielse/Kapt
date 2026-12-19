import Foundation
import Testing
@testable import KaptCore

private let a = URL(filePath: "/tmp/a.mov")
private let b = URL(filePath: "/tmp/b.mov")

@Suite struct ExportQueueTests {
    @Test func deletesSourceAfterLastExport() {
        var book = ExportBook()
        let first = UUID(), second = UUID()
        book.add(id: first, source: a)
        book.add(id: second, source: a)
        book.markSourceDisposable(a)
        #expect(book.sourcesToDelete() == [])
        #expect(book.hasRunning(for: a))
        book.finish(id: first)
        #expect(book.sourcesToDelete() == [])
        book.finish(id: second)
        #expect(book.sourcesToDelete() == [a])
        #expect(book.sourcesToDelete() == [])
        #expect(!book.hasRunning(for: a))
    }

    @Test func deletesImmediatelyWhenIdle() {
        var book = ExportBook()
        book.markSourceDisposable(a)
        #expect(book.sourcesToDelete() == [a])
    }

    @Test func notDisposableNeverDeleted() {
        var book = ExportBook()
        let id = UUID()
        book.add(id: id, source: b)
        book.finish(id: id)
        #expect(book.sourcesToDelete() == [])
    }

    @Test func finishingUnknownIDIsHarmless() {
        var book = ExportBook()
        book.finish(id: UUID())
        book.add(id: UUID(), source: a)
        #expect(book.hasRunning(for: a))
        #expect(!book.hasRunning(for: b))
    }
}
