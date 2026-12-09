import Foundation

/// Stores pomodoros as a JSON file. Every write re-reads the file first, so the CLI and the
/// Mac app can both write to the same history without overwriting each other.
public struct PomodoroFileStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() throws -> [Pomodoro] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        guard !data.isEmpty else { return [] }
        return try Self.decoder.decode([Pomodoro].self, from: data)
    }

    public func save(_ pomodoros: [Pomodoro]) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let sorted = pomodoros.sorted { $0.startDate < $1.startDate }
        try Self.encoder.encode(sorted).write(to: url, options: .atomic)
    }

    /// Inserts the pomodoro, or replaces the one with the same id.
    public func upsert(_ pomodoro: Pomodoro) throws {
        var all = try load()
        if let index = all.firstIndex(where: { $0.id == pomodoro.id }) {
            all[index] = pomodoro
        } else {
            all.append(pomodoro)
        }
        try save(all)
    }

    public func delete(ids: Set<UUID>) throws {
        try save(load().filter { !ids.contains($0.id) })
    }

    /// Loads the store; when it doesn't exist yet, imports `legacyJournal` into it first.
    public func loadImportingLegacyJournal(at legacyJournal: URL?) throws -> [Pomodoro] {
        if !FileManager.default.fileExists(atPath: url.path),
           let legacyJournal,
           let text = try? String(contentsOf: legacyJournal, encoding: .utf8) {
            let imported = LegacyJournal.parse(text)
            if !imported.isEmpty { try save(imported) }
        }
        return try load()
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

/// Where things live on disk.
public enum PomodoroLocations {
    /// `~/.pomodoro-cli` on macOS (shared by the CLI and the Mac app); the app's Application Support elsewhere.
    /// `POMODORO_CLI_HOME` overrides it, for trying things out without touching your history or hooks.
    public static var directory: URL {
        if let override = ProcessInfo.processInfo.environment["POMODORO_CLI_HOME"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        #if os(macOS)
            return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".pomodoro-cli")
        #else
            return URL.applicationSupportDirectory
        #endif
    }

    public static var store: URL { directory.appendingPathComponent("pomodoros.json") }

    /// The CLI's legacy journal. Only exists on macOS.
    public static var legacyJournal: URL? {
        #if os(macOS)
            directory.appendingPathComponent(LegacyJournal.fileName)
        #else
            nil
        #endif
    }
}
