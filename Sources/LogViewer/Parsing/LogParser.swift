import Foundation

/// Turns raw log text into entries. Implement this to support a different log format.
///
/// Parsing runs off the main actor, so implementations must be `Sendable` and non-isolated.
public nonisolated protocol LogParser: Sendable {
    func parse(_ text: String) throws -> [LogEntry]
}

public nonisolated enum LogParserError: Error, Equatable, CustomStringConvertible {
    /// The text has content but no line in the expected format. `line` is the 1-based number of
    /// the first non-empty line.
    case invalidLine(Int)

    public var description: String {
        switch self {
        case let .invalidLine(line):
            "Line \(line) isn't in the expected log format."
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
/// - Lines before the first header are skipped. Text with content but no header at all throws
///   ``LogParserError/invalidLine(_:)``.
public nonisolated struct DefaultLogParser: LogParser {
    public var timeZone: TimeZone

    public init(timeZone: TimeZone = .current) {
        self.timeZone = timeZone
    }

    public func parse(_ text: String) throws -> [LogEntry] {
        let expression = try NSRegularExpression(pattern: #"^\s*\[([^\]]+)\]\[([^\]]+)\]\s+\{([^}]+)\} ?(.*)$"#)
        let traceExpression = try NSRegularExpression(pattern: #"\[([0-9A-Fa-f]{8})\]"#)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.isLenient = false

        var entries: [LogEntry] = []
        var current: PendingEntry?
        var firstNonEmptyLine: Int?

        // Splitting on `Character.isNewline` treats "\r\n" as a single line break.
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, line) in lines.enumerated() {
            let lineNumber = index + 1
            let line = String(line)
            let isBlank = line.trimmingCharacters(in: .whitespaces).isEmpty
            if !isBlank, firstNonEmptyLine == nil {
                firstNonEmptyLine = lineNumber
            }

            if let header = parseHeader(line, expression: expression, formatter: formatter) {
                if let current {
                    entries.append(current.entry(traceExpression: traceExpression))
                }
                current = PendingEntry(lineNumber: lineNumber, header: header, lines: [line])
            } else {
                // Continuation of the current entry; lines before the first header are skipped.
                current?.lines.append(line)
            }
        }
        if let current {
            entries.append(current.entry(traceExpression: traceExpression))
        }

        if entries.isEmpty, let firstNonEmptyLine {
            throw LogParserError.invalidLine(firstNonEmptyLine)
        }
        return entries
    }

    /// The fields of a line that starts an entry, or `nil` if the line doesn't start one.
    private func parseHeader(
        _ line: String,
        expression: NSRegularExpression,
        formatter: DateFormatter,
    ) -> Header? {
        let range = NSRange(line.startIndex ..< line.endIndex, in: line)
        guard let match = expression.firstMatch(in: line, range: range) else {
            return nil
        }

        let fields = (1 ... 4).compactMap { field in
            Range(match.range(at: field), in: line).map { String(line[$0]) }
        }
        guard fields.count == 4,
              let date = parseTimestamp(fields[0], formatter: formatter),
              let level = parseLevel(fields[1])
        else {
            return nil
        }
        return Header(date: date, level: level, category: fields[2], message: fields[3])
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
    private func parseTimestamp(_ text: String, formatter: DateFormatter) -> Date? {
        let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let wholeSeconds = String(parts[0])

        guard let date = formatter.date(from: wholeSeconds),
              formatter.string(from: date) == wholeSeconds
        else {
            return nil
        }

        guard parts.count == 2 else {
            return date
        }

        let digits = parts[1]
        guard (1 ... 9).contains(digits.count),
              digits.allSatisfy(\.isASCII),
              digits.allSatisfy(\.isNumber),
              let fraction = Double("0.\(digits)")
        else {
            return nil
        }
        return date.addingTimeInterval(fraction)
    }
}

private nonisolated struct Header {
    let date: Date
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
            level: header.level,
            category: header.category,
            message: message,
            traceID: traceID,
        )
    }
}
