import Foundation

/// Turns raw log text into entries. Implement this to support a different log format.
///
/// Parsing runs off the main actor, so implementations must be `Sendable` and non-isolated.
public nonisolated protocol LogParser: Sendable {
    func parse(_ text: String) throws -> [LogEntry]

    /// Parses the text and also returns the lines that couldn't be read, so the viewer can report them.
    /// The default implementation calls ``parse(_:)`` and reports no invalid lines.
    func parseWithInvalidLines(_ text: String) throws -> LogParseResult
}

public nonisolated extension LogParser {
    func parseWithInvalidLines(_ text: String) throws -> LogParseResult {
        try LogParseResult(entries: parse(text), invalidLines: [])
    }
}

/// The entries read from a log, plus the lines that were discarded because they couldn't be read.
public nonisolated struct LogParseResult: Sendable {
    public var entries: [LogEntry]
    public var invalidLines: [InvalidLogLine]

    public init(entries: [LogEntry], invalidLines: [InvalidLogLine]) {
        self.entries = entries
        self.invalidLines = invalidLines
    }
}

/// A line the parser discarded, kept so it can be inspected and exported.
public nonisolated struct InvalidLogLine: Identifiable, Hashable, Sendable {
    /// 1-based line number in the source text.
    public let lineNumber: Int
    /// The line exactly as it appeared in the source.
    public let text: String
    public let reason: Reason

    public init(lineNumber: Int, text: String, reason: Reason) {
        self.lineNumber = lineNumber
        self.text = text
        self.reason = reason
    }

    public var id: Int {
        lineNumber
    }

    public enum Reason: Hashable, Sendable, CustomStringConvertible {
        /// The line comes before the first entry, so there's no entry it could belong to.
        case beforeFirstEntry
        /// The line starts like an entry, but the first bracket isn't a valid timestamp.
        case invalidTimestamp
        /// The line starts like an entry, but the second bracket isn't a known level.
        case unknownLevel
        /// The line starts like an entry, but has no `{Category}` after the brackets.
        case missingCategory
        /// The line follows an invalid header line, so it belongs to an entry that couldn't be read.
        case partOfInvalidEntry
        /// Any other problem, for custom parsers.
        case other(String)

        public var description: String {
            switch self {
            case .beforeFirstEntry: "Before the first entry"
            case .invalidTimestamp: "Invalid timestamp"
            case .unknownLevel: "Unknown level"
            case .missingCategory: "Missing category"
            case .partOfInvalidEntry: "Part of an invalid entry"
            case let .other(reason): reason
            }
        }
    }
}

