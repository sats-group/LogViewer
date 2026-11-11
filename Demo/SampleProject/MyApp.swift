import LogViewer
import SwiftUI

@main struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                LogViewerView(
                    source: .file(sampleLogsURL),
                    // Keep the filter keys this demo app used before the package existed.
                    configuration: LogViewerConfiguration(settingsKeyPrefix: ""),
                )
            }
        }
    }

    private var sampleLogsURL: URL {
        Bundle.main.url(forResource: "SampleLogs", withExtension: "log")
            ?? Bundle.main.url(forResource: "SampleLogs", withExtension: "log", subdirectory: "Development")
            ?? URL(filePath: "/dev/null")
    }
}
