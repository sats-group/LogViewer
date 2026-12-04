import SwiftUI
#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

extension Color {
    /// A stable colour for a category name, so the same category always gets the same tint.
    static func category(_ name: String) -> Color {
        let palette: [Color] = [.blue, .green, .orange, .pink, .purple, .teal, .indigo, .brown, .mint, .cyan]
        // djb2: deterministic across launches, unlike `hashValue`.
        let hash = name.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1.value) }
        return palette[Int(hash % UInt64(palette.count))]
    }
}

enum Pasteboard {
    static func copy(_ string: String) {
        #if canImport(UIKit)
            UIPasteboard.general.string = string
        #elseif canImport(AppKit)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(string, forType: .string)
        #endif
    }
}

extension FormatStyle where Self == Date.VerbatimFormatStyle {
    /// Fixed `HH:mm:ss.SSS`, or `HH:mm:ss` without milliseconds, in the current time zone. Verbatim
    /// (not locale-aware) so the decimal separator is always `.`, matching the raw log timestamps
    /// regardless of the device region.
    nonisolated static func logTime(milliseconds: Bool) -> Date.VerbatimFormatStyle {
        let time: Date.FormatString = if milliseconds {
            "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits).\(secondFraction: .fractional(3))"
        } else {
            "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)"
        }
        return Date.VerbatimFormatStyle(
            format: time,
            timeZone: .current,
            calendar: Calendar(identifier: .gregorian),
        )
    }
}

extension SearchFieldPlacement {
    /// Always-visible search field: in the navigation bar drawer on iOS, in the toolbar on macOS.
    static var logSearch: SearchFieldPlacement {
        #if os(macOS)
            .toolbar
        #else
            .navigationBarDrawer(displayMode: .always)
        #endif
    }
}

extension Set {
    mutating func toggle(_ element: Element) {
        if contains(element) {
            remove(element)
        } else {
            insert(element)
        }
    }
}

/// Shares log entries as plain text, one raw line per entry. The text is only built when the
/// share sheet actually requests it, not on every view update.
nonisolated struct LogExport: Transferable {
    let entries: [LogEntry]

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { export in
            export.entries.map(\.rawLine).joined(separator: "\n")
        }
    }
}
