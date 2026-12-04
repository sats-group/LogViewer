import Foundation
@testable import LogViewer
import Testing

@MainActor
@Suite("LogStore import")
struct LogStoreImportTests {
    nonisolated static let original = """
    [2026-10-20 09:45:54][ℹ️INFO] {A} original
    """

    static let imported = """
    [2026-10-21 10:00:00][ℹ️INFO] {B} imported one
    [2026-10-21 10:00:01][❗️WARNING] {B} imported two
    """

    func makeStore() async -> LogStore {
        let store = LogStore(
            source: .custom({ Self.original }, delete: {}),
            configuration: LogViewerConfiguration(settingsKeyPrefix: nil),
        )
        await store.load()
        return store
    }

    func writeTemporaryFile(_ text: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).log")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    @Test func importReplacesShownLogs() async throws {
        let store = await makeStore()
        let url = try writeTemporaryFile(Self.imported)
        defer { try? FileManager.default.removeItem(at: url) }

        await store.importLogs(from: url)
        #expect(store.importError == nil)
        #expect(store.importedFileName == url.lastPathComponent)
        #expect(store.entries.map(\.message) == ["imported one", "imported two"])
        #expect(store.categories.map(\.name) == ["B"])
    }

    @Test func reloadKeepsShowingImportedLogs() async throws {
        let store = await makeStore()
        let url = try writeTemporaryFile(Self.imported)
        await store.importLogs(from: url)
        // The file was read once, so removing it doesn't affect a reload.
        try FileManager.default.removeItem(at: url)

        await store.load()
        #expect(store.loadError == nil)
        #expect(store.entries.count == 2)
    }

    @Test func showOriginalLogsGoesBack() async {
        let store = await makeStore()
        await store.showImported(text: Self.imported, fileName: "other.log")
        #expect(!store.canDeleteSource)

        await store.showOriginalLogs()
        #expect(store.importedFileName == nil)
        #expect(store.entries.map(\.message) == ["original"])
        #expect(store.canDeleteSource)
    }

    @Test func missingFileReportsErrorAndKeepsLogs() async {
        let store = await makeStore()
        await store.importLogs(from: URL(filePath: "/nonexistent/\(UUID().uuidString).log"))
        #expect(store.importError != nil)
        #expect(store.importedFileName == nil)
        #expect(store.entries.map(\.message) == ["original"])
    }
}
