import Foundation
@testable import LogViewer
import Testing

@MainActor
@Suite("LogStore delete original logs")
struct LogStoreDeleteSourceTests {
    static let log = """
    [2026-10-20 09:45:54][ℹ️INFO] {A} first
    [2026-10-20 09:45:56][ℹ️INFO] {B} second
    """

    struct DeleteFailed: Error {}

    func makeStore(_ source: LogSource) async -> LogStore {
        let store = LogStore(source: source, configuration: LogViewerConfiguration(settingsKeyPrefix: nil))
        await store.load()
        return store
    }

    @Test func textSourceCantDelete() async {
        let store = await makeStore(.text(Self.log))
        #expect(!store.canDeleteSource)
    }

    @Test func fileSourceIsEmptiedAndViewerCleared() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).log")
        try Self.log.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }

        let store = await makeStore(.file(url))
        #expect(store.canDeleteSource)
        #expect(store.entries.count == 2)

        await store.deleteSourceLogs()
        #expect(store.deleteError == nil)
        #expect(store.entries.isEmpty)
        #expect(try String(contentsOf: url, encoding: .utf8).isEmpty)

        await store.load()
        #expect(store.entries.isEmpty)
        #expect(store.loadError == nil)
    }

    @Test func failedDeleteKeepsEntriesAndReportsError() async {
        let log = Self.log
        let store = await makeStore(.custom({ log }, delete: { throw DeleteFailed() }))
        await store.deleteSourceLogs()
        #expect(store.deleteError != nil)
        #expect(store.entries.count == 2)
    }
}
