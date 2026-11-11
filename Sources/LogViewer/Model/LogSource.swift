import Foundation

/// Where the viewer gets its log text from. It is read on first appearance and again on "Reload Logs".
public nonisolated struct LogSource: Sendable {
    private let loader: @Sendable () async throws -> String

    /// Reads logs from an arbitrary async source (a server, a database, a log collector, …).
    public static func custom(_ load: @escaping @Sendable () async throws -> String) -> LogSource {
        LogSource(loader: load)
    }

    /// Reads a UTF-8 text file. The file is re-read on reload, so it picks up appended lines.
    public static func file(_ url: URL) -> LogSource {
        LogSource { try String(contentsOf: url, encoding: .utf8) }
    }

    /// Uses fixed text, e.g. logs already held in memory.
    public static func text(_ text: String) -> LogSource {
        LogSource { text }
    }

    func load() async throws -> String {
        try await loader()
    }
}
