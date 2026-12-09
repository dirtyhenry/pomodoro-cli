import ComposableArchitecture
import Foundation
import PomodoroCore

/// Appends finished pomodoros to `~/.pomodoro-cli/journal.yml`, as the CLI always did.
/// Does nothing when that file doesn't exist (or on iOS).
@DependencyClient
public struct LegacyJournalClient: Sendable {
    public var append: @Sendable (_ pomodoro: Pomodoro) async -> Void
}

extension LegacyJournalClient: DependencyKey {
    public static var liveValue: Self {
        guard let url = PomodoroLocations.legacyJournal else { return Self(append: { _ in }) }
        return Self(append: { pomodoro in
            guard let handle = try? FileHandle(forWritingTo: url) else { return }
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(LegacyJournal.entry(for: pomodoro).utf8))
        })
    }

    public static let testValue = Self()
    public static let previewValue = Self(append: { _ in })
}

public extension DependencyValues {
    var legacyJournal: LegacyJournalClient {
        get { self[LegacyJournalClient.self] }
        set { self[LegacyJournalClient.self] = newValue }
    }
}