/// Parses entries that start with a header line in the format:
///
///     [2026-10-20 09:45:54.123][👨‍💻DEBUG] {Category} Message with an optional [91B120B0] trace ID
///
/// - The timestamp may have 1–9 fractional digits and is read in `timeZone`.
/// - The level is the suffix of the second bracket: `DEBUG`, `INFO`, `WARNING`/`WARN` or `ERROR`;
///   anything before it (such as an emoji) is ignored.
/// - The first 8-hex-digit bracket in the header's message (e.g. `[91B120B0]`) becomes the trace ID.
/// - An entry runs until the next header line: the lines in between (e.g. a pretty-printed payload or
///   an error's user info) are added to its message, and blank lines at the end of an entry are dropped.
/// - Invalid lines are discarded and reported by ``parseWithInvalidLines(_:)``: lines that start like
///   a header (`[…][…]`) but have a bad timestamp, an unknown level or no category, the lines that
///   follow such a line up to the next valid header, and non-empty lines before the first header.
public nonisolated struct DefaultLogParser: LogParser {
    public var timeZone: TimeZone

    public init(timeZone: TimeZone = .current) {
        self.timeZone = timeZone
    }

    public func parse(_ text: String) throws -> [LogEntry] {
        try parseWithInvalidLines(text).entries
    }

    public func parseWithInvalidLines(_ text: String) throws -> LogParseResult {
        let expressions = try Expressions()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.isLenient = false

        var entries: [LogEntry] = []
        var invalidLines: [InvalidLogLine] = []
        var current: PendingEntry?
        /// The last header-like line was invalid, so the lines after it belong to that broken entry.
        var isInInvalidEntry = false

        // Splitting on `Character.isNewline` treats "\r\n" as a single line break.
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, line) in lines.enumerated() {
            let lineNumber = index + 1
            let line = String(line)

            switch parseHeader(line, expressions: expressions, formatter: formatter) {
            case let .header(header):
                if let current {
                    entries.append(current.entry(traceExpression: expressions.trace))
                }
                current = PendingEntry(lineNumber: lineNumber, header: header, lines: [line])
                isInInvalidEntry = false
            case let .invalid(reason):
                invalidLines.append(InvalidLogLine(lineNumber: lineNumber, text: line, reason: reason))
                isInInvalidEntry = true
            case .notAHeader:
                if isInInvalidEntry {
                    if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                        invalidLines.append(
                            InvalidLogLine(lineNumber: lineNumber, text: line, reason: .partOfInvalidEntry),
                        )
                    }
                } else if current != nil {
                    current?.lines.append(line)
                } else if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                    invalidLines.append(InvalidLogLine(lineNumber: lineNumber, text: line, reason: .beforeFirstEntry))
                }
            }
        }
        if let current {
            entries.append(current.entry(traceExpression: expressions.trace))
        }

        return LogParseResult(entries: entries, invalidLines: invalidLines)
    }

    private enum HeaderParse {
        case header(Header)
        /// Looks like a header (starts with two brackets) but can't be read as one.
        case invalid(InvalidLogLine.Reason)
        /// A plain line, e.g. part of a multi-line message.
        case notAHeader
    }

    private struct Expressions {
        /// Two leading brackets: the line is meant to start an entry.
        let headerStart: NSRegularExpression
        let header: NSRegularExpression
        let trace: NSRegularExpression

        init() throws {
            self.headerStart = try NSRegularExpression(pattern: #"^\s*\[[^\]]*\]\[[^\]]*\]"#)
            self.header = try NSRegularExpression(pattern: #"^\s*\[([^\]]+)\]\[([^\]]+)\]\s+\{([^}]+)\} ?(.*)$"#)
            self.trace = try NSRegularExpression(pattern: #"\[([0-9A-Fa-f]{8})\]"#)
        }
    }

    private func parseHeader(
        _ line: String,
        expressions: Expressions,
        formatter: DateFormatter,
    ) -> HeaderParse {
        let range = NSRange(line.startIndex ..< line.endIndex, in: line)
        guard expressions.headerStart.firstMatch(in: line, range: range) != nil else {
            return .notAHeader
        }
        guard let match = expressions.header.firstMatch(in: line, range: range) else {
            return .invalid(.missingCategory)
        }

        let fields = (1 ... 4).compactMap { field in
            Range(match.range(at: field), in: line).map { String(line[$0]) }
        }
        guard fields.count == 4 else {
            return .invalid(.missingCategory)
        }
        guard let timestamp = parseTimestamp(fields[0], formatter: formatter) else {
            return .invalid(.invalidTimestamp)
        }
        guard let level = parseLevel(fields[1]) else {
            return .invalid(.unknownLevel)
        }
        return .header(Header(
            date: timestamp.date,
            hasFractionalSeconds: timestamp.hasFractionalSeconds,
            level: level,
            category: fields[2],
            message: fields[3],
        ))
    }

    private func parseLevel(_ text: String) -> LogLevel? {
        if text.hasSuffix("DEBUG") {
            return .debug
        }
        if text.hasSuffix("INFO") {
            return .info
        }
        if text.hasSuffix("WARNING") || text.hasSuffix("WARN") {
            return .warning
        }
        if text.hasSuffix("ERROR") {
            return .error
        }
        return nil
    }

    /// Parses `yyyy-MM-dd HH:mm:ss` with an optional fractional part (e.g. `.123`, up to 9 digits).
    /// The whole-second part must round-trip exactly, so malformed dates are rejected.
    private func parseTimestamp(
        _ text: String,
        formatter: DateFormatter,
    ) -> (date: Date, hasFractionalSeconds: Bool)? {
        let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let wholeSeconds = String(parts[0])

        guard let date = formatter.date(from: wholeSeconds),
              formatter.string(from: date) == wholeSeconds
        else {
            return nil
        }

        guard parts.count == 2 else {
            return (date, false)
        }

        let digits = parts[1]
        guard (1 ... 9).contains(digits.count),
              digits.allSatisfy(\.isASCII),
              digits.allSatisfy(\.isNumber),
              let fraction = Double("0.\(digits)")
        else {
            return nil
        }
        return (date.addingTimeInterval(fraction), true)
    }
}

private nonisolated struct Header {
    let date: Date
    let hasFractionalSeconds: Bool
    let level: LogLevel
    let category: String
    /// The message text on the header line itself.
    let message: String
}

/// An entry being collected: its header line plus any continuation lines seen so far.
private nonisolated struct PendingEntry {
    let lineNumber: Int
    let header: Header
    /// Raw lines of the entry, starting with the header line.
    var lines: [String]

    func entry(traceExpression: NSRegularExpression) -> LogEntry {
        var lines = lines
        while lines.count > 1, lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
            lines.removeLast()
        }
        let continuation = lines.dropFirst()
        let message = ([header.message] + continuation).joined(separator: "\n")

        // Only the header line is searched, so IDs inside a payload aren't mistaken for the trace ID.
        let headerMessage = header.message
        let range = NSRange(headerMessage.startIndex ..< headerMessage.endIndex, in: headerMessage)
        let traceID = traceExpression.firstMatch(in: headerMessage, range: range).flatMap { match in
            Range(match.range(at: 1), in: headerMessage).map { String(headerMessage[$0]) }
        }

        return LogEntry(
            lineNumber: lineNumber,
            rawLine: lines.joined(separator: "\n"),
            date: header.date,
            hasFractionalSeconds: header.hasFractionalSeconds,
            level: header.level,
            category: header.category,
            message: message,
            traceID: traceID,
        )
    }
}
