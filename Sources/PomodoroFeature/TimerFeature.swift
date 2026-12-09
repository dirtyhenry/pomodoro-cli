import ComposableArchitecture
import Foundation
import PomodoroCore

/// The timer: focus sessions and breaks. Records finished focus sessions to the history,
/// runs the hooks and appends to the legacy journal. Shared by the app and the CLI.
@Reducer
public struct TimerFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var kind: SessionKind
        /// Overrides the kind's default length, e.g. the CLI's `--duration 5`.
        public var customDuration: TimeInterval?
        public var task: String
        public var tag: String?
        public var session: Session?
        /// The time of the last tick, which the view renders from.
        public var now: Date
        /// Focus sessions recorded since the last long break.
        public var focusStreak = 0
        public var longBreakEvery = 4
        public var dailyGoal = 8
        public var lastRecorded: Pomodoro?
        public var status: Status = .idle
        public var errorMessage: String?
        @Shared(.pomodoros) public var pomodoros

        // swiftlint:disable:next nesting
        public enum Status: Equatable, Sendable {
            case idle
            case running
            case paused
            /// A focus session ended and is being saved (hooks, history, journal).
            case recording
            /// The last focus session is saved; `hook` is what the finish hook did.
            case recorded(hook: HookOutcome)
        }

        public init(
            kind: SessionKind = .focus,
            customDuration: TimeInterval? = nil,
            task: String = "",
            tag: String? = nil,
            now: Date = Date()
        ) {
            self.kind = kind
            self.customDuration = customDuration
            self.task = task
            self.tag = tag
            self.now = now
        }

        public var plannedDuration: TimeInterval { customDuration ?? kind.defaultDuration }
        public var isRunning: Bool { session.map { !$0.isPaused } ?? false }
        public var isIndefinite: Bool { (session?.plannedDuration ?? plannedDuration).isInfinite }
        public var remaining: TimeInterval { session?.remaining(at: now) ?? plannedDuration }
        public var elapsed: TimeInterval { session?.elapsed(at: now) ?? 0 }
        /// Share of the session still to go: what the ring shows.
        public var remainingFraction: Double { 1 - (session?.fractionCompleted(at: now) ?? 0) }
        /// What the clock shows: time left, or time spent for an open-ended session (a meeting).
        public var clockTime: TimeInterval { isIndefinite ? elapsed : remaining }
        /// What the ring shows: the share still to go, or, for an open-ended session, minutes into the hour.
        public var ringFraction: Double {
            isIndefinite ? elapsed.truncatingRemainder(dividingBy: 3600) / 3600 : remainingFraction
        }

        /// The early-end button: a meeting is ended, a countdown skipped.
        public var endTitle: String { isIndefinite ? "End" : "Skip" }
        public var projectedEndDate: Date? {
            session?.projectedEndDate(at: now) ?? (isIndefinite ? nil : now.addingTimeInterval(plannedDuration))
        }

        /// The kind that follows the current one.
        public var nextKind: SessionKind {
            switch kind {
            case .focus: (focusStreak + 1) % longBreakEvery == 0 ? .longBreak : .shortBreak
            case .shortBreak, .longBreak, .meeting: .focus
            }
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case onAppear
        case kindSelected(SessionKind)
        /// Start, pause or resume, whichever applies (Space, the big button).
        case toggleTapped
        case startTapped
        case pauseTapped
        case resumeTapped
        /// Abandon the session without saving.
        case resetTapped
        /// End the session now: a focus session is saved as interrupted, a meeting as done.
        case skipTapped
        /// The CLI's Ctrl+C menu: save the session shortened, or drop it.
        case stopTapped(save: Bool)
        /// Records a pomodoro that already happened (the CLI's `--catch-up`).
        case catchUpTapped
        case tick
        case recorded(Pomodoro, hook: HookOutcome)
        case recordFailed(String)
        case delegate(Delegate)

        @CasePathable
        // swiftlint:disable:next nesting
        public enum Delegate: Sendable {
            case didRecord(Pomodoro)
        }
    }

    enum CancelID { case tick }

    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now
    @Dependency(\.uuid) var uuid
    @Dependency(\.pomodoroRepository) var repository
    @Dependency(\.hooks) var hooks
    @Dependency(\.legacyJournal) var legacyJournal
    @Dependency(\.notifications) var notifications

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .binding, .delegate:
                return .none

            case .onAppear:
                state.now = now
                return .none

            case let .kindSelected(kind):
                guard state.session == nil else { return .none }
                state.kind = kind
                // A custom length (the CLI's) only applies to the kind it was given for.
                state.customDuration = nil
                return .none

            case .toggleTapped:
                switch state.session {
                case .none: return .send(.startTapped)
                case let .some(session) where session.isPaused: return .send(.resumeTapped)
                case .some: return .send(.pauseTapped)
                }

            case .startTapped:
                guard state.session == nil else { return .none }
                state.now = now
                let session = Session(kind: state.kind, plannedDuration: state.plannedDuration, startDate: state.now)
                state.session = session
                state.status = .running
                state.errorMessage = nil
                var effects: [Effect<Action>] = [startTicking(), scheduleNotification(state)]
                if session.kind.isRecorded {
                    let info = HookInfo(
                        startDate: session.startDate,
                        duration: session.plannedDuration,
                        message: state.task
                    )
                    effects.append(.run { [hooks] _ in _ = await hooks.run(.didStart, info) })
                }
                return .merge(effects)

            case .pauseTapped:
                guard state.session?.isPaused == false else { return .none }
                let pausedAt = now
                state.now = pausedAt
                state.session?.pause(at: pausedAt)
                state.status = .paused
                return .merge(.cancel(id: CancelID.tick), .run { [notifications] _ in await notifications.cancel() })

            case .resumeTapped:
                guard state.session?.isPaused == true else { return .none }
                let resumedAt = now
                state.now = resumedAt
                state.session?.resume(at: resumedAt)
                state.status = .running
                return .merge(startTicking(), scheduleNotification(state))

            case .resetTapped:
                state.now = now
                state.session = nil
                state.status = .idle
                return .merge(.cancel(id: CancelID.tick), .run { [notifications] _ in await notifications.cancel() })

            case .skipTapped:
                guard state.session != nil else {
                    state.kind = state.nextKind
                    return .none
                }
                state.now = now
                return finish(&state, completed: state.isIndefinite)

            case let .stopTapped(save):
                guard let session = state.session else { return .none }
                guard save else { return .send(.resetTapped) }
                state.now = now
                // An open-ended session (a meeting) is done when you stop it.
                return finish(&state, completed: session.isIndefinite)

            case .catchUpTapped:
                guard state.session == nil, !state.plannedDuration.isInfinite else { return .none }
                state.now = now
                let pomodoro = Pomodoro(
                    id: uuid(),
                    startDate: state.now,
                    duration: state.plannedDuration,
                    task: state.task,
                    tag: state.tag
                )
                return record(pomodoro, in: &state)

            case .tick:
                state.now = now
                guard let session = state.session, session.isFinished(at: state.now) else { return .none }
                return finish(&state, completed: true)

            case let .recorded(pomodoro, hook):
                state.status = .recorded(hook: hook)
                return .send(.delegate(.didRecord(pomodoro)))

            case let .recordFailed(message):
                state.status = .idle
                state.errorMessage = message
                return .none
            }
        }
    }

    private func startTicking() -> Effect<Action> {
        .run { [clock] send in
            for await _ in clock.timer(interval: .seconds(1)) {
                await send(.tick)
            }
        }
        .cancellable(id: CancelID.tick, cancelInFlight: true)
    }

    private func scheduleNotification(_ state: State) -> Effect<Action> {
        guard let session = state.session, let end = session.projectedEndDate(at: state.now) else { return .none }
        let title = session.kind == .focus ? "Pomodoro done" : "Break over"
        let body = session.kind == .focus
            ? (state.task.isEmpty ? "Time for a break." : "\(state.task): time for a break.")
            : "Ready for the next pomodoro?"
        return .run { [notifications] _ in await notifications.schedule(title, body, end) }
    }

    /// Ends the current session. Focus sessions and meetings are recorded; the next kind is selected.
    private func finish(_ state: inout State, completed: Bool) -> Effect<Action> {
        guard let session = state.session else { return .none }
        state.session = nil
        let cleanup = Effect<Action>.merge(
            .cancel(id: CancelID.tick),
            .run { [notifications] _ in await notifications.cancel() }
        )

        guard session.kind.isRecorded else {
            state.kind = .focus
            state.status = .idle
            return cleanup
        }

        let pomodoro = Pomodoro(
            id: uuid(),
            startDate: session.startDate,
            duration: session.elapsed(at: state.now),
            task: state.task,
            tag: state.tag,
            isCompleted: completed,
            kind: session.kind
        )
        if session.kind == .focus {
            state.kind = state.nextKind
            state.focusStreak = state.kind == .longBreak ? 0 : state.focusStreak + 1
        }
        return .merge(cleanup, record(pomodoro, in: &state))
    }

    private func record(_ pomodoro: Pomodoro, in state: inout State) -> Effect<Action> {
        state.lastRecorded = pomodoro
        state.status = .recording
        state.$pomodoros.withLock { $0[id: pomodoro.id] = pomodoro }
        let info = HookInfo(startDate: pomodoro.startDate, duration: pomodoro.duration, message: pomodoro.task)
        return .run { [hooks, repository, legacyJournal] send in
            let hook = await hooks.run(.didFinish, info)
            do {
                // Save before appending to the legacy journal: the first save imports that journal.
                try await repository.upsert(pomodoro)
                await legacyJournal.append(pomodoro)
                await send(.recorded(pomodoro, hook: hook))
            } catch {
                await send(.recordFailed("Couldn’t save the pomodoro: \(error.localizedDescription)"))
            }
        }
    }
}
