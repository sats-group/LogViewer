import Foundation
@testable import LogViewer
import SwiftUI
import Testing

@Suite("SpecialEntryRule validation")
struct SpecialEntryRuleValidationTests {
    @Test(arguments: ["logged in", "user (\\d+) logged in", "(?i)LOGIN|signed in", "^\\[.*\\]$"])
    func validPatterns(pattern: String) {
        #expect(SpecialEntryRule.validationError(for: pattern) == nil)
    }

    @Test func emptyPattern() {
        #expect(SpecialEntryRule.validationError(for: "") == "Enter a pattern.")
    }

    @Test(arguments: [
        ("launched (app", "expected ')'"),
        ("[a-z", "expected ']'"),
        ("*abc", "quantifier '*' must appear after expression"),
    ])
    func invalidPatternsExplainWhy(pattern: String, reason: String) throws {
        let message = try #require(SpecialEntryRule.validationError(for: pattern))
        #expect(message == "Invalid regular expression: \(reason).")
    }

    @Test func appLaunchRuleIsAValidRegex() {
        #expect(SpecialEntryRule.validationError(for: SpecialEntryRule.appLaunch.pattern) == nil)
        #expect(SpecialEntryRule.defaults == [.appLaunch])
    }

    @Test func textColorFollowsBackground() {
        #expect(Color.Resolved(red: 1, green: 0.9, blue: 0.2).prefersDarkText)
        #expect(!Color.Resolved(red: 0.1, green: 0.1, blue: 0.5).prefersDarkText)
        #expect(!SpecialEntryRule.appLaunch.color.prefersDarkText)
    }
}

@MainActor
@Suite("LogStore special entry rules")
struct LogStoreSpecialRulesTests {
    static let log = """
    [2026-11-06 11:04:30][ℹ️INFO] {AppLog} == launched app 1.0.0 - 3144
    [2026-11-06 11:04:31][ℹ️INFO] {Auth} user 42 logged in
    [2026-11-06 11:04:32][👨‍💻DEBUG] {Networking} request started
    [2026-11-06 11:04:33][ℹ️INFO] {Auth} user 42 logged out
    """

    static let orange = Color.Resolved(red: 1, green: 0.5, blue: 0)
    static let launch = "== launched app 1.0.0 - 3144"

    func makeStore(
        userDefaults: UserDefaults = .standard,
        prefix: String? = nil,
        defaultRules: [SpecialEntryRule] = SpecialEntryRule.defaults,
    ) async -> LogStore {
        let store = LogStore(
            source: .text(Self.log),
            configuration: LogViewerConfiguration(
                userDefaults: userDefaults,
                settingsKeyPrefix: prefix,
                defaultSpecialRules: defaultRules,
            ),
        )
        await store.load()
        return store
    }

    func specialMessages(_ store: LogStore) -> [String] {
        store.entries.filter { $0.specialEntryStyle != nil }.map(\.message)
    }

    @Test func appLaunchIsADefaultRule() async {
        let store = await makeStore()
        #expect(store.specialRules == [.appLaunch])
        #expect(specialMessages(store) == [Self.launch])
        #expect(store.entries.first?.specialEntryStyle?.systemImage == "power")
    }

    @Test func appLaunchCanBeDisabledEditedAndDeleted() async {
        let store = await makeStore()
        store.specialRules[0].isEnabled = false
        #expect(specialMessages(store).isEmpty)

        store.specialRules[0].isEnabled = true
        store.specialRules[0].pattern = "launched app 2\\."
        #expect(specialMessages(store).isEmpty)

        store.specialRules = []
        #expect(specialMessages(store).isEmpty)
        #expect(store.missingDefaultRules == [.appLaunch])
    }

    @Test func deletedDefaultsCanBeRestored() async {
        let store = await makeStore()
        store.specialRules = []
        store.restoreDefaultRules()
        #expect(store.specialRules == [.appLaunch])
        #expect(store.missingDefaultRules.isEmpty)
        #expect(specialMessages(store) == [Self.launch])
    }

    @Test func addedRuleMarksMatchingEntries() async {
        let store = await makeStore()
        store.specialRules.append(SpecialEntryRule(name: "Auth", pattern: "logged (in|out)", color: Self.orange))
        #expect(specialMessages(store) == [Self.launch, "user 42 logged in", "user 42 logged out"])
    }

    @Test func firstMatchingRuleWins() async {
        let store = await makeStore()
        store.specialRules.insert(SpecialEntryRule(name: "Everything", pattern: ".*", color: Self.orange), at: 0)
        #expect(store.entries.allSatisfy { $0.specialEntryStyle?.systemImage == "flag.fill" })

        store.specialRules.move(fromOffsets: [1], toOffset: 0)
        #expect(store.entries.first?.specialEntryStyle?.systemImage == "power")
    }

    @Test func invalidStoredPatternIsIgnored() async {
        let store = await makeStore()
        store.specialRules.append(SpecialEntryRule(name: "Broken", pattern: "logged (in", color: Self.orange))
        #expect(specialMessages(store) == [Self.launch])
    }

    @Test func configurationCanChangeTheDefaults() async {
        let none = await makeStore(defaultRules: [])
        #expect(specialMessages(none).isEmpty)

        let auth = SpecialEntryRule(name: "Auth", pattern: "logged in", color: Self.orange)
        let custom = await makeStore(defaultRules: [auth])
        #expect(specialMessages(custom) == ["user 42 logged in"])
    }

    @Test func matchCount() async {
        let store = await makeStore()
        #expect(store.matchCount(for: "logged") == 2)
        #expect(store.matchCount(for: "(?i)USER") == 2)
        #expect(store.matchCount(for: "nothing here") == 0)
        #expect(store.matchCount(for: "logged (in") == nil)
        #expect(store.matchCount(for: "") == nil)
    }

    @Test func ruleEntriesSurviveFilters() async {
        let store = await makeStore()
        store.specialRules.append(SpecialEntryRule(name: "Login", pattern: "logged in", color: Self.orange))
        store.showOnly(category: "Networking")
        #expect(store.filteredLogs.map(\.message) == [Self.launch, "user 42 logged in", "request started"])
    }

    @Test func rulesAreSavedIncludingDeletions() async throws {
        let suiteName = "LogViewerTests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let first = await makeStore(userDefaults: defaults, prefix: "test.")
        #expect(first.specialRules == [.appLaunch])
        let auth = SpecialEntryRule(name: "Auth", pattern: "logged in", color: Self.orange, isEnabled: false)
        first.specialRules = [auth]

        // The saved list replaces the defaults, so a deleted App Launch stays deleted.
        let second = await makeStore(userDefaults: defaults, prefix: "test.")
        #expect(second.specialRules == [auth])
    }
}
