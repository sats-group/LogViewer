# Changelog

All notable changes to LogViewer are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.0.3] - 2026-12-04

### Added

- "Import Log File…" in the More menu shows the logs from a file the user picks instead of the
  source's. The subtitle shows the file's name, "Reload Logs" keeps showing it, and
  "Show Original Logs" switches back. The original logs aren't changed.
- "Delete Original Logs…" in the More menu deletes the logs at their source, after a confirmation.
  It appears only for sources that can delete, and not while an imported file is shown.
- `LogSource.custom(_:delete:)` takes an optional delete action. `.file` sources can delete: they
  empty the file instead of removing it, so a logger that still has it open keeps working.

### Fixed

- The package builds for macOS again. The search field sits in the toolbar on macOS and stays in the
  navigation bar drawer on iOS.

## [0.0.2] - 2026-12-04

### Added

- Saved searches: name the current filters, apply them again later, and update them when they
  change. A bookmark chip in the filter bar shows the active search (marked "Edited" when the
  filters differ) and opens a sheet to rename, reorder or delete searches. Searches are saved in
  `UserDefaults`.
- Multi-line log entries: an entry runs from its header line to the next one, so pretty-printed
  payloads and error details become part of its message.
- Invalid lines: lines the parser can't read are collected with their line number and reason
  instead of failing the load. A notice above the filters opens an Invalid Lines sheet to inspect,
  copy or export them; it's also reachable from the More menu and the empty state.
- `LogParser.parseWithInvalidLines(_:)` and `LogParseResult`. Custom parsers keep working through
  the default implementation.
- `LogEntry.hasFractionalSeconds`.
- MIT license.

### Changed

- Times show as `HH:mm:ss` when the log timestamp has no fractional seconds, instead of always
  ending in `.000`.
- The search field always shows in the navigation bar drawer, so it stays in the same place when
  the viewer is inside a tab.
- Text with no log entries now loads without an error, with every line reported as invalid.

### Removed

- `LogParserError`.

### Fixed

- Category, level and date range buttons no longer look selected when nothing is filtered.

## [0.0.1] - 2026-12-02

First release.

### Added

- `LogViewerView`: a SwiftUI screen for browsing logs, grouped by day.
- Search messages, and filter by level, category, date range and trace ID. Category and level
  choices are saved between launches.
- Special entry rules: regex rules that draw matching entries as dividers (app launches by
  default), managed from the More menu.
- Sort order, "Jump to Latest", sharing all or only the visible logs, and clearing the viewer.
- Context menu on entries to filter by them or copy the line, message or trace ID.
- Log sources: `.file(URL)`, `.text(String)` and `.custom { … }`.
- `DefaultLogParser` for `[date][level] {category} message` lines, and the `LogParser` protocol for
  other formats.
- `LogViewerConfiguration` for the title, parser, saved-settings keys and default rules.
- Demo app in `Demo/`.

[0.0.3]: https://github.com/sats-group/LogViewer/compare/0.0.2...0.0.3
[0.0.2]: https://github.com/sats-group/LogViewer/compare/0.0.1...0.0.2
[0.0.1]: https://github.com/sats-group/LogViewer/releases/tag/0.0.1
