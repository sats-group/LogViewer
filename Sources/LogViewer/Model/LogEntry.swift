import SwiftUI

/// One parsed log entry: a header line plus any continuation lines that follow it.
public nonisolated struct LogEntry: Identifiable, Sendable {
    /// 1-based line number of the entry's header line in the source text; unique per entry.
    public let lineNumber: Int
    /// The original, unparsed text of the entry, including continuation lines. Used for copying and sharing.
    public let rawLine: String
    public let date: Date
    /// Whether the source timestamp had fractional seconds. When it didn't, times are shown without
    /// milliseconds, since they would always read `.000`.
    public let hasFractionalSeconds: Bool
    public let level: LogLevel
    public let category: String
    public let message: String
    /// Identifier tying related entries together (e.g. a network request), if the header line has one.
    public let traceID: String?
    /// Set when the entry matched a ``SpecialEntryRule``; such entries render as a divider.
    public let specialEntryStyle: SpecialEntryStyle?

    public init(
        lineNumber: Int,
        rawLine: String,
        date: Date,
        hasFractionalSeconds: Bool = true,
        level: LogLevel,
        category: String,
        message: String,
        traceID: String? = nil,
        specialEntryStyle: SpecialEntryStyle? = nil,
    ) {
        self.lineNumber = lineNumber
        self.rawLine = rawLine
        self.date = date
        self.hasFractionalSeconds = hasFractionalSeconds
        self.level = level
        self.category = category
        self.message = message
        self.traceID = traceID
        self.specialEntryStyle = specialEntryStyle
    }

    public var id: Int {
        lineNumber
    }

    /// A copy of this entry with a different special-entry style.
    func withSpecialEntryStyle(_ style: SpecialEntryStyle?) -> LogEntry {
        LogEntry(
            lineNumber: lineNumber,
            rawLine: rawLine,
            date: date,
            hasFractionalSeconds: hasFractionalSeconds,
            level: level,
            category: category,
            message: message,
            traceID: traceID,
            specialEntryStyle: style,
        )
    }
}

public nonisolated enum LogLevel: CaseIterable, Identifiable, Hashable, Sendable {
    case debug
    case info
    case warning
    case error

    public var id: String {
        name
    }

    public var name: String {
        switch self {
        case .debug: "Debug"
        case .info: "Info"
        case .warning: "Warning"
        case .error: "Error"
        }
    }

    public var color: Color {
        switch self {
        case .debug: .gray
        case .info: .blue
        case .warning: .orange
        case .error: .red
        }
    }

    public var systemImage: String {
        switch self {
        case .debug: "ladybug"
        case .info: "info.circle"
        case .warning: "exclamationmark.triangle"
        case .error: "xmark.octagon"
        }
    }

    /// Higher is more severe; follows `allCases` order.
    public var severity: Int {
        switch self {
        case .debug: 0
        case .info: 1
        case .warning: 2
        case .error: 3
        }
    }

    /// All levels at or above the given severity.
    public static func atLeast(_ minimum: LogLevel) -> Set<LogLevel> {
        Set(allCases.filter { $0.severity >= minimum.severity })
    }
}

/// How an entry matched by a ``SpecialEntryRule`` is drawn.
public nonisolated struct SpecialEntryStyle: Sendable {
    public let backgroundColor: Color
    public let foregroundColor: Color
    public let systemImage: String

    public init(backgroundColor: Color, foregroundColor: Color, systemImage: String = "star") {
        self.backgroundColor = backgroundColor
        self.foregroundColor = foregroundColor
        self.systemImage = systemImage
    }
}
