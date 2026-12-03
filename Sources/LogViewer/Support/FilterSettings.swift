import Foundation

/// Saves filter choices in `UserDefaults` under prefixed keys; does nothing when the prefix is `nil`.
struct FilterSettings {
    let userDefaults: UserDefaults
    let keyPrefix: String?

    private var excludedCategoriesKey: String? {
        keyPrefix.map { $0 + "excludedCategories" }
    }

    private var selectedLevelsKey: String? {
        keyPrefix.map { $0 + "selectedLevels" }
    }

    private var alwaysShowsSpecialEntriesKey: String? {
        keyPrefix.map { $0 + "alwaysShowsSpecialEntries" }
    }

    func loadAlwaysShowsSpecialEntries(default defaultValue: Bool) -> Bool {
        guard let key = alwaysShowsSpecialEntriesKey else { return defaultValue }
        return userDefaults.object(forKey: key) as? Bool ?? defaultValue
    }

    private var specialRulesKey: String? {
        keyPrefix.map { $0 + "specialEntryRules" }
    }

    /// The saved rule list, or `nil` if the user never changed it (so the defaults apply).
    func loadSpecialRules() -> [SpecialEntryRule]? {
        guard let key = specialRulesKey, let data = userDefaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([SpecialEntryRule].self, from: data)
    }

    func saveSpecialRules(_ rules: [SpecialEntryRule]) {
        guard let key = specialRulesKey, let data = try? JSONEncoder().encode(rules) else { return }
        userDefaults.set(data, forKey: key)
    }

    private var savedSearchesKey: String? {
        keyPrefix.map { $0 + "savedSearches" }
    }

    func loadSavedSearches() -> [SavedSearch] {
        guard let key = savedSearchesKey, let data = userDefaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([SavedSearch].self, from: data)) ?? []
    }

    func saveSavedSearches(_ searches: [SavedSearch]) {
        guard let key = savedSearchesKey, let data = try? JSONEncoder().encode(searches) else { return }
        userDefaults.set(data, forKey: key)
    }

    func saveAlwaysShowsSpecialEntries(_ value: Bool) {
        guard let key = alwaysShowsSpecialEntriesKey else { return }
        userDefaults.set(value, forKey: key)
    }

    func loadExcludedCategories() -> Set<String> {
        guard let key = excludedCategoriesKey else { return [] }
        return Set(userDefaults.stringArray(forKey: key) ?? [])
    }

    func saveExcludedCategories(_ categories: Set<String>) {
        guard let key = excludedCategoriesKey else { return }
        userDefaults.set(categories.sorted(), forKey: key)
    }

    func loadSelectedLevels() -> Set<LogLevel> {
        guard let key = selectedLevelsKey, let names = userDefaults.stringArray(forKey: key) else {
            return Set(LogLevel.allCases)
        }
        return Set(LogLevel.allCases.filter { names.contains($0.name) })
    }

    func saveSelectedLevels(_ levels: Set<LogLevel>) {
        guard let key = selectedLevelsKey else { return }
        userDefaults.set(levels.map(\.name).sorted(), forKey: key)
    }
}
