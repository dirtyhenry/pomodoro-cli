import ComposableArchitecture
import Foundation
import PomodoroCore

/// Past pomodoros on a month grid.
@Reducer
public struct CalendarFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        @Shared(.pomodoros) public var pomodoros
        /// Any date in the month shown.
        public var displayedMonth: Date
        public var selectedDay: Date
        public var dailyGoal = 8

        public init(today: Date = Date()) {
            displayedMonth = today
            selectedDay = today
        }
    }

    public enum Action: Sendable {
        case previousMonthTapped
        case nextMonthTapped
        case todayTapped
        case daySelected(Date)
    }

    @Dependency(\.calendar) var calendar
    @Dependency(\.date.now) var now

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .previousMonthTapped:
                state.displayedMonth = calendar.date(byAdding: .month, value: -1, to: state.displayedMonth)!
                return .none

            case .nextMonthTapped:
                state.displayedMonth = calendar.date(byAdding: .month, value: 1, to: state.displayedMonth)!
                return .none

            case .todayTapped:
                state.displayedMonth = now
                state.selectedDay = now
                return .none

            case let .daySelected(day):
                state.selectedDay = day
                if !calendar.isDate(day, equalTo: state.displayedMonth, toGranularity: .month) {
                    state.displayedMonth = day
                }
                return .none
            }
        }
    }
}
