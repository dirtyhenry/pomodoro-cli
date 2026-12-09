import ComposableArchitecture
import Foundation
import PomodoroCore
@testable import PomodoroFeature
import Testing

private let epoch = Date(timeIntervalSince1970: 1_800_000_000)

/// A clock whose `now` the test moves along with the TestClock.
final class Now: @unchecked Sendable {
    var date = epoch
}

@MainActor
struct TimerFeatureTests {
    let now = Now()
    let clock = TestClock()
    let saved = LockIsolated<[Pomodoro]>([])
    let journal = LockIsolated<[Pomodoro]>([])
    let hookEvents = LockIsolated<[HookEvent]>([])

    func makeStore(_ state: TimerFeature.State = .init(task: "Refactor timer engine", tag: "Code", now: epoch))
        -> TestStoreOf<TimerFeature> {
        TestStore(initialState: state) {
            TimerFeature()
        } withDependencies: { [now, clock, saved, journal, hookEvents] in
            $0.continuousClock = clock
            $0.date = DateGenerator { now.date }
            $0.uuid = .incrementing
            $0.pomodoroRepository.upsert = { pomodoro in saved.withValue { $0.append(pomodoro) } }
            $0.legacyJournal.append = { pomodoro in journal.withValue { $0.append(pomodoro) } }
            $0.hooks.run = { event, _ in
                hookEvents.withValue { $0.append(event) }
                return .missing
            }
            $0.notifications = .noop
        }
    }

    func advance(by seconds: Int) async {
        now.date += TimeInterval(seconds)
        await clock.advance(by: .seconds(seconds))
    }

    @Test func focusSessionRunsToTheEndAndIsRecorded() async {
        let store = makeStore(.init(customDuration: 3, task: "Refactor timer engine", tag: "Code", now: epoch))
        await store.send(.startTapped) {
            $0.session = Session(kind: .focus, plannedDuration: 3, startDate: epoch)
            $0.status = .running
        }

        await advance(by: 1)
        await store.receive(\.tick) { $0.now = epoch + 1 }
        await advance(by: 1)
        await store.receive(\.tick) { $0.now = epoch + 2 }
        await advance(by: 1)

        let pomodoro = Pomodoro(
            id: UUID(0),
            startDate: epoch,
            duration: 3,
            task: "Refactor timer engine",
            tag: "Code"
        )
        await store.receive(\.tick) {
            $0.now = epoch + 3
            $0.session = nil
            $0.kind = .shortBreak
            $0.focusStreak = 1
            $0.lastRecorded = pomodoro
            $0.status = .recording
            $0.$pomodoros.withLock { $0 = [pomodoro] }
        }
        await store.receive(\.recorded) { $0.status = .recorded(hook: .missing) }
        await store.receive(\.delegate.didRecord)

        #expect(saved.value == [pomodoro])
        #expect(journal.value == [pomodoro])
        #expect(hookEvents.value == [.didStart, .didFinish])
    }

    @Test func pausedTimeIsNotCounted() async {
        let store = makeStore()
        await store.send(.toggleTapped)
        await store.receive(\.startTapped) {
            $0.session = Session(kind: .focus, plannedDuration: 1500, startDate: epoch)
            $0.status = .running
        }
        await advance(by: 1)
        await store.receive(\.tick) { $0.now = epoch + 1 }

        await store.send(.toggleTapped)
        await store.receive(\.pauseTapped) {
            $0.session?.pausedAt = epoch + 1
            $0.status = .paused
        }
        now.date += 60
        await store.send(.toggleTapped)
        await store.receive(\.resumeTapped) {
            $0.now = epoch + 61
            $0.session?.pausedAt = nil
            $0.session?.pausedDuration = 60
            $0.status = .running
        }
        #expect(store.state.remaining == 1499)

        await store.send(.resetTapped) {
            $0.session = nil
            $0.status = .idle
        }
        #expect(saved.value.isEmpty)
    }

    @Test func skippingAFocusSessionSavesItAsInterrupted() async {
        let store = makeStore()
        store.exhaustivity = .off
        await store.send(.startTapped)
        now.date += 600
        await store.send(.skipTapped) {
            $0.kind = .shortBreak
            $0.status = .recording
        }
        await store.receive(\.recorded)
        #expect(saved.value.map(\.duration) == [600])
        #expect(saved.value.map(\.isCompleted) == [false])
    }

