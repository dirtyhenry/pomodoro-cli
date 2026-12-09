import ComposableArchitecture
import Foundation
import PomodoroCore

/// Reads and writes the pomodoro history.
@DependencyClient
public struct PomodoroRepository: Sendable {
    public var load: @Sendable () async throws -> [Pomodoro]
    public var upsert: @Sendable (_ pomodoro: Pomodoro) async throws -> Void
    public var delete: @Sendable (_ ids: Set<Pomodoro.ID>) async throws -> Void
}

extension PomodoroRepository: DependencyKey {
    public static var liveValue: Self {
        .file(PomodoroFileStore(url: PomodoroLocations.store), legacyJournal: PomodoroLocations.legacyJournal)
    }

    public static func file(_ store: PomodoroFileStore, legacyJournal: URL?) -> Self {
        let lock = LockIsolated(())
        // Every operation imports the legacy journal first if the store doesn't exist yet, so the first
        // pomodoro recorded doesn't create an empty store that hides the old history.
        return Self(
            load: { try lock.withValue { _ in try store.loadImportingLegacyJournal(at: legacyJournal) } },
            upsert: { pomodoro in
                try lock.withValue { _ in
                    _ = try store.loadImportingLegacyJournal(at: legacyJournal)
                    try store.upsert(pomodoro)
                }
            },
            delete: { ids in
                try lock.withValue { _ in
                    _ = try store.loadImportingLegacyJournal(at: legacyJournal)
                    try store.delete(ids: ids)
                }
            }
        )
    }

    /// Keeps everything in memory, seeded with `pomodoros`.
    public static func inMemory(_ pomodoros: [Pomodoro] = []) -> Self {
        let storage = LockIsolated(pomodoros)
        return Self(
            load: { storage.value },
            upsert: { pomodoro in
                storage.withValue { all in
                    if let index = all.firstIndex(where: { $0.id == pomodoro.id }) {
                        all[index] = pomodoro
                    } else {
                        all.append(pomodoro)
                    }
                }
            },
            delete: { ids in storage.withValue { $0.removeAll { ids.contains($0.id) } } }
        )
    }

    public static let testValue = Self()

    public static var previewValue: Self { .inMemory(.samples(now: Date())) }
}

public extension DependencyValues {
    var pomodoroRepository: PomodoroRepository {
        get { self[PomodoroRepository.self] }
        set { self[PomodoroRepository.self] = newValue }
    }
}

public extension [Pomodoro] {
    /// Example history ending at `now`, for previews and screenshots.
    static func samples(now: Date, calendar: Calendar = .current) -> [Pomodoro] {
        let tasks: [(String, String)] = [
            ("Refactor timer engine", "Code"), ("Blog post: syncing with CloudKit", "Writing"),
            ("Inbox and invoices", "Admin"), ("Review pull requests", "Code"),
            ("Read: Shape Up, chapter 4", "Reading"), ("Fix calendar layout bug", "Code"),
            ("Weekly planning", "Admin"), ("Blog post outline", "Writing")
        ]
        let perDay = [5, 10, 8, 2, 0, 5, 10, 8, 6, 7, 3, 9]
        var result: [Pomodoro] = []
        let today = calendar.startOfDay(for: now)
        for (offset, count) in perDay.enumerated() {
            let day = calendar.date(byAdding: .day, value: -offset, to: today)!
            for index in 0 ..< count {
                let start = day.addingTimeInterval(9.5 * 3600 + Double(index) * 35 * 60)
                guard start.addingTimeInterval(1500) < now else { continue }
                let (task, tag) = tasks[(index + offset) % tasks.count]
                let interrupted = (index + offset) % 7 == 3
                result.append(Pomodoro(
                    id: UUID(),
                    startDate: start,
                    duration: interrupted ? 1032 : 1500,
                    task: task,
                    tag: tag,
                    isCompleted: !interrupted
                ))
            }
        }
        return result
    }
}
