import Foundation
@testable import LogViewer
import Testing

@MainActor
@Suite("LogStore date range")
struct LogStoreDateFilterTests {
    /// Three days with entries, including one at the very end of 6 Nov to check the inclusive end.
    static let log = """
    [2026-10-20 09:45:54][ℹ️INFO] {A} first day
    [2026-11-06 00:00:00][ℹ️INFO] {A} second day, midnight
    [2026-11-06 11:04:30][ℹ️INFO] {B} second day
    [2026-11-06 23:59:59.999][ℹ️INFO] {B} second day, last moment
    [2026-11-12 09:07:30][ℹ️INFO] {C} third day
    """

    // The parser and the store both use the current time zone and calendar by default.
    let oct20 = Self.day(2026, 10, 20)
    let nov6 = Self.day(2026, 11, 6)
    let nov12 = Self.day(2026, 11, 12)

    static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
    }

    func makeStore() async -> LogStore {
        let store = LogStore(
            source: .text(Self.log),
            configuration: LogViewerConfiguration(settingsKeyPrefix: nil),
        )
        await store.load()
        return store
    }

    func messages(_ store: LogStore) -> [String] {
        store.filteredLogs.map(\.message)
    }

    @Test func availableDaysAndCounts() async {
        let store = await makeStore()
        #expect(store.availableDays == [oct20, nov6, nov12])
        #expect(store.dayCounts == [oct20: 1, nov6: 3, nov12: 1])
        #expect(!store.hasDateRange)
        #expect(store.filteredLogs.count == 5)
    }

    @Test func fromDayOnly() async {
        let store = await makeStore()
        store.fromDay = nov6
        #expect(messages(store) == [
            "second day, midnight", "second day", "second day, last moment", "third day",
        ])
    }

    @Test func toDayOnlyIncludesTheWholeDay() async {
        let store = await makeStore()
        store.toDay = nov6
        #expect(messages(store) == [
            "first day", "second day, midnight", "second day", "second day, last moment",
        ])
    }

    @Test func singleDay() async {
        let store = await makeStore()
        store.showOnly(day: Self.day(2026, 11, 6).addingTimeInterval(3600 * 15))
        #expect(store.fromDay == nov6)
        #expect(store.toDay == nov6)
        #expect(store.filteredLogs.count == 3)
    }

    @Test func pickedDaysSnapToDaysWithLogs() async {
        let store = await makeStore()
        // 1 Nov has no logs: From moves forward to 6 Nov, To moves back to 20 Oct.
        store.setFromDay(Self.day(2026, 11, 1))
        #expect(store.fromDay == nov6)

        store.fromDay = nil
        store.setToDay(Self.day(2026, 11, 1))
        #expect(store.toDay == oct20)
    }

    @Test func fromNeverPassesToAndViceVersa() async {
        let store = await makeStore()
        store.toDay = nov6
        store.setFromDay(nov12)
        #expect(store.fromDay == nov6)

        store.toDay = nil
        store.fromDay = nov6
        store.setToDay(oct20)
        #expect(store.toDay == nov6)
    }

    @Test func pickingTheOuterDaysRemovesTheLimit() async {
        let store = await makeStore()
        store.setFromDay(oct20)
        store.setToDay(nov12)
        #expect(store.fromDay == nil)
        #expect(store.toDay == nil)
        #expect(!store.hasDateRange)

        // Dates outside the logs clamp to the first/last day, which also means no limit.
        store.setFromDay(Self.day(2020, 1, 1))
        store.setToDay(Self.day(2030, 1, 1))
        #expect(!store.hasDateRange)
    }

    @Test func clearingResetsTheRange() async {
        let store = await makeStore()
        store.fromDay = nov6
        store.toDay = nov12
        #expect(store.hasActiveFilters)

        store.clearFilters()
        #expect(store.fromDay == nil)
        #expect(store.toDay == nil)
        #expect(!store.hasActiveFilters)
        #expect(store.filteredLogs.count == 5)
    }

    @Test func clearingLogsResetsDays() async {
        let store = await makeStore()
        store.fromDay = nov6
        store.clearLogs()
        #expect(store.availableDays.isEmpty)
        #expect(store.dayCounts.isEmpty)
        #expect(store.fromDay == nil)
    }
}
