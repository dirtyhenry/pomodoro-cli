import ComposableArchitecture
import Foundation
import PomodoroCore

/// The editable list of past pomodoros.
@Reducer
public struct HistoryFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        @Shared(.pomodoros) public var pomodoros
        public var selection: Set<Pomodoro.ID> = []
        public var searchText = ""
        /// The pomodoro open in the editor sheet (iOS).
        public var editingID: Pomodoro.ID?
        public var errorMessage: String?

        public init() {}

        /// Pomodoros matching the search, newest first.
        public var visible: [Pomodoro] {
            PomodoroStatistics.filter(pomodoros, matching: searchText).sorted { $0.startDate > $1.startDate }
        }

        /// The one selected pomodoro, if exactly one is selected (macOS inspector).
        public var selected: Pomodoro? {
            guard selection.count == 1, let id = selection.first else { return nil }
            return pomodoros[id: id]
        }
    }

    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        /// Any edit: rename, retime, retag, notes, completed flag.
        case update(Pomodoro)
        case delete(Set<Pomodoro.ID>)
        /// Logs a pomodoro that ended now and wasn't timed.
        case addTapped
        case editTapped(Pomodoro.ID)
        case editorDismissed
        case saveFailed(String)
    }

    enum CancelID: Hashable { case save(Pomodoro.ID) }

    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now
    @Dependency(\.uuid) var uuid
    @Dependency(\.pomodoroRepository) var repository

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case let .update(pomodoro):
                guard state.pomodoros[id: pomodoro.id] != pomodoro else { return .none }
                return save(pomodoro, in: &state)

            case let .delete(ids):
                guard !ids.isEmpty else { return .none }
                state.$pomodoros.withLock { all in all.removeAll { ids.contains($0.id) } }
                state.selection.subtract(ids)
                if let editing = state.editingID, ids.contains(editing) { state.editingID = nil }
                return .merge(
                    .merge(ids.map { .cancel(id: CancelID.save($0)) }),
                    .run { [repository] send in
                        do {
                            try await repository.delete(ids)
                        } catch {
                            await send(.saveFailed(error.localizedDescription))
                        }
                    }
                )

            case .addTapped:
                let duration = SessionKind.focus.defaultDuration
                let pomodoro = Pomodoro(
                    id: uuid(),
                    startDate: now.addingTimeInterval(-duration),
                    duration: duration,
                    task: ""
                )
                state.searchText = ""
                state.selection = [pomodoro.id]
                state.editingID = pomodoro.id
                return save(pomodoro, in: &state)

            case let .editTapped(id):
                state.editingID = id
                return .none

            case .editorDismissed:
                state.editingID = nil
                return .none

            case let .saveFailed(message):
                state.errorMessage = "Couldn’t save your change: \(message)"
                return .none
            }
        }
    }

    private func save(_ pomodoro: Pomodoro, in state: inout State) -> Effect<Action> {
        state.$pomodoros.withLock { $0[id: pomodoro.id] = pomodoro }
        // Text fields send every keystroke: wait for typing to settle before writing.
        return .run { [clock, repository] send in
            try await clock.sleep(for: .milliseconds(500))
            do {
                try await repository.upsert(pomodoro)
            } catch {
                await send(.saveFailed(error.localizedDescription))
            }
        }
        .cancellable(id: CancelID.save(pomodoro.id), cancelInFlight: true)
    }
}
