import SwiftUI

struct LogEntryRow: View {
    let entry: LogEntry
    let searchText: String
    let isTraceFilterActive: Bool
    let onSelectTrace: (String) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: entry.level.systemImage)
                .font(.subheadline)
                .foregroundStyle(entry.level.color)
                .frame(width: 18)
                .accessibilityLabel("Log level: \(entry.level.name)")
                .help(entry.level.name)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    CategoryBadge(name: entry.category)

                    if let traceID = entry.traceID {
                        TraceIDChip(traceID: traceID, isActive: isTraceFilterActive) {
                            onSelectTrace(traceID)
                        }
                    }

                    Spacer(minLength: 8)

                    Text(entry.date, format: .logTime(milliseconds: entry.hasFractionalSeconds))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Text(highlighted(entry.message, matching: searchText))
                    .font(.footnote.monospaced())
                #if os(macOS)
                    .textSelection(.enabled)
                #endif
            }
        }
        .padding(.vertical, 2)
        .listRowBackground(rowBackground)
    }

    /// A level-coloured strip on the leading edge, plus a faint tint for warnings and errors.
    private var rowBackground: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(entry.level.color)
                .frame(width: 3)

            switch entry.level {
            case .warning, .error:
                entry.level.color.opacity(0.08)
            case .debug, .info:
                Color.clear
            }
        }
    }

    private func highlighted(_ text: String, matching query: String) -> AttributedString {
        var attributed = AttributedString(text)
        guard !query.isEmpty else { return attributed }

        var searchStart = text.startIndex
        while let range = text.range(
            of: query,
            options: [.caseInsensitive],
            range: searchStart ..< text.endIndex,
            locale: .current,
        ) {
            if let attributedRange = Range(range, in: attributed) {
                attributed[attributedRange].backgroundColor = .yellow.opacity(0.4)
                attributed[attributedRange].inlinePresentationIntent = .stronglyEmphasized
            }
            searchStart = range.upperBound
        }
        return attributed
    }
}

struct CategoryBadge: View {
    let name: String

    var body: some View {
        let color = Color.category(name)
        Text(name)
            .font(.caption2.bold())
            .lineLimit(1)
            .padding(.vertical, 2)
            .padding(.horizontal, 6)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: .capsule)
    }
}

struct TraceIDChip: View {
    let traceID: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: "link")
                Text(traceID)
            }
            .font(.caption2.monospaced())
            .lineLimit(1)
            .padding(.vertical, 2)
            .padding(.horizontal, 6)
            .foregroundStyle(isActive ? Color.white : Color.secondary)
            .background(isActive ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.fill.tertiary), in: .capsule)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(isActive ? "Stop filtering by trace \(traceID)" : "Show all entries for trace \(traceID)")
        .help(isActive ? "Stop filtering by this trace" : "Show all entries for this trace")
    }
}

/// Full-width marker for special entries such as app launches, separating sessions in the list.
struct SpecialEntryDivider: View {
    let entry: LogEntry
    let style: SpecialEntryStyle

    var body: some View {
        HStack(spacing: 8) {
            line

            Label {
                Text("\(Text(displayMessage)) · \(Text(entry.date, format: .dateTime.hour().minute().second()))")
            } icon: {
                Image(systemName: style.systemImage)
            }
            .font(.caption.bold())
            .lineLimit(1)
            .padding(.vertical, 4)
            .padding(.horizontal, 10)
            .foregroundStyle(style.foregroundColor)
            .background(style.backgroundColor, in: .capsule)
            // Without this the two flexible lines take equal space and truncate the label.
            .layoutPriority(1)

            line
        }
        .padding(.vertical, 4)
        .listRowSeparator(.hidden)
    }

    private var line: some View {
        Rectangle()
            .fill(style.backgroundColor.opacity(0.5))
            .frame(height: 1)
    }

    private var displayMessage: String {
        entry.message.trimmingPrefix("== ").description
    }
}
