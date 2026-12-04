# LogViewer

A SwiftUI screen for browsing app logs: search messages, filter by level, category, date range
and trace ID, highlight important entries with regex rules, and copy or share lines.

Requires iOS / macOS 26 and Swift 6.2+.

## Installation

Add the package with Swift Package Manager:

```swift
dependencies: [
    .package(url: "https://github.com/sats-group/LogViewer.git", branch: "main"),
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "LogViewer", package: "LogViewer"),
    ]),
]
```

In Xcode: File → Add Package Dependencies…, then paste the repository URL.

## Usage

```swift
import LogViewer

NavigationStack {
    LogViewerView(source: .file(logFileURL))
}
```

Sources:

- `.file(URL)` reads a UTF-8 file, again on each "Reload Logs".
- `.text(String)` uses text already in memory.
- `.custom { try await … }` loads from anywhere else. Pass `delete:` to let users delete the original logs.

Sources that can delete (`.file` and `.custom` with `delete:`) add "Delete Original Logs…" to the More menu,
behind a confirmation. `.file` empties the file rather than removing it, so an open logger keeps working.

"Import Log File…" in the More menu shows the logs from a file the user picks instead of the source's.
The original logs aren't changed; "Show Original Logs" switches back.

## Configuration

```swift
LogViewerView(
    source: .file(url),
    configuration: LogViewerConfiguration(
        title: "Network Logs",
        defaultSpecialRules: [.appLaunch],
        settingsKeyPrefix: "NetworkLogs."   // nil = don't save filter choices
    )
)
```

## Log format

`DefaultLogParser` reads entries that start with a line like:

```
[2026-10-20 09:45:54.123][👨‍💻DEBUG] {Category} Message with an optional [91B120B0] trace ID
```

An entry runs until the next such line, so multi-line messages (pretty-printed payloads, error
details) stay together.

Lines that can't be read are left out of the list instead of failing the whole load. These are
lines that start like an entry but have a bad timestamp, an unknown level or no category, the lines
that follow them, and lines before the first entry. When there are any, a small notice above the
filters says how many. Tapping it (or More → "Invalid Lines…") lists each line with its line number
and reason, and exports them as a text file for debugging.

For another format, implement `LogParser` (`func parse(_ text: String) throws -> [LogEntry]`).
To report skipped lines too, also implement `parseWithInvalidLines(_:)`, which returns a
`LogParseResult` with the entries and `InvalidLogLine`s.

## Special entry rules

A `SpecialEntryRule` marks entries whose message matches a regular expression, and draws them as
dividers (e.g. app launches). Users manage rules from the More menu → "Special Entry Rules…":
add, edit, enable, reorder and delete them. Rules are saved in `UserDefaults`.

`LogViewerConfiguration.defaultSpecialRules` is the starting list (`[.appLaunch]` by default), used
until the user changes it. Deleted defaults can be brought back with "Restore Default Rules".

## Saved searches

The bookmark button in the filter bar saves the current filters under a name: search text, categories,
levels, trace ID and date range. Picking a saved search applies its filters again. While one is
applied, the button shows its name, and "Edited" once the filters change, with an "Update" item to
save the changes. "Manage Saved Searches…" lets users rename, update, reorder and delete them.

Categories are stored as "only these" or "hide these", whichever is shorter, so a search like "only
Networking" keeps hiding categories that only appear in later logs. Saved searches are kept in
`UserDefaults` under `settingsKeyPrefix`, like the other settings.

## Demo app

[`Demo/SampleProject.xcodeproj`](Demo) is a small app that shows `LogViewerView` with
`Demo/SampleProject/Development/SampleLogs.log`. It uses the package from this repository's root, so
changes to `Sources/` show up in it right away. Open it in Xcode and run the `SampleProject` scheme on an
iPhone or iPad simulator. The demo project currently targets OS 27.2, and some of its experiment
screens use iOS-only APIs, so it doesn't build for macOS yet.

## Repository layout

| Path | What it is |
| --- | --- |
| `Package.swift`, `Sources/`, `Tests/` | The `LogViewer` package. |
| `Demo/` | Demo app project, using the package from `..`. |

## Development

Run the tests:

```bash
swift test
```

Format and lint (configured by `.swiftformat` and `.swiftlint.yml`):

```bash
swiftformat . && swiftlint
```

## License

LogViewer is available under the MIT license. See [LICENSE](LICENSE) for details.
