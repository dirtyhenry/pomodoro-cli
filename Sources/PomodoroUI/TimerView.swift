import ComposableArchitecture
import PomodoroCore
import PomodoroFeature
import SwiftUI

public struct TimerView: View {
    @Bindable var store: StoreOf<TimerFeature>
    @Environment(\.calendar) private var calendar

    public init(store: StoreOf<TimerFeature>) {
        self.store = store
    }

    #if os(macOS)
        private let ringSize: CGFloat = 340
        private let clockSize: CGFloat = 84
    #else
        private let ringSize: CGFloat = 290
        private let clockSize: CGFloat = 68
    #endif

    private var todayCount: Int {
        Pomodoro.focusCount(in: store.pomodoros, on: store.now, calendar: calendar)
    }

    private var phase: String {
        switch store.status {
        case .running:
            switch store.session?.kind ?? store.kind {
            case .focus: "Focusing"
            case .meeting: "In a meeting"
            case .shortBreak, .longBreak: "On a break"
            }
        case .paused: "Paused"
        case .recording, .recorded, .idle: store.kind == .focus ? "Ready" : store.kind.title
        }
    }

    private var primaryTitle: String {
        switch store.status {
        case .running: "Pause"
        case .paused: "Resume"
        default: "Start"
        }
    }

    public var body: some View {
        content
            .onAppear { store.send(.onAppear) }
        #if os(iOS)
            .navigationTitle(store.kind.title)
        #endif
    }

    private var content: some View {
        VStack(spacing: 26) {
            Picker("Session", selection: $store.kind.sending(\.kindSelected)) {
                ForEach(SessionKind.allCases) { kind in
                    Text(kindLabel(kind)).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 420)
            .disabled(store.session != nil)

            clock

            taskRow

            controls

            VStack(spacing: 8) {
                TodayDots(done: todayCount, goal: store.dailyGoal, inProgress: store.session?.kind == .focus)
                Text(footnote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(Theme.accent)
    }

    private var clock: some View {
        Ring(fraction: store.ringFraction, lineWidth: ringSize / 22)
            .frame(width: ringSize, height: ringSize)
            .overlay {
                VStack(spacing: 4) {
                    Text(phase)
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                    Text(DurationText.clock(store.clockTime))
                        .font(.system(size: clockSize, weight: .ultraLight))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: !store.isIndefinite))
                    if store.isIndefinite, let start = store.session?.startDate {
                        Text("Since \(start, format: .dateTime.hour().minute())")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else if let end = store.projectedEndDate {
                        Text("Ends at \(end, format: .dateTime.hour().minute())")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            .animation(.linear(duration: 1), value: store.ringFraction)
    }

    private var taskRow: some View {
        HStack(spacing: 8) {
            TextField("What are you working on?", text: $store.task)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 300)
            TagPicker(selection: $store.tag)
                .labelsHidden()
                .fixedSize()
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button("Reset") { store.send(.resetTapped) }
                .disabled(store.session == nil)
            Button { store.send(.toggleTapped) } label: {
                Text(primaryTitle).frame(minWidth: 110)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.return, modifiers: .command)
            Button(store.endTitle) { store.send(.skipTapped) }
                .keyboardShortcut(.rightArrow, modifiers: .command)
        }
        .controlSize(.large)
    }

    private var footnote: String {
        if let error = store.errorMessage { return error }
        if store.kind == .meeting {
            return "Counts up until you end it · not counted toward your goal"
        }
        if store.session == nil, store.kind == .focus, store.nextKind == .longBreak {
            return "Long break after the next one"
        }
        return "\(todayCount) of \(store.dailyGoal) today"
    }

    private func kindLabel(_ kind: SessionKind) -> String {
        #if os(macOS)
            kind.defaultDuration.isFinite ? "\(kind.title) · \(Int(kind.defaultDuration / 60))" : kind.title
        #else
            kind.title
        #endif
    }
}

#Preview {
    TimerView(store: Store(initialState: TimerFeature.State(task: "Refactor timer engine", tag: "Code")) {
        TimerFeature()
    })
}
