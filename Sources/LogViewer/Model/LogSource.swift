import Foundation

/// Where the viewer gets its log text from. It is read on first appearance and again on "Reload Logs".
///
/// A source can also delete the original logs. When it can, the More menu offers "Delete Original Logs".
public nonisolated struct LogSource: Sendable {
    private let loader: @Sendable () async throws -> String
    private let deleter: (@Sendable () async throws -> Void)?

    private init(
        loader: @escaping @Sendable () async throws -> String,
        deleter: (@Sendable () async throws -> Void)? = nil,
    ) {
        self.loader = loader
        self.deleter = deleter
    }

    /// Reads logs from an arbitrary async source (a server, a database, a log collector, …).
    /// Pass `delete` to let the user delete the original logs from the viewer.
    public static func custom(
        _ load: @escaping @Sendable () async throws -> String,
        delete: (@Sendable () async throws -> Void)? = nil,
    ) -> LogSource {
        LogSource(loader: load, deleter: delete)
    }

    /// Reads a UTF-8 text file. The file is re-read on reload, so it picks up appended lines.
    ///
    /// Deleting empties the file instead of removing it, so a logger that still has it open keeps writing to it.
    public static func file(_ url: URL) -> LogSource {
        LogSource(
            loader: { try String(contentsOf: url, encoding: .utf8) },
            deleter: {
                guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.truncate(atOffset: 0)
            },
        )
    }

    /// Uses fixed text, e.g. logs already held in memory. The text can't be deleted.
    public static func text(_ text: String) -> LogSource {
        LogSource { text }
    }

    /// Whether ``delete()`` can remove the original logs.
    var canDelete: Bool {
        deleter != nil
    }

    func load() async throws -> String {
        try await loader()
    }

    func delete() async throws {
        try await deleter?()
    }
}
