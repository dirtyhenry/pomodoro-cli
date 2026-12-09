import Foundation
@testable import PomodoroCore
import Testing

private let epoch = Date(timeIntervalSince1970: 1_800_000_000)

private var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 2
    return calendar
}

private func uuid(_ number: Int) -> UUID {
    UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", number))!
}

struct TimeIntervalFormatterTests {
    @Test(arguments: [("0", 0.0), ("9", 9), ("100", 100), ("1500", 1500), ("0m", 0), ("1m", 60), ("25m", 1500)])
    func parses(input: String, expected: TimeInterval) {
        #expect(TimeIntervalFormatter().timeInterval(from: input) == expected)
    }

    @Test func rejectsEmpty() {
        #expect(TimeIntervalFormatter().timeInterval(from: "") == nil)
    }
}

struct DurationTextTests {
    @Test func clock() {
        #expect(DurationText.clock(1500) == "25:00")
        #expect(DurationText.clock(1121.2) == "18:42")
        #expect(DurationText.clock(3723) == "1:02:03")
        #expect(DurationText.clock(.infinity) == "∞")
    }

    @Test func elapsedAndTotal() {
        #expect(DurationText.elapsed(323) == "5m 23s")
        #expect(DurationText.elapsed(3723) == "1h 2m 3s")
        #expect(DurationText.total(7500) == "2 h 05")
        #expect(DurationText.total(2700) == "45 min")
    }
}

struct SessionTests {
    @Test func countsDownFromDates() {
        let session = Session(kind: .focus, plannedDuration: 1500, startDate: epoch)
        #expect(session.remaining(at: epoch.addingTimeInterval(378)) == 1122)
        #expect(session.fractionCompleted(at: epoch.addingTimeInterval(750)) == 0.5)
        #expect(!session.isFinished(at: epoch.addingTimeInterval(1499)))
        #expect(session.isFinished(at: epoch.addingTimeInterval(1500)))
        #expect(session.elapsed(at: epoch.addingTimeInterval(9999)) == 1500)
    }

    @Test func pausesAreNotCounted() {
        var session = Session(kind: .focus, plannedDuration: 1500, startDate: epoch)
        session.pause(at: epoch.addingTimeInterval(100))
        #expect(session.elapsed(at: epoch.addingTimeInterval(500)) == 100)
        session.resume(at: epoch.addingTimeInterval(400))
        #expect(session.elapsed(at: epoch.addingTimeInterval(500)) == 200)
        #expect(session.projectedEndDate(at: epoch.addingTimeInterval(500)) == epoch.addingTimeInterval(1800))
    }

    @Test func indefiniteNeverFinishes() {
        let session = Session(kind: .focus, plannedDuration: .infinity, startDate: epoch)
        #expect(session.isIndefinite)
        #expect(!session.isFinished(at: epoch.addingTimeInterval(100_000)))
        #expect(session.elapsed(at: epoch.addingTimeInterval(323)) == 323)
        #expect(session.projectedEndDate(at: epoch) == nil)
    }
}

struct StatisticsTests {
    let pomodoros = [
        Pomodoro(id: uuid(1), startDate: epoch, duration: 1500, task: "Refactor timer engine", tag: "Code"),
        Pomodoro(
            id: uuid(2),
            startDate: epoch.addingTimeInterval(1800),
            duration: 1032,
            task: "Inbox",
            tag: "Admin",
            isCompleted: false
        ),
        Pomodoro(
            id: uuid(3),
            startDate: epoch.addingTimeInterval(86400),
            duration: 1500,
            task: "Blog post",
            tag: "Writing",
            notes: "CloudKit sync"
        )
    ]

    @Test func groupsByDayNewestFirst() {
        let days = PomodoroStatistics.groupedByDay(pomodoros, calendar: utcCalendar)
        #expect(days.map(\.count) == [1, 2])
        #expect(days[1].pomodoros.map(\.id) == [uuid(2), uuid(1)])
        #expect(days[1].focusedDuration == 2532)
    }

    @Test func filtersOnTaskTagAndNotes() {
        #expect(PomodoroStatistics.filter(pomodoros, matching: "refactor").map(\.id) == [uuid(1)])
        #expect(PomodoroStatistics.filter(pomodoros, matching: "admin").map(\.id) == [uuid(2)])
        #expect(PomodoroStatistics.filter(pomodoros, matching: "cloudkit").map(\.id) == [uuid(3)])
        #expect(PomodoroStatistics.filter(pomodoros, matching: "  ").count == 3)
    }

    @Test func countsTags() {
        #expect(PomodoroStatistics.countsByTag(pomodoros) == ["Code": 1, "Admin": 1, "Writing": 1])
    }

