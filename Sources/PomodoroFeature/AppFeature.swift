import ComposableArchitecture
import Foundation
import PomodoroCore

/// The app: timer, history and calendar over one shared history.
@Reducer
public struct AppFeature: Sendable {
    public enum Tab: String, CaseIterable, Identifiable, Sendable {
        case timer, history, calendar

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .timer: "Timer"
            case .history: "History"
            case .calendar: "Calendar"
            }
        }

        public var systemImage: String {
            switch self {
            case .timer: "timer"
            case .history: "list.bullet"
            case .calendar: "calendar"
            }
        }
    }

    @ObservableState
    public struct State: Equatable {
        public var tab: Tab = .timer
        public var timer = TimerFeature.State()
        public var history = HistoryFeature.State()
        public var calendar = CalendarFeature.State()
        @Shared(.pomodoros) public var pomodoros
        public var loadError: String?

        public init() {}
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case timer(TimerFeature.Action)
        case history(HistoryFeature.Action)
        case calendar(CalendarFeature.Action)
        /// Load the history: on launch, and whenever the app comes back (the CLI may have added some).
        case reload
        case loaded(Result<[Pomodoro], any Error>)
    }

    @Dependency(\.pomodoroRepository) var repository

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Scope(state: \.timer, action: \.timer) { TimerFeature() }
        Scope(state: \.history, action: \.history) { HistoryFeature() }
        Scope(state: \.calendar, action: \.calendar) { CalendarFeature() }
        Reduce { state, action in
            switch action {
            case .reload:
                return .run { [repository] send in
                    await send(.loaded(Result { try await repository.load() }))
                }

            case let .loaded(.success(pomodoros)):
                state.loadError = nil
                state.$pomodoros.withLock {
                    $0 = IdentifiedArray(pomodoros, uniquingIDsWith: { first, _ in first })
                }
                return .none

            case let .loaded(.failure(error)):
                state.loadError = "Couldn’t read your history: \(error.localizedDescription)"
                return .none

            case .binding, .timer, .history, .calendar:
                return .none
            }
        }
    }
}
