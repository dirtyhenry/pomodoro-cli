import ComposableArchitecture
import Foundation
import PomodoroCore
@testable import PomodoroFeature
import Testing

private let epoch = Date(timeIntervalSince1970: 1_800_000_000)

@MainActor
struct HistoryFeatureTests {
    let first = Pomodoro(id: UUID(1), startDate: epoch, duration: 1500, task: "Refactor timer engine", tag: "Code")
    let second = Pomodoro(id: UUID(2), startDate: epoch + 3600, duration: 1500, task: "Inbox", tag: "Admin")

    @Test func editsAreSavedOnceTypingSettles() async {
        let clock = TestClock()
        let saved = LockIsolated<[Pomodoro]>([])
        @Shared(.pomodoros) var pomodoros = [first, second]
        let store = TestStore(initialState: HistoryFeature.State()) {
            HistoryFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.pomodoroRepository.upsert = { pomodoro in saved.withValue { $0.append(pomodoro) } }
        }

        var renamed = first
        renamed.task = "Refactor"
        await store.send(.update(renamed)) { $0.$pomodoros.withLock { $0[id: UUID(1)] = renamed } }
        renamed.task = "Refactor timer"
        await store.send(.update(renamed)) { $0.$pomodoros.withLock { $0[id: UUID(1)] = renamed } }
        await clock.advance(by: .milliseconds(500))

        #expect(saved.value == [renamed])
        #expect(store.state.visible.map(\.id) == [UUID(2), UUID(1)])
    }

    @Test func deletesFromTheHistoryAndTheStore() async {
        let deleted = LockIsolated<Set<UUID>>([])
        @Shared(.pomodoros) var pomodoros = [first, second]
        var state = HistoryFeature.State()
        state.selection = [UUID(1)]
        state.editingID = UUID(1)
        let store = TestStore(initialState: state) {
            HistoryFeature()
        } withDependencies: {
            $0.pomodoroRepository.delete = { ids in deleted.setValue(ids) }
        }

        await store.send(.delete([UUID(1)])) {
            $0.$pomodoros.withLock { $0 = [second] }
            $0.selection = []
            $0.editingID = nil
        }
        #expect(deleted.value == [UUID(1)])
    }

    @Test func addingLogsAPomodoroThatEndedNow() async {
        let clock = TestClock()
        let saved = LockIsolated<[Pomodoro]>([])
        let store = TestStore(initialState: HistoryFeature.State()) {
            HistoryFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.date = .constant(epoch)
            $0.uuid = .incrementing
            $0.pomodoroRepository.upsert = { pomodoro in saved.withValue { $0.append(pomodoro) } }
        }
        let added = Pomodoro(id: UUID(0), startDate: epoch - 1500, duration: 1500, task: "")

        await store.send(.addTapped) {
            $0.selection = [UUID(0)]
            $0.editingID = UUID(0)
            $0.$pomodoros.withLock { $0 = [added] }
        }
        await clock.advance(by: .seconds(1))
        #expect(saved.value == [added])
    }

    @Test func searchFilters() {
        @Shared(.pomodoros) var pomodoros = [first, second]
        var state = HistoryFeature.State()
        state.searchText = "inbox"
        #expect(state.visible == [second])
    }
}

@MainActor
struct CalendarFeatureTests {
    @Test func navigatesMonths() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 9)))
        let store = TestStore(initialState: CalendarFeature.State(today: today)) {
            CalendarFeature()
        } withDependencies: {
            $0.calendar = calendar
            $0.date = .constant(today)
        }

        let november = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 9)))
        await store.send(.previousMonthTapped) { $0.displayedMonth = november }
        let lateNovember = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 30)))
        await store.send(.daySelected(lateNovember)) { $0.selectedDay = lateNovember }
        let january = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 2)))
        await store.send(.daySelected(january)) {
            $0.selectedDay = january
            $0.displayedMonth = january
        }
        await store.send(.todayTapped) {
            $0.displayedMonth = today
            $0.selectedDay = today
        }
    }
}

@MainActor
struct AppFeatureTests {
    @Test func loadsTheSharedHistory() async {
        let pomodoro = Pomodoro(id: UUID(1), startDate: epoch, duration: 1500, task: "From the CLI")
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        } withDependencies: {
            $0.pomodoroRepository.load = { [pomodoro, pomodoro] }
        }
        await store.send(.reload)
        await store.receive(\.loaded.success) { $0.$pomodoros.withLock { $0 = [pomodoro] } }
        #expect(store.state.history.pomodoros == [pomodoro])
        #expect(store.state.calendar.pomodoros == [pomodoro])
    }
}
