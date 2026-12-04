import Foundation

/// A named set of filters the user saved so they can apply it again later.
struct SavedSearch: Identifiable, Hashable, Codable {
    var id: UUID
    var name: String
    var filters: FilterSnapshot

    init(id: UUID = UUID(), name: String, filters: FilterSnapshot) {
        self.id = id
        self.name = name
        self.filters = filters
    }
}

/// The filters that a saved search restores. "Always Show Special Entries" is a display setting, not a
/// filter, so it isn't part of it.
struct FilterSnapshot: Hashable, Codable {
    var searchText: String = ""
    var categories: CategoryFilter = .all
    /// Level names, so the stored form doesn't depend on `LogLevel`'s cases being `Codable`.
    private var levelNames: [String] = LogLevel.allCases.map(\.name)
    var traceID: String?
    var fromDay: Date?
    var toDay: Date?

    init(
        searchText: String = "",
        categories: CategoryFilter = .all,
        levels: Set<LogLevel> = Set(LogLevel.allCases),
        traceID: String? = nil,
        fromDay: Date? = nil,
        toDay: Date? = nil,
    ) {
        self.searchText = searchText
        self.categories = categories
        self.levelNames = LogLevel.allCases.filter(levels.contains).map(\.name)
        self.traceID = traceID
        self.fromDay = fromDay
        self.toDay = toDay
    }

    var levels: Set<LogLevel> {
        get { Set(LogLevel.allCases.filter { levelNames.contains($0.name) }) }
        set { levelNames = LogLevel.allCases.filter(newValue.contains).map(\.name) }
    }

    /// Short description of what's filtered, e.g. "Level: Warning+ · “timeout” · Only Networking".
    var summary: String {
        var parts: [String] = []
        if levels != Set(LogLevel.allCases) {
            parts.append("Level: \(LogLevel.summary(of: levels))")
        }
        if !searchText.isEmpty {
            parts.append("“\(searchText)”")
        }
        switch categories {
        case .all:
            break
        case let .only(names):
            parts.append(names.count == 1 ? "Only \(names.first!)" : "Only \(names.count) categories")
        case let .hiding(names):
            parts.append(names.count == 1 ? "Hiding \(names.first!)" : "Hiding \(names.count) categories")
        }
        if let traceID {
            parts.append("Trace \(traceID)")
        }
        if fromDay != nil || toDay != nil {
            parts.append("Date range")
        }
        return parts.isEmpty ? "No filters" : parts.joined(separator: " · ")
    }
}

/// Which categories a saved search shows.
enum CategoryFilter: Hashable, Codable {
    /// Every category.
    case all
    /// Every category except these, including categories that only appear in later logs.
    case hiding(Set<String>)
    /// Only these categories; categories that appear in later logs stay hidden.
    case only(Set<String>)

    /// Captures the current category choice in whichever form is shorter, so "only Networking" keeps
    /// meaning that when the search is applied to logs with new categories.
    init(hidden: Set<String>, allCategories: Set<String>) {
        let shown = allCategories.subtracting(hidden)
        if hidden.isEmpty {
            self = .all
        } else if shown.count < hidden.count {
            self = .only(shown)
        } else {
            self = .hiding(hidden)
        }
    }

    /// The categories to hide among the ones in the loaded logs.
    func hiddenCategories(in allCategories: Set<String>) -> Set<String> {
        switch self {
        case .all: []
        case let .hiding(names): names
        case let .only(names): allCategories.subtracting(names)
        }
    }
}

extension LogLevel {
    /// Short description of a level selection, e.g. "All", "Warning+", "Error", "Debug, Error".
    static func summary(of levels: Set<LogLevel>) -> String {
        if levels == Set(allCases) {
            return "All"
        }
        if levels.isEmpty {
            return "None"
        }
        if let minimum = levels.min(by: { $0.severity < $1.severity }),
           levels.count > 1,
           levels == atLeast(minimum)
        {
            return "\(minimum.name)+"
        }
        if levels.count <= 2 {
            return levels
                .sorted { $0.severity < $1.severity }
                .map(\.name)
                .joined(separator: ", ")
        }
        return "\(levels.count) of \(allCases.count)"
    }
}
