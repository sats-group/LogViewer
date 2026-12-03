import Foundation
@testable import LogViewer
import Testing

@MainActor
@Suite("LogStore saved searches")
struct LogStoreSavedSearchesTests {
    static let log = """
    [2026-10-20 09:45:54][ℹ️INFO] {Networking} request started
    [2026-10-20 09:45:55][☠️ERROR] {Networking} request failed: timeout
    [2026-10-20 09:45:56][👨‍💻DEBUG] {Router} presenting sheet
    [2026-11-06 11:04:30][⚠️WARNING] {Tracking} event dropped
    """

    func makeStore(_ text: String = Self.log, defaults: UserDefaults? = nil) async -> LogStore {
        let configuration = if let defaults {
            LogViewerConfiguration(userDefaults: defaults, settingsKeyPrefix: "test.")
        } else {
            LogViewerConfiguration(settingsKeyPrefix: nil)
        }
        let store = LogStore(source: .text(text), configuration: configuration)
        await store.load()
        return store
    }

    func messages(_ store: LogStore) -> [String] {
        store.filteredLogs.map(\.message)
    }

    @Test func savingCapturesTheFiltersAndMakesTheSearchActive() async {
        let store = await makeStore()
        store.showOnly(category: "Networking")
        store.selectedLevels = [.error]
        store.searchText = "timeout"

        let search = store.saveCurrentFilters(named: "  Network timeouts  ")

        #expect(search.name == "Network timeouts")
        #expect(search.filters.categories == .only(["Networking"]))
        #expect(search.filters.levels == [.error])
        #expect(search.filters.searchText == "timeout")
        #expect(store.activeSavedSearchID == search.id)
        #expect(!store.isActiveSavedSearchModified)
    }

    @Test func applyingRestoresEveryFilter() async throws {
        let store = await makeStore()
        store.excludedCategories = ["Router"]
        store.selectedLevels = LogLevel.atLeast(.warning)
        store.traceID = "91B120B0"
        try store.showOnly(day: #require(Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 20))))
        let search = store.saveCurrentFilters(named: "Warnings")

        store.clearFilters()
        #expect(store.activeSavedSearchID == nil)
        store.apply(search)

        #expect(store.matches(search.filters))
        #expect(store.excludedCategories == ["Router"])
        #expect(store.selectedLevels == LogLevel.atLeast(.warning))
        #expect(store.traceID == "91B120B0")
        #expect(store.fromDay != nil && store.fromDay == store.toDay)
        #expect(store.activeSavedSearchID == search.id)
    }

    @Test func onlySearchesHideCategoriesThatAppearLater() async {
        let store = await makeStore()
        store.showOnly(category: "Networking")
        let search = store.saveCurrentFilters(named: "Network")

        let other = await makeStore(Self.log + "\n[2026-11-06 11:04:31][ℹ️INFO] {Payments} new category")
        other.apply(search)

        #expect(other.hiddenCategoryNames == ["Router", "Tracking", "Payments"])
        #expect(messages(other) == ["request started", "request failed: timeout"])
    }

    @Test func changingFiltersMarksTheSearchModifiedAndUpdateSavesThem() async {
        let store = await makeStore()
        store.selectedLevels = [.error]
        let search = store.saveCurrentFilters(named: "Errors")

        store.searchText = "timeout"
        #expect(store.isActiveSavedSearchModified)

        store.updateSavedSearch(id: search.id)
        #expect(!store.isActiveSavedSearchModified)
        #expect(store.savedSearches.first?.filters.searchText == "timeout")
        #expect(store.savedSearches.count == 1)
    }

    @Test func renamingAndDeleting() async {
        let store = await makeStore()
        store.searchText = "request"
        let first = store.saveCurrentFilters(named: "First")
        store.searchText = "sheet"
        let second = store.saveCurrentFilters(named: "Second")

        store.renameSavedSearch(id: first.id, to: " Requests ")
        #expect(store.savedSearches.map(\.name) == ["Requests", "Second"])

        store.moveSavedSearches(fromOffsets: [1], toOffset: 0)
        #expect(store.savedSearches.map(\.name) == ["Second", "Requests"])

        store.deleteSavedSearch(id: second.id)
        #expect(store.savedSearches.map(\.id) == [first.id])
        #expect(store.activeSavedSearchID == nil)
    }

    @Test func savedSearchesPersistAcrossStores() async throws {
        let suiteName = "LogViewerTests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = await makeStore(defaults: defaults)
        store.selectedLevels = [.error]
        store.showOnly(category: "Networking")
        let search = store.saveCurrentFilters(named: "Network errors")

        let reloaded = await makeStore(defaults: defaults)
        #expect(reloaded.savedSearches == [search])
        #expect(reloaded.activeSavedSearchID == nil)
    }

    @Test(arguments: [
        (Set<String>(), CategoryFilter.all),
        (Set(["Router"]), .hiding(["Router"])),
        (Set(["Router", "Tracking"]), .only(["Networking"])),
    ])
    func categoryFilterUsesTheShorterForm(hidden: Set<String>, expected: CategoryFilter) {
        let filter = CategoryFilter(hidden: hidden, allCategories: ["Networking", "Router", "Tracking"])
        #expect(filter == expected)
    }

    @Test func summaryDescribesTheFilters() {
        #expect(FilterSnapshot().summary == "No filters")
        let filters = FilterSnapshot(
            searchText: "timeout",
            categories: .only(["Networking"]),
            levels: LogLevel.atLeast(.warning),
        )
        #expect(filters.summary == "Level: Warning+ · “timeout” · Only Networking")
    }
}
