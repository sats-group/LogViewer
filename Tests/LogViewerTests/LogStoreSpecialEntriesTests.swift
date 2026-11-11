import Foundation
@testable import LogViewer
import Testing

@MainActor
@Suite("LogStore special entries")
struct LogStoreSpecialEntriesTests {
    static let log = """
    [2026-11-06 11:04:30][ℹ️INFO] {AppLog} == launched app 1.0.0 - 3144
    [2026-11-06 11:04:31][👨‍💻DEBUG] {Networking} request started
    [2026-11-06 11:04:32][☠️ERROR] {HealthKit} authorization failed
    [2026-11-12 09:00:00][ℹ️INFO] {AppLog} == launched app 1.0.1 - 3150
    [2026-11-12 09:00:01][☠️ERROR] {HealthKit} still failing
    """

    func makeStore(alwaysShowsSpecialEntries: Bool = true) async -> LogStore {
        let store = LogStore(
            source: .text(Self.log),
            configuration: LogViewerConfiguration(
                settingsKeyPrefix: nil,
                alwaysShowsSpecialEntries: alwaysShowsSpecialEntries,
            ),
        )
        await store.load()
        return store
    }

    func messages(_ store: LogStore) -> [String] {
        store.filteredLogs.map(\.message)
    }

    @Test func defaultsToOn() async {
        let store = await makeStore()
        #expect(store.alwaysShowsSpecialEntries)
    }

    @Test func keepsSpecialEntriesWhenFilteringOtherCategories() async {
        let store = await makeStore()
        store.showOnly(category: "HealthKit")
        #expect(messages(store) == [
            "== launched app 1.0.0 - 3144",
            "authorization failed",
            "== launched app 1.0.1 - 3150",
            "still failing",
        ])
    }

    @Test func keepsSpecialEntriesForLevelAndSearchFilters() async {
        let store = await makeStore()
        store.selectedLevels = [.error]
        store.searchText = "still"
        #expect(messages(store) == ["== launched app 1.0.0 - 3144", "== launched app 1.0.1 - 3150", "still failing"])
    }

    @Test func turningItOffHidesFilteredSpecialEntries() async {
        let store = await makeStore()
        store.showOnly(category: "HealthKit")
        store.alwaysShowsSpecialEntries = false
        #expect(messages(store) == ["authorization failed", "still failing"])
    }

    @Test func specialEntriesAloneShowNothing() async {
        let store = await makeStore()
        store.searchText = "no such message"
        #expect(store.filteredLogs.isEmpty)
    }

    @Test func dateRangeStillApplies() async throws {
        let store = await makeStore()
        store.showOnly(category: "HealthKit")
        try store.showOnly(day: #require(Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 12))))
        #expect(messages(store) == ["== launched app 1.0.1 - 3150", "still failing"])
    }

    @Test func configurationDefaultCanBeOff() async {
        let store = await makeStore(alwaysShowsSpecialEntries: false)
        store.showOnly(category: "HealthKit")
        #expect(messages(store) == ["authorization failed", "still failing"])
    }

    @Test func settingIsSaved() throws {
        let suiteName = "LogViewerTests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let configuration = LogViewerConfiguration(userDefaults: defaults, settingsKeyPrefix: "test.")

        let first = LogStore(source: .text(Self.log), configuration: configuration)
        #expect(first.alwaysShowsSpecialEntries)
        first.alwaysShowsSpecialEntries = false

        let second = LogStore(source: .text(Self.log), configuration: configuration)
        #expect(!second.alwaysShowsSpecialEntries)
    }
}
