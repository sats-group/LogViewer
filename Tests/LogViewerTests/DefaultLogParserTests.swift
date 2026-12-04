import Foundation
@testable import LogViewer
import Testing

@Suite("DefaultLogParser")
struct DefaultLogParserTests {
    let utc = TimeZone(identifier: "UTC")!
    var parser: DefaultLogParser {
        DefaultLogParser(timeZone: utc)
    }

    func date(_ text: String) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = utc
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: text)!
    }

    @Test func parsesAllFields() throws {
        let line = "[2026-10-20 09:45:54][👨‍💻DEBUG] {Networking} 🔑[91B120B0] Authenticator: using valid OAuthToken"
        let entries = try parser.parse(line)

        #expect(entries.count == 1)
        let entry = try #require(entries.first)
        #expect(entry.lineNumber == 1)
        #expect(entry.rawLine == line)
        #expect(entry.date == date("2026-10-20 09:45:54"))
        #expect(entry.level == .debug)
        #expect(entry.category == "Networking")
        #expect(entry.message == "🔑[91B120B0] Authenticator: using valid OAuthToken")
        #expect(entry.traceID == "91B120B0")
        #expect(entry.specialEntryStyle == nil)
    }

    @Test(arguments: [
        ("[👨‍💻DEBUG]", LogLevel.debug),
        ("[ℹ️INFO]", .info),
        ("[⚠️WARNING]", .warning),
        ("[WARN]", .warning),
        ("[☠️ERROR]", .error),
    ])
    func parsesLevels(bracket: String, expected: LogLevel) throws {
        let entries = try parser.parse("[2026-10-20 09:45:54]\(bracket) {Cat} message")
        #expect(entries.first?.level == expected)
    }

    @Test(arguments: [
        ("54", 0.0),
        ("54.5", 0.5),
        ("54.123", 0.123),
        ("54.123456", 0.123456),
    ])
    func parsesFractionalSeconds(seconds: String, fraction: Double) throws {
        let entries = try parser.parse("[2026-10-20 09:45:\(seconds)][ℹ️INFO] {Cat} message")
        let entry = try #require(entries.first)
        #expect(abs(entry.date.timeIntervalSince(date("2026-10-20 09:45:54")) - fraction) < 0.000_001)
        #expect(entry.hasFractionalSeconds == seconds.contains("."))
    }

    @Test func logTimeShowsMillisecondsOnlyWhenAsked() throws {
        // The parser and the format both use the current time zone by default.
        let entries = try DefaultLogParser().parse("[2026-10-20 09:45:54.123][ℹ️INFO] {Cat} message")
        let date = try #require(entries.first).date
        #expect(date.formatted(.logTime(milliseconds: true)) == "09:45:54.123")
        #expect(date.formatted(.logTime(milliseconds: false)) == "09:45:54")
    }

    @Test func skipsEmptyLinesAndKeepsLineNumbers() throws {
        let text = """
        [2026-10-20 09:45:54][ℹ️INFO] {A} first


        [2026-10-20 09:45:55][ℹ️INFO] {B} second
        """
        let entries = try parser.parse(text)
        #expect(entries.map(\.lineNumber) == [1, 4])
        #expect(entries.map(\.category) == ["A", "B"])
    }

    @Test func messageWithoutTraceIDHasNone() throws {
        let entries = try parser.parse("[2026-10-20 09:45:54][ℹ️INFO] {Router} Presenting sheet [not-a-trace]")
        #expect(entries.first?.traceID == nil)
    }

    @Test func parserLeavesSpecialEntriesToTheRules() throws {
        // App launches are marked by the store's special-entry rules, not by the parser.
        let entries = try parser.parse("[2026-11-06 11:04:30][ℹ️INFO] {AppLog} == launched app 1.0.0 - 3144")
        #expect(entries.first?.specialEntryStyle == nil)
    }

    @Test func plainLinesContinueThePreviousEntry() throws {
        let text = "[2026-10-20 09:45:54][ℹ️INFO] {Cat} valid\nnot a log line"
        let result = try parser.parseWithInvalidLines(text)
        #expect(result.entries.map(\.message) == ["valid\nnot a log line"])
        #expect(result.entries.first?.rawLine == text)
        #expect(result.invalidLines.isEmpty)
    }

    @Test(arguments: [
        ("[2026-10-20 09:45:54][TRACE] {Cat} unknown level", InvalidLogLine.Reason.unknownLevel),
        ("[2026-13-20 09:45:54][ℹ️INFO] {Cat} month 13", .invalidTimestamp),
        ("[2026-10-20 09:45:54.][ℹ️INFO] {Cat} empty fraction", .invalidTimestamp),
        ("[2026-10-20 09:45:54.12a][ℹ️INFO] {Cat} non-digit fraction", .invalidTimestamp),
        ("[2026-10-20 09:45:54][ℹ️INFO] missing category", .missingCategory),
    ])
    func brokenHeaderLinesAreDiscardedAndReported(line: String, reason: InvalidLogLine.Reason) throws {
        let text = "[2026-10-20 09:45:54][ℹ️INFO] {Cat} valid\n" + line
        let result = try parser.parseWithInvalidLines(text)
        #expect(result.entries.map(\.message) == ["valid"])
        #expect(result.invalidLines == [InvalidLogLine(lineNumber: 2, text: line, reason: reason)])
    }

    @Test func linesAfterABrokenHeaderBelongToTheBrokenEntry() throws {
        let text = """
        [2026-10-20 09:45:54][ℹ️INFO] {A} first
          detail of first
        [2026-10-20 09:45:55][TRACE] {B} broken
          detail of broken

        [2026-10-20 09:45:56][ℹ️INFO] {C} third
        """
        let result = try parser.parseWithInvalidLines(text)
        #expect(result.entries.map(\.message) == ["first\n  detail of first", "third"])
        #expect(result.invalidLines.map(\.lineNumber) == [3, 4])
        #expect(result.invalidLines.map(\.reason) == [.unknownLevel, .partOfInvalidEntry])
    }

    @Test func multiLineEntryRunsUntilTheNextHeader() throws {
        let text = """
        [2026-11-10 09:19:11][👨‍💻DEBUG] {Push} Remote notification: RemoteNotification {
            title: Hello World

            body: This is test
        }
        [2026-11-10 09:19:12][ℹ️INFO] {Router} next entry
        """
        let entries = try parser.parse(text)

        #expect(entries.map(\.lineNumber) == [1, 6])
        #expect(entries.map(\.category) == ["Push", "Router"])
        let first = try #require(entries.first)
        #expect(first.message == """
        Remote notification: RemoteNotification {
            title: Hello World

            body: This is test
        }
        """)
        #expect(first.rawLine == text.components(separatedBy: "\n").prefix(5).joined(separator: "\n"))
        #expect(entries.last?.message == "next entry")
    }

    @Test func trailingBlankLinesAreNotPartOfTheEntry() throws {
        let text = "[2026-10-20 09:45:54][ℹ️INFO] {A} first\n  detail\n\n  \n[2026-10-20 09:45:55][ℹ️INFO] {B} second\n\n"
        let entries = try parser.parse(text)
        #expect(entries.map(\.message) == ["first\n  detail", "second"])
        #expect(entries.first?.rawLine == "[2026-10-20 09:45:54][ℹ️INFO] {A} first\n  detail")
    }

    @Test func linesBeforeTheFirstEntryAreReported() throws {
        let text = "  rest of a truncated entry\n\n}\n[2026-10-20 09:45:54][ℹ️INFO] {Cat} first"
        let result = try parser.parseWithInvalidLines(text)
        #expect(result.entries.map(\.lineNumber) == [4])
        #expect(result.entries.first?.message == "first")
        #expect(result.invalidLines.map(\.lineNumber) == [1, 3])
        #expect(result.invalidLines.allSatisfy { $0.reason == .beforeFirstEntry })
    }

    @Test func textWithoutAnyEntryReportsEveryLine() throws {
        let result = try parser.parseWithInvalidLines("\nnot a log line\nstill not one")
        #expect(result.entries.isEmpty)
        #expect(result.invalidLines.map(\.lineNumber) == [2, 3])
    }

    @Test func parseReturnsOnlyTheEntries() throws {
        let entries = try parser.parse("garbage\n[2026-10-20 09:45:54][ℹ️INFO] {Cat} valid")
        #expect(entries.map(\.message) == ["valid"])
    }

    @Test func customParsersReportNoInvalidLinesByDefault() throws {
        struct FixedParser: LogParser {
            func parse(_: String) throws -> [LogEntry] {
                []
            }
        }
        #expect(try FixedParser().parseWithInvalidLines("anything").invalidLines.isEmpty)
    }

    @Test func invalidLinesExportIncludesLineNumbersAndReasons() {
        let export = InvalidLinesExport(lines: [
            InvalidLogLine(lineNumber: 3, text: "[x][TRACE] {A} broken", reason: .unknownLevel),
        ])
        #expect(export.text == "Invalid log lines (1)\n\nLine 3 · Unknown level\n[x][TRACE] {A} broken\n")
    }

    @Test func emptyTextHasNoEntries() throws {
        #expect(try parser.parse("").isEmpty)
        #expect(try parser.parse("\n  \n").isEmpty)
    }

    @Test func traceIDComesFromTheHeaderLineOnly() throws {
        let text = """
        [2026-10-20 09:45:54][ℹ️INFO] {Cat} no trace here
            payload with [91B120B0] inside
        """
        let entries = try parser.parse(text)
        #expect(entries.first?.traceID == nil)
    }

    @Test func windowsLineEndingsAreOneLineBreak() throws {
        let text = "[2026-10-20 09:45:54][ℹ️INFO] {A} first\r\n  detail\r\n[2026-10-20 09:45:55][ℹ️INFO] {B} second"
        let entries = try parser.parse(text)
        #expect(entries.map(\.lineNumber) == [1, 3])
        #expect(entries.first?.message == "first\n  detail")
    }

    @Test func previewSampleParses() throws {
        let entries = try DefaultLogParser().parse(PreviewData.sampleLog)
        #expect(entries.count == 8)
        #expect(Set(entries.map(\.level)) == Set(LogLevel.allCases))
    }
}

@Suite("LogSource")
struct LogSourceTests {
    @Test func textSource() async throws {
        #expect(try await LogSource.text("hello").load() == "hello")
    }

    @Test func fileSourceRereadsOnEachLoad() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("LogViewerTests-\(UUID()).log")
        defer { try? FileManager.default.removeItem(at: url) }

        let source = LogSource.file(url)
        try "first".write(to: url, atomically: true, encoding: .utf8)
        #expect(try await source.load() == "first")

        try "first\nsecond".write(to: url, atomically: true, encoding: .utf8)
        #expect(try await source.load() == "first\nsecond")
    }
}
