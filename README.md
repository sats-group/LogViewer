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
- `.custom { try await … }` loads from anywhere else.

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

`DefaultLogParser` reads lines like:

```
[2026-10-20 09:45:54.123][👨‍💻DEBUG] {Category} Message with an optional [91B120B0] trace ID
```

For another format, implement `LogParser` (`func parse(_ text: String) throws -> [LogEntry]`).

## Special entry rules

A `SpecialEntryRule` marks entries whose message matches a regular expression, and draws them as
dividers (e.g. app launches). Users manage rules from the More menu → "Special Entry Rules…":
add, edit, enable, reorder and delete them. Rules are saved in `UserDefaults`.

`LogViewerConfiguration.defaultSpecialRules` is the starting list (`[.appLaunch]` by default), used
until the user changes it. Deleted defaults can be brought back with "Restore Default Rules".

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
