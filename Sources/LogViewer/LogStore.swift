import Foundation

enum Order {
    case fromOldToNew
    case fromNewToOld
}

/// Consecutive log entries that happened on the same calendar day.
struct LogDaySection: Identifiable {
    let day: Date
    let entries: [LogEntry]

    var id: Date {
        day
    }
}

/// Loads, filters and orders the entries shown by ``LogViewerView``.
@Observable
final class LogStore {
    private let source: LogSource
    private let parser: any LogParser
    private let settings: FilterSettings

    /// Entries as the parser produced them, before special-entry rules are applied.
    private var parsedEntries: [LogEntry] = []
    /// Parsed entries with the special-entry rules applied.
    private(set) var entries: [LogEntry] = [] {
        didSet { refilter() }
    }

    /// Rules that turn matching entries into dividers. The first enabled match wins.
    /// Starts from the configuration's defaults (App Launch) until the user edits the list.
    var specialRules: [SpecialEntryRule] {
        didSet {
            settings.saveSpecialRules(specialRules)
            applySpecialRules()
        }
    }

    /// The configuration's default rules, for restoring ones the user deleted.
    let defaultSpecialRules: [SpecialEntryRule]

    /// Default rules no longer in the list, e.g. because the user deleted them.
    var missingDefaultRules: [SpecialEntryRule] {
        defaultSpecialRules.filter { rule in !specialRules.contains { $0.id == rule.id } }
    }

    func restoreDefaultRules() {
        specialRules.append(contentsOf: missingDefaultRules)
    }

    var searchText: String = "" {
        didSet { refilter() }
    }

    var traceID: String? {
        didSet { refilter() }
    }

    /// First day to show (start of day, inclusive); `nil` means no lower limit.
    /// Not saved between launches, since the available days depend on the loaded logs.
    var fromDay: Date? {
        didSet { refilter() }
    }

    /// Last day to show (start of day, inclusive); `nil` means no upper limit.
    var toDay: Date? {
        didSet { refilter() }
    }

    /// Categories the user has hidden. Stored as exclusions so categories that appear in new logs are
    /// visible by default, and saved so a noisy category stays hidden across launches.
    var excludedCategories: Set<String> {
        didSet {
            settings.saveExcludedCategories(excludedCategories)
            refilter()
        }
    }

    /// Saved so a severity preference (e.g. "Warnings and Above") survives relaunches.
    var selectedLevels: Set<LogLevel> {
        didSet {
            settings.saveSelectedLevels(selectedLevels)
            refilter()
        }
    }

    /// Keeps special entries (e.g. app-launch dividers) visible while category, level, trace and search
    /// filters hide other entries, so matching entries keep their context. The date range still applies.
    var alwaysShowsSpecialEntries: Bool {
        didSet {
            settings.saveAlwaysShowsSpecialEntries(alwaysShowsSpecialEntries)
            refilter()
        }
    }

    /// All categories in the loaded logs, sorted by name.
    private(set) var categories: [CategoryItem] = []
    /// Number of log entries per category name.
    private(set) var categoryCounts: [String: Int] = [:]
    /// Number of log entries per level.
    private(set) var levelCounts: [LogLevel: Int] = [:]
    /// Days that have at least one entry (start of day), oldest first.
    private(set) var availableDays: [Date] = []
    /// Number of log entries per day (keyed by start of day).
    private(set) var dayCounts: [Date: Int] = [:]

    var entriesOrder: Order = .fromOldToNew {
        didSet { refilter() }
    }

    private(set) var loadError: String?
    private(set) var isLoading = false
    /// False until the first load attempt finishes, so the "No Logs" state doesn't flash on launch.
    private(set) var hasLoaded = false

    /// Cached result of applying the filters, so the list body doesn't re-filter and re-sort on every evaluation.
    private(set) var filteredLogs: [LogEntry] = []
    private(set) var sections: [LogDaySection] = []

    init(source: LogSource, configuration: LogViewerConfiguration) {
        self.source = source
        self.parser = configuration.parser
        self.settings = FilterSettings(
            userDefaults: configuration.userDefaults,
            keyPrefix: configuration.settingsKeyPrefix,
        )
        self.defaultSpecialRules = configuration.defaultSpecialRules
        self.specialRules = settings.loadSpecialRules() ?? configuration.defaultSpecialRules
        self.alwaysShowsSpecialEntries = settings.loadAlwaysShowsSpecialEntries(
            default: configuration.alwaysShowsSpecialEntries,
        )
        self.excludedCategories = settings.loadExcludedCategories()
        self.selectedLevels = settings.loadSelectedLevels()
    }

    var hasActiveFilters: Bool {
        !hiddenCategoryNames.isEmpty
            || selectedLevels != Set(LogLevel.allCases)
            || traceID != nil
            || !searchText.isEmpty
            || hasDateRange
    }

    var hasDateRange: Bool {
        fromDay != nil || toDay != nil
    }

    /// Sets the start of the range from any picked date. Days without logs move forward to the next
    /// day that has logs, and the start never goes past the end. Picking the first day removes the limit.
    func setFromDay(_ date: Date) {
        let day = Calendar.current.startOfDay(for: date)
        guard let snapped = availableDays.first(where: { $0 >= day }) ?? availableDays.last else { return }
        let clamped = toDay.map { min(snapped, $0) } ?? snapped
        fromDay = clamped == availableDays.first ? nil : clamped
    }

    /// Sets the end of the range from any picked date. Days without logs move back to the previous
    /// day that has logs, and the end never goes before the start. Picking the last day removes the limit.
    func setToDay(_ date: Date) {
        let day = Calendar.current.startOfDay(for: date)
        guard let snapped = availableDays.last(where: { $0 <= day }) ?? availableDays.first else { return }
        let clamped = fromDay.map { max(snapped, $0) } ?? snapped
        toDay = clamped == availableDays.last ? nil : clamped
    }