    @Test func everyFourthFocusIsFollowedByALongBreak() {
        var state = TimerFeature.State(now: epoch)
        state.focusStreak = 3
        #expect(state.nextKind == .longBreak)
        state.focusStreak = 1
        #expect(state.nextKind == .shortBreak)
        state.kind = .longBreak
        #expect(state.nextKind == .focus)
    }

    @Test func breaksAreNotRecorded() async {
        let store = makeStore(.init(kind: .shortBreak, customDuration: 1, now: epoch))
        store.exhaustivity = .off
        await store.send(.startTapped)
        await advance(by: 1)
        await store.receive(\.tick) {
            $0.kind = .focus
            $0.status = .idle
        }
        #expect(saved.value.isEmpty)
        #expect(hookEvents.value.isEmpty)
    }

    @Test func aMeetingCountsUpUntilEnded() async {
        let store = makeStore(.init(kind: .meeting, task: "Team meeting", now: epoch))
        #expect(store.state.isIndefinite)
        #expect(store.state.endTitle == "End")
        await store.send(.startTapped) {
            $0.session = Session(kind: .meeting, plannedDuration: .infinity, startDate: epoch)
            $0.status = .running
        }
        await advance(by: 1)
        await store.receive(\.tick) { $0.now = epoch + 1 }
        #expect(store.state.clockTime == 1)
        #expect(store.state.projectedEndDate == nil)

        // Forty-five minutes in: the clock shows time spent, the ring a quarter left of the hour.
        now.date = epoch + 2700
        await store.send(.tick) { $0.now = epoch + 2700 }
        #expect(store.state.clockTime == 2700)
        #expect(store.state.ringFraction == 0.75)

        store.exhaustivity = .off
        await store.send(.skipTapped)
        await store.receive(\.recorded)
        #expect(saved.value.map(\.kind) == [.meeting])
        #expect(saved.value.map(\.duration) == [2700])
        #expect(saved.value.map(\.isCompleted) == [true])
        #expect(hookEvents.value == [.didStart, .didFinish])
        // Meetings don't move the pomodoro cycle along.
        #expect(store.state.kind == .meeting)
        #expect(store.state.focusStreak == 0)
        await store.finish()
    }

    @Test func stoppingAMeetingFromTheCLISavesIt() async {
        let store = makeStore(.init(kind: .meeting, task: "Team meeting", now: epoch))
        store.exhaustivity = .off
        await store.send(.startTapped)
        now.date += 2700
        await store.send(.stopTapped(save: true))
        await store.receive(\.recorded)
        #expect(saved.value.map(\.kind) == [.meeting])
        #expect(saved.value.map(\.isCompleted) == [true])
    }

    @Test func choosingAKindDropsTheCLIsCustomLength() async {
        let store = makeStore(.init(customDuration: 5, now: epoch))
        await store.send(.kindSelected(.meeting)) {
            $0.kind = .meeting
            $0.customDuration = nil
        }
        #expect(store.state.isIndefinite)
    }

    @Test func catchUpRecordsWithoutTiming() async {
        let store = makeStore(.init(customDuration: 1500, task: "Forgot to log", now: epoch))
        store.exhaustivity = .off
        await store.send(.catchUpTapped)
        await store.receive(\.recorded)
        #expect(saved.value.map(\.task) == ["Forgot to log"])
        #expect(hookEvents.value == [.didFinish])
    }

    @Test func aFailedSaveIsReported() async {
        let store = TestStore(initialState: TimerFeature.State(now: epoch)) {
            TimerFeature()
        } withDependencies: {
            $0.date = .constant(epoch)
            $0.uuid = .incrementing
            $0.pomodoroRepository.upsert = { _ in throw CocoaError(.fileWriteNoPermission) }
            $0.legacyJournal.append = { _ in }
            $0.hooks.run = { _, _ in .unavailable }
        }
        store.exhaustivity = .off
        await store.send(.catchUpTapped)
        await store.receive(\.recordFailed)
        #expect(store.state.errorMessage?.hasPrefix("Couldn’t save") == true)
        #expect(store.state.status == .idle)
    }
}
