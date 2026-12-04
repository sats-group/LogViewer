import Foundation
@testable import LogViewer
import Testing

@MainActor
@Suite("LogStore invalid lines")
struct LogStoreInvalidLinesTests {
    static let log = """
    leftover from a rotated file
    [2026-10-20 09:45:54][ℹ️INFO] {A} first
    [2026-10-20 09:45:55][TRACE] {A} unknown level
    [2026-10-20 09:45:56][ℹ️INFO] {B} second
    """

    func makeStore(_ text: String = Self.log) async -> LogStore {
        let store = LogStore(
            source: .text(text),
            configuration: LogViewerConfiguration(settingsKeyPrefix: nil),
        )
        await store.load()
        return store
    }

    @Test func loadShowsValidEntriesAndKeepsInvalidLines() async {
        let store = await makeStore()
        #expect(store.loadError == nil)
        #expect(store.entries.map(\.message) == ["first", "second"])
        #expect(store.invalidLines.map(\.lineNumber) == [1, 3])
        #expect(store.invalidLines.map(\.reason) == [.beforeFirstEntry, .unknownLevel])
    }

    @Test func textWithoutEntriesLoadsWithoutAnError() async {
        let store = await makeStore("not a log\nstill not a log")
        #expect(store.loadError == nil)
        #expect(store.entries.isEmpty)
        #expect(store.invalidLines.count == 2)
    }

    @Test func reloadingShowsTheNoticeAgain() async {
        let store = await makeStore()
        store.isInvalidLinesNoticeDismissed = true
        await store.load()
        #expect(!store.isInvalidLinesNoticeDismissed)
        #expect(store.invalidLines.count == 2)
    }

    @Test func clearingLogsClearsInvalidLines() async {
        let store = await makeStore()
        store.clearLogs()
        #expect(store.invalidLines.isEmpty)
    }
}
