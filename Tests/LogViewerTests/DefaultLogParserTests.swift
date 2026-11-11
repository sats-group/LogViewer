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
        let parsed = try #require(entries.first).date
        #expect(abs(parsed.timeIntervalSince(date("2026-10-20 09:45:54")) - fraction) < 0.000_001)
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

    @Test(arguments: [
        "not a log line",
        "[2026-10-20 09:45:54][TRACE] {Cat} unknown level",
        "[2026-13-20 09:45:54][ℹ️INFO] {Cat} month 13",
        "[2026-10-20 09:45:54.][ℹ️INFO] {Cat} empty fraction",
        "[2026-10-20 09:45:54.12a][ℹ️INFO] {Cat} non-digit fraction",
        "[2026-10-20 09:45:54][ℹ️INFO] missing category",
    ])
    func rejectsInvalidLines(line: String) {
        let text = "[2026-10-20 09:45:54][ℹ️INFO] {Cat} valid\n" + line
        #expect(throws: LogParserError.invalidLine(2)) {
            try parser.parse(text)
        }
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
