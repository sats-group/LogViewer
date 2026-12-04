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
    /// The source the viewer was created with.
    private let originalSource: LogSource
    /// Logs from a file the user imported, shown in place of the original source until they switch back.
    private var importedSource: LogSource?
    /// Name of the imported file being shown, or `nil` when showing the original logs.
    private(set) var importedFileName: String?

    private var source: LogSource {
        importedSource ?? originalSource
    }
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

    /// Named filter sets the user saved, in the user's order.
    var savedSearches: [SavedSearch] {
        didSet { settings.saveSavedSearches(savedSearches) }
    }

    /// The saved search applied last. It stays set while the user tweaks filters, so they can update it;
    /// clearing the filters or deleting the search unsets it.
    var activeSavedSearchID: SavedSearch.ID?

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

    /// Lines the parser discarded in the last load, in source order.
    private(set) var invalidLines: [InvalidLogLine] = []
    /// Hides the invalid-lines notice until the next load. The lines stay reachable from the More menu.
    var isInvalidLinesNoticeDismissed = false

    private(set) var loadError: String?
    private(set) var isLoading = false
    /// False until the first load attempt finishes, so the "No Logs" state doesn't flash on launch.
    private(set) var hasLoaded = false

    /// Cached result of applying the filters, so the list body doesn't re-filter and re-sort on every evaluation.
    private(set) var filteredLogs: [LogEntry] = []
    private(set) var sections: [LogDaySection] = []

    init(source: LogSource, configuration: LogViewerConfiguration) {
        self.originalSource = source
        self.parser = configuration.parser
        self.settings = FilterSettings(
            userDefaults: configuration.userDefaults,
            keyPrefix: configuration.settingsKeyPrefix,
        )
        self.defaultSpecialRules = configuration.defaultSpecialRules
        self.specialRules = settings.loadSpecialRules() ?? configuration.defaultSpecialRules
        self.savedSearches = settings.loadSavedSearches()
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
        activeSavedSearchID = nil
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
            let result = try await Self.readAndParse(source: source, parser: parser)
            let loaded = result.entries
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
            invalidLines = result.invalidLines
            isInvalidLinesNoticeDismissed = false
            loadError = nil
        } catch {
            loadError = String(describing: error)
        }
    }

    @concurrent
    private nonisolated static func readAndParse(
        source: LogSource,
        parser: any LogParser,
    ) async throws -> LogParseResult {
        let text = try await source.load()
        var result = try parser.parseWithInvalidLines(text)
        result.entries.sort { ($0.date, $0.lineNumber) < ($1.date, $1.lineNumber) }
        result.invalidLines.sort { $0.lineNumber < $1.lineNumber }
        return result
    }

    /// Removes all entries from the viewer. The source is not modified.
    /// Filter preferences (hidden categories, levels) are kept.
    func clearLogs() {
        parsedEntries = []
        entries = []
        invalidLines = []
        categories = []
        categoryCounts = [:]
        levelCounts = [:]
        availableDays = []
        dayCounts = [:]
        traceID = nil
        clearDateRange()
    }

    /// Whether the original logs can be deleted. Not offered while an imported file is shown,
    /// so it's clear which logs would be deleted.
    var canDeleteSource: Bool {
        importedSource == nil && originalSource.canDelete
    }

    /// Error from the last import attempt, shown until dismissed.
    var importError: String?

    /// Replaces the shown logs with the contents of `url`. The original logs aren't changed.
    /// The file is read once and kept in memory, so access to it (e.g. a security-scoped URL) can end.
    func importLogs(from url: URL) async {
        do {
            let text = try await Self.readImportedFile(url)
            await showImported(text: text, fileName: url.lastPathComponent)
        } catch {
            importError = error.localizedDescription
        }
    }

    /// Replaces the shown logs with `text`, labelled with `fileName`.
    func showImported(text: String, fileName: String) async {
        importedSource = .text(text)
        importedFileName = fileName
        importError = nil
        clearLogs()
        await load()
    }

    /// Goes back to the logs from the viewer's own source.
    func showOriginalLogs() async {
        importedSource = nil
        importedFileName = nil
        clearLogs()
        await load()
    }

    @concurrent
    private nonisolated static func readImportedFile(_ url: URL) async throws -> String {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        // Lossy decoding: a few bad bytes in a log shouldn't stop the whole file from opening.
        return String(decoding: try Data(contentsOf: url), as: UTF8.self)
    }

    /// Error from the last attempt to delete the original logs, shown until dismissed.
    var deleteError: String?

    /// Deletes the original logs at the source, then clears the viewer.
    /// On failure the entries stay and ``deleteError`` explains why.
    func deleteSourceLogs() async {
        guard canDeleteSource else { return }
        do {
            try await originalSource.delete()
            deleteError = nil
            clearLogs()
        } catch {
            deleteError = error.localizedDescription
        }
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