    func showOnly(day: Date) {
        let day = Calendar.current.startOfDay(for: day)
        fromDay = day
        toDay = day
    }

    func clearDateRange() {
        fromDay = nil
        toDay = nil
    }

    /// The entry with the most recent timestamp among the visible ones.
    var latestEntry: LogEntry? {
        switch entriesOrder {
        case .fromOldToNew: filteredLogs.last
        case .fromNewToOld: filteredLogs.first
        }
    }

    /// Hidden categories that actually exist in the loaded logs.
    var hiddenCategoryNames: Set<String> {
        excludedCategories.intersection(categories.map(\.name))
    }

    func showOnly(category: String) {
        excludedCategories = Set(categories.map(\.name)).subtracting([category])
    }

    func clearFilters() {
        excludedCategories = []
        selectedLevels = Set(LogLevel.allCases)
        traceID = nil
        searchText = ""
        clearDateRange()
    }

    /// Reads and parses the source. Reading and parsing happen off the main actor.
    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer {
            isLoading = false
            hasLoaded = true
        }

        do {
            let loaded = try await Self.readAndParse(source: source, parser: parser)
            levelCounts = Dictionary(loaded.map { ($0.level, 1) }, uniquingKeysWith: +)
            categoryCounts = Dictionary(loaded.map { ($0.category, 1) }, uniquingKeysWith: +)
            categories = categoryCounts.keys.sorted().map { CategoryItem(name: $0) }
            let calendar = Calendar.current
            dayCounts = Dictionary(loaded.map { (calendar.startOfDay(for: $0.date), 1) }, uniquingKeysWith: +)
            availableDays = dayCounts.keys.sorted()
            // Drop range ends that no longer exist in the reloaded logs.
            if let fromDay, dayCounts[fromDay] == nil {
                self.fromDay = nil
            }
            if let toDay, dayCounts[toDay] == nil {
                self.toDay = nil
            }
            parsedEntries = loaded
            applySpecialRules()
            loadError = nil
        } catch {
            loadError = String(describing: error)
        }
    }

    @concurrent
    private nonisolated static func readAndParse(source: LogSource, parser: any LogParser) async throws -> [LogEntry] {
        let text = try await source.load()
        return try parser.parse(text).sorted { ($0.date, $0.lineNumber) < ($1.date, $1.lineNumber) }
    }

    /// Removes all entries from the viewer. The source is not modified.
    /// Filter preferences (hidden categories, levels) are kept.
    func clearLogs() {
        parsedEntries = []
        entries = []
        categories = []
        categoryCounts = [:]
        levelCounts = [:]
        availableDays = []
        dayCounts = [:]
        traceID = nil
        clearDateRange()
    }

    /// Number of loaded entries whose message matches `pattern`, or `nil` if it isn't a valid regex.
    func matchCount(for pattern: String) -> Int? {
        guard !pattern.isEmpty, let regex = try? Regex(pattern) else { return nil }
        return parsedEntries.count { (try? regex.firstMatch(in: $0.message)) != nil }
    }

    private func applySpecialRules() {
        let compiled = specialRules
            .filter(\.isEnabled)
            .compactMap { rule in rule.regex.map { (style: rule.style, regex: $0) } }

        entries = parsedEntries.map { entry in
            let match = compiled.first { (try? $0.regex.firstMatch(in: entry.message)) != nil }
            // A custom parser may set a style itself; a matching rule takes precedence over it.
            return entry.withSpecialEntryStyle(match?.style ?? entry.specialEntryStyle)
        }
    }

    private func refilter() {
        // `entries` is kept sorted oldest-first, so ordering is just an optional reverse.
        // The range is inclusive: everything on `toDay`, up to the start of the following day.
        let rangeEnd = toDay.flatMap { Calendar.current.date(byAdding: .day, value: 1, to: $0) }
        var hasRegularMatch = false
        let matching = entries.filter { entry in
            guard (fromDay.map { entry.date >= $0 } ?? true),
                  (rangeEnd.map { entry.date < $0 } ?? true)
            else {
                return false
            }
            let passesFilters = !excludedCategories.contains(entry.category)
                && selectedLevels.contains(entry.level)
                && (traceID == nil || entry.traceID == traceID)
                && (searchText.isEmpty || entry.message.localizedCaseInsensitiveContains(searchText))
            if passesFilters {
                hasRegularMatch = true
                return true
            }
            return alwaysShowsSpecialEntries && entry.specialEntryStyle != nil
        }
        // Special entries are context for matching entries. On their own they'd hide the
        // "no results" state, so drop them when nothing else matches.
        let visible = hasRegularMatch ? matching : []
        filteredLogs = entriesOrder == .fromOldToNew ? visible : visible.reversed()
        sections = Self.groupByDay(filteredLogs)
    }

    private static func groupByDay(_ entries: [LogEntry]) -> [LogDaySection] {
        let calendar = Calendar.current
        var result: [LogDaySection] = []
        var currentDay: Date?
        var bucket: [LogEntry] = []

        for entry in entries {
            let day = calendar.startOfDay(for: entry.date)
            if day != currentDay, let currentDay {
                result.append(LogDaySection(day: currentDay, entries: bucket))
                bucket = []
            }
            currentDay = day
            bucket.append(entry)
        }
        if let currentDay {
            result.append(LogDaySection(day: currentDay, entries: bucket))
        }
        return result
    }
}

/// Saves filter choices in `UserDefaults` under prefixed keys; does nothing when the prefix is `nil`.
private struct FilterSettings {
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