    @Test func monthGridCoversWholeWeeks() throws {
        // December 2026 starts on a Tuesday: the grid starts Monday 30 November and ends Sunday 3 January.
        let december = try #require(utcCalendar.date(from: DateComponents(year: 2026, month: 12, day: 9)))
        let grid = MonthGrid(containing: december, calendar: utcCalendar)
        #expect(grid.days.count == 35)
        #expect(try utcCalendar.component(.day, from: #require(grid.days.first)) == 30)
        #expect(try utcCalendar.component(.day, from: #require(grid.days.last)) == 3)
        #expect(MonthGrid.weekdaySymbols(calendar: utcCalendar).first == "Mon")
    }
}

struct LegacyJournalTests {
    let formatter = LegacyJournal.makeDateFormatter(
        locale: Locale(identifier: "en_GB"),
        timeZone: TimeZone(identifier: "UTC")!
    )

    @Test func writesTheSameEntryAsBefore() {
        let pomodoro = Pomodoro(id: uuid(1), startDate: epoch, duration: 1500, task: "MB / Do something")
        #expect(LegacyJournal.entry(for: pomodoro, formatter: formatter) == """
        -
          - startDate: 15/01/2027, 08:00:00
          - endDate: 15/01/2027, 08:25:00
          - message: MB / Do something

        """)
    }

    @Test func roundTrips() {
        let pomodoros = [
            Pomodoro(id: uuid(1), startDate: epoch, duration: 1500, task: "One"),
            Pomodoro(id: uuid(2), startDate: epoch.addingTimeInterval(3600), duration: 600, task: "")
        ]
        let text = pomodoros.map { LegacyJournal.entry(for: $0, formatter: formatter) }.joined()
        var next = 0
        let parsed = LegacyJournal.parse(text, formatter: formatter) {
            next += 1
            return uuid(next)
        }
        #expect(parsed == pomodoros)
    }
}

extension LegacyJournalTests {
    @Test func readsOlderEntryLayouts() {
        let text = """
        - - startDate: 01/06/2023 16:14:22
          - endDate: 01/06/2023 16:39:22
          - message: Wrap up FRONT-3333
        - - startDate: 02/10/2023, 10:46:35
          - endDate: 02/10/2023, 10:55:35
          - message: Slack Zero
        -
          - startDate: 15/01/2027, 08:00:00
          - endDate: 15/01/2027, 08:25:00
          - message: n/a

        """
        let parsed = LegacyJournal.parse(text, formatter: formatter)
        #expect(parsed.map(\.task) == ["Wrap up FRONT-3333", "Slack Zero", ""])
        #expect(parsed.map(\.duration) == [1500, 540, 1500])
    }
}

struct MeetingTests {
    @Test func meetingsAreOpenEndedAndRecorded() {
        #expect(SessionKind.meeting.defaultDuration.isInfinite)
        #expect(SessionKind.meeting.isRecorded)
        #expect(!SessionKind.shortBreak.isRecorded)
    }

    @Test func meetingsDontCountTowardTheGoal() {
        let day = DaySummary(day: epoch, pomodoros: [
            Pomodoro(id: uuid(1), startDate: epoch, duration: 1500, task: "Focus"),
            Pomodoro(id: uuid(2), startDate: epoch, duration: 3600, task: "Standup", kind: .meeting)
        ])
        #expect(day.count == 2)
        #expect(day.focusCount == 1)
    }

    @Test func historyWithoutKindsDecodesAsFocus() throws {
        let json = #"""
        [{"id":"00000000-0000-0000-0000-000000000001","startDate":"2027-01-15T08:00:00Z","duration":1500}]
        """#
        let decoded = try PomodoroFileStore.decoder.decode([Pomodoro].self, from: Data(json.utf8))
        #expect(decoded.map(\.kind) == [.focus])
    }
}

struct FileStoreTests {
    @Test func upsertsAndDeletes() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PomodoroFileStore(url: directory.appendingPathComponent("pomodoros.json"))

        #expect(try store.load().isEmpty)
        var pomodoro = Pomodoro(id: uuid(1), startDate: epoch, duration: 1500, task: "One", tag: "Code")
        try store.upsert(pomodoro)
        pomodoro.task = "Renamed"
        try store.upsert(pomodoro)
        try store.upsert(Pomodoro(id: uuid(2), startDate: epoch.addingTimeInterval(-60), duration: 60, task: "Two"))

        #expect(try store.load().map(\.id) == [uuid(2), uuid(1)])
        #expect(try store.load().last?.task == "Renamed")

        try store.delete(ids: [uuid(2)])
        #expect(try store.load() == [pomodoro])
    }

    @Test func importsTheLegacyJournalOnce() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let journal = directory.appendingPathComponent("journal.yml")
        let entry = LegacyJournal.entry(for: Pomodoro(id: uuid(1), startDate: epoch, duration: 1500, task: "Old"))
        try entry.write(to: journal, atomically: true, encoding: .utf8)

        let store = PomodoroFileStore(url: directory.appendingPathComponent("pomodoros.json"))
        #expect(try store.loadImportingLegacyJournal(at: journal).map(\.task) == ["Old"])

        try store.delete(ids: Set(store.load().map(\.id)))
        #expect(try store.loadImportingLegacyJournal(at: journal).isEmpty)
    }
}
