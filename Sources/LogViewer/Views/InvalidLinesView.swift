import SwiftUI
import UniformTypeIdentifiers

/// A small capsule shown above the filters when the parser discarded lines. Tapping it opens the
/// list of invalid lines; the close button hides it until the next load.
struct InvalidLinesNotice: View {
    let count: Int
    let onShow: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onShow) {
                Label {
                    Text("^[\(count) line](inflect: true) couldn’t be read")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                .font(.footnote)
            }
            .buttonStyle(.plain)
            .help("Show the lines that were skipped")

            Button(action: onDismiss) {
                Label("Dismiss", systemImage: "xmark")
                    .labelStyle(.iconOnly)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(4)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .help("Hide until the logs are reloaded")
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .glassEffect(in: .capsule)
    }
}

/// Lists the lines the parser discarded, with why each one was skipped, and exports them for debugging.
struct InvalidLinesView: View {
    let lines: [InvalidLogLine]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                ForEach(lines) { line in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Line \(line.lineNumber) · \(line.reason.description)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(line.text)
                            .font(.footnote.monospaced())
                        #if os(macOS)
                            .textSelection(.enabled)
                        #endif
                    }
                    .padding(.vertical, 2)
                    .contextMenu {
                        Button("Copy Line", systemImage: "doc.on.doc") {
                            Pasteboard.copy(line.text)
                        }
                    }
                }
            } footer: {
                Text("""
                These lines aren’t shown in the log list. A line is skipped when it starts like an entry \
                but its timestamp, level or category can’t be read, when it follows such a line, or when it \
                comes before the first entry.
                """)
            }
        }
        .navigationTitle("Invalid Lines")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
            ToolbarItem {
                ShareLink(
                    item: InvalidLinesExport(lines: lines),
                    preview: SharePreview("Invalid Log Lines (\(lines.count))"),
                ) {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
                .help("Export the invalid lines as a text file")
            }
            ToolbarItem {
                Button("Copy All", systemImage: "doc.on.doc") {
                    Pasteboard.copy(InvalidLinesExport(lines: lines).text)
                }
                .help("Copy all invalid lines with their line numbers")
            }
        }
    }
}

/// Exports invalid lines as a text file: each line's number and reason, followed by the line as it was.
nonisolated struct InvalidLinesExport: Transferable {
    let lines: [InvalidLogLine]

    var text: String {
        let header = "Invalid log lines (\(lines.count))"
        let blocks = lines.map { "Line \($0.lineNumber) · \($0.reason.description)\n\($0.text)" }
        return ([header] + blocks).joined(separator: "\n\n") + "\n"
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { export in
            Data(export.text.utf8)
        }
        .suggestedFileName("Invalid Log Lines.txt")
    }
}

#Preview("Notice") {
    InvalidLinesNotice(count: 3, onShow: {}, onDismiss: {})
        .padding()
}

#Preview("List") {
    NavigationStack {
        InvalidLinesView(lines: [
            InvalidLogLine(lineNumber: 1, text: "  rest of a truncated entry", reason: .beforeFirstEntry),
            InvalidLogLine(
                lineNumber: 7,
                text: "[2026-13-20 09:45:54][ℹ️INFO] {Cat} month 13",
                reason: .invalidTimestamp,
            ),
            InvalidLogLine(lineNumber: 9, text: "[2026-10-20 09:45:54][TRACE] {Cat} trace", reason: .unknownLevel),
        ])
    }
}
