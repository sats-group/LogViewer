import Foundation

/// Options for ``LogViewerView``.
public struct LogViewerConfiguration {
    /// Navigation title of the screen.
    public var title: String
    /// Turns raw log text into entries.
    public var parser: any LogParser
    /// Where filter choices (hidden categories, selected levels) are saved.
    public var userDefaults: UserDefaults
    /// Prefix for the saved keys, so several viewers or apps sharing a store don't collide.
    /// Pass `nil` to not save filter choices at all.
    public var settingsKeyPrefix: String?
    /// Initial value of the "Always Show Special Entries" setting, used until the user changes it.
    /// When on, entries matched by a ``SpecialEntryRule`` stay visible while other filters hide entries.
    public var alwaysShowsSpecialEntries: Bool
    /// Rules used until the user changes the rule list (and always, when settings aren't saved).
    public var defaultSpecialRules: [SpecialEntryRule]

    public init(
        title: String = "Logs",
        parser: any LogParser = DefaultLogParser(),
        userDefaults: UserDefaults = .standard,
        settingsKeyPrefix: String? = "LogViewer.",
        alwaysShowsSpecialEntries: Bool = true,
        defaultSpecialRules: [SpecialEntryRule] = SpecialEntryRule.defaults,
    ) {
        self.title = title
        self.parser = parser
        self.userDefaults = userDefaults
        self.settingsKeyPrefix = settingsKeyPrefix
        self.alwaysShowsSpecialEntries = alwaysShowsSpecialEntries
        self.defaultSpecialRules = defaultSpecialRules
    }
}
