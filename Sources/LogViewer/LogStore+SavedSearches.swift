import Foundation

extension LogStore {
    /// The current filters, in the form a saved search stores them.
    var currentFilters: FilterSnapshot {
        FilterSnapshot(
            searchText: searchText,
            categories: CategoryFilter(hidden: hiddenCategoryNames, allCategories: Set(categories.map(\.name))),
            levels: selectedLevels,
            traceID: traceID,
            fromDay: fromDay,
            toDay: toDay,
        )
    }

    var activeSavedSearch: SavedSearch? {
        activeSavedSearchID.flatMap { id in savedSearches.first { $0.id == id } }
    }

    /// Whether the filters differ from the active saved search, so it can be updated.
    var isActiveSavedSearchModified: Bool {
        guard let activeSavedSearch else { return false }
        return !matches(activeSavedSearch.filters)
    }

    /// Whether the current filters are what `filters` would apply to the loaded logs.
    func matches(_ filters: FilterSnapshot) -> Bool {
        searchText == filters.searchText
            && selectedLevels == filters.levels
            && traceID == filters.traceID
            && fromDay == filters.fromDay
            && toDay == filters.toDay
            && hiddenCategoryNames == filters.categories.hiddenCategories(in: Set(categories.map(\.name)))
    }

    /// Replaces the current filters with the saved search's and marks it as active.
    func apply(_ search: SavedSearch) {
        let filters = search.filters
        searchText = filters.searchText
        excludedCategories = filters.categories.hiddenCategories(in: Set(categories.map(\.name)))
        selectedLevels = filters.levels
        traceID = filters.traceID
        fromDay = filters.fromDay
        toDay = filters.toDay
        activeSavedSearchID = search.id
    }

    /// Saves the current filters under `name` and marks the new search as active.
    @discardableResult
    func saveCurrentFilters(named name: String) -> SavedSearch {
        let search = SavedSearch(name: Self.trimmedName(name), filters: currentFilters)
        savedSearches.append(search)
        activeSavedSearchID = search.id
        return search
    }

    /// Replaces a saved search's filters with the current ones.
    func updateSavedSearch(id: SavedSearch.ID) {
        guard let index = savedSearches.firstIndex(where: { $0.id == id }) else { return }
        savedSearches[index].filters = currentFilters
        activeSavedSearchID = id
    }

    func renameSavedSearch(id: SavedSearch.ID, to name: String) {
        guard let index = savedSearches.firstIndex(where: { $0.id == id }) else { return }
        savedSearches[index].name = Self.trimmedName(name)
    }

    func deleteSavedSearches(atOffsets offsets: IndexSet) {
        let deleted = Set(offsets.map { savedSearches[$0].id })
        savedSearches.remove(atOffsets: offsets)
        if let activeSavedSearchID, deleted.contains(activeSavedSearchID) {
            self.activeSavedSearchID = nil
        }
    }

    func deleteSavedSearch(id: SavedSearch.ID) {
        guard let index = savedSearches.firstIndex(where: { $0.id == id }) else { return }
        deleteSavedSearches(atOffsets: [index])
    }

    func moveSavedSearches(fromOffsets source: IndexSet, toOffset destination: Int) {
        savedSearches.move(fromOffsets: source, toOffset: destination)
    }

    private static func trimmedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
