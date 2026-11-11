import Foundation

/// Turns raw log text into entries. Implement this to support a different log format.
///
/// Parsing runs off the main actor, so implementations must be `Sendable` and non-isolated.
public nonisolated protocol LogParser: Sendable {
    func parse(_ text: String) throws -> [LogEntry]
}

public nonisolated enum LogParserError: Error, Equatable, CustomStringConvertible {
    /// A non-empty line didn't match the expected format. `line` is 1-based.
    case invalidLine(Int)

    public var description: String {
        switch self {
        case let .invalidLine(line):
            "Line \(line) isn't in the expected log format."
        }
    }
}

/// Parses lines in the format:
///
///     [2026-10-20 09:45:54.123][👨‍💻DEBUG] {Category} Message with an optional [91B120B0] trace ID
///
/// - The timestamp may have 1–9 fractional digits and is read in `timeZone`.
/// - The level is the suffix of the second bracket: `DEBUG`, `INFO`, `WARNING`/`WARN` or `ERROR`;
///   anything before it (such as an emoji) is ignored.
/// - The first 8-hex-digit bracket in the message (e.g. `[91B120B0]`) becomes the trace ID.
/// - Empty lines are skipped; any other line that doesn't match throws ``LogParserError/invalidLine(_:)``.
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

        return try text.components(separatedBy: .newlines).enumerated().compactMap { index, line in
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty else {
                return nil
            }
            let lineNumber = index + 1

            let range = NSRange(line.startIndex ..< line.endIndex, in: line)
            guard let match = expression.firstMatch(in: line, range: range) else {
                throw LogParserError.invalidLine(lineNumber)
            }

            let fields = (1 ... 4).compactMap { field in
                Range(match.range(at: field), in: line).map { String(line[$0]) }
            }
            guard fields.count == 4,
                  let date = parseTimestamp(fields[0], formatter: formatter),
                  let level = parseLevel(fields[1])
            else {
                throw LogParserError.invalidLine(lineNumber)
            }

            let message = fields[3]
            let messageRange = NSRange(message.startIndex ..< message.endIndex, in: message)
            let traceID = traceExpression.firstMatch(in: message, range: messageRange).flatMap { match in
                Range(match.range(at: 1), in: message).map { String(message[$0]) }
            }

            return LogEntry(
                lineNumber: lineNumber,
                rawLine: line,
                date: date,
                level: level,
                category: fields[2],
                message: message,
                traceID: traceID,
            )
        }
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
