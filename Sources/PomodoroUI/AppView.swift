import ComposableArchitecture
import PomodoroCore
import PomodoroFeature
import SwiftUI

public struct AppView: View {
    @Bindable var store: StoreOf<AppFeature>
    @Environment(\.scenePhase) private var scenePhase

    public init(store: StoreOf<AppFeature>) {
        self.store = store
    }

    public var body: some View {
        content
            .tint(Theme.accent)
            .task { store.send(.reload) }
            .onChange(of: scenePhase) { _, phase in
                // The CLI may have recorded pomodoros while the app was in the background.
                if phase == .active { store.send(.reload) }
            }
    }

    @ViewBuilder
    private func detail(_ tab: AppFeature.Tab) -> some View {
        switch tab {
        case .timer:
            TimerView(store: store.scope(state: \.timer, action: \.timer))
        case .history:
            HistoryView(store: store.scope(state: \.history, action: \.history))
        case .calendar:
            CalendarView(store: store.scope(state: \.calendar, action: \.calendar))
        }
    }

    #if os(macOS)
        private var content: some View {
            NavigationSplitView {
                Sidebar(store: store)
                    .navigationSplitViewColumnWidth(min: 200, ideal: 220)
            } detail: {
                NavigationStack {
                    detail(store.tab)
                }
            }
            .frame(minWidth: 860, minHeight: 600)
        }
    #else
        private var content: some View {
            TabView(selection: $store.tab) {
                ForEach(AppFeature.Tab.allCases) { tab in
                    NavigationStack {
                        detail(tab)
                    }
                    .tabItem { Label(tabTitle(tab), systemImage: tab.systemImage) }
                    .tag(tab)
                }
            }
        }

        /// While a session runs, the Timer tab shows the countdown.
        private func tabTitle(_ tab: AppFeature.Tab) -> String {
            guard tab == .timer, store.timer.session != nil else { return tab.title }
            return DurationText.clock(store.timer.clockTime)
        }
    #endif
}

#if os(macOS)
    private struct Sidebar: View {
        @Bindable var store: StoreOf<AppFeature>
        @Environment(\.calendar) private var calendar

        private var today: [Pomodoro] {
            store.pomodoros.filter { calendar.isDateInToday($0.startDate) }
        }

        private var todayFocus: Int {
            Pomodoro.focusCount(in: store.pomodoros, on: Date(), calendar: calendar)
        }

        var body: some View {
            let counts = PomodoroStatistics.countsByTag(store.pomodoros)
            List(selection: Binding(get: { store.tab }, set: { if let tab = $0 { store.tab = tab } })) {
                Section("Focus") {
                    ForEach(AppFeature.Tab.allCases) { tab in
                        Label(tab.title, systemImage: tab.systemImage)
                            .badge(
                                tab == .timer && store.timer.session != nil
                                    ? Text(DurationText.clock(
                                        store.timer.isIndefinite
                                            ? store.timer.elapsed
                                            : store.timer.remaining
                                    )).monospacedDigit()
                                    : nil
                            )
                            .tag(tab)
                    }
                }
                Section("Tags") {
                    ForEach(Tag.defaults) { tag in
                        Label {
                            Text(tag.name)
                        } icon: {
                            Image(systemName: "circle.fill").foregroundStyle(tag.color.color).imageScale(.small)
                        }
                        .badge(counts[tag.name] ?? 0)
                        .selectionDisabled()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Today").fontWeight(.semibold)
                        Spacer()
                        Text("\(todayFocus) of \(store.timer.dailyGoal)").foregroundStyle(.secondary)
                    }
                    .font(.caption)
                    ProgressView(
                        value: Double(min(todayFocus, store.timer.dailyGoal)),
                        total: Double(store.timer.dailyGoal)
                    )
                    Text("\(DurationText.total(today.reduce(0) { $0 + $1.duration })) focused")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
            }
        }
    }

    /// The menu bar extra: the countdown in the menu bar and the controls in a popover.
    public struct MenuBarView: View {
        @Bindable var store: StoreOf<AppFeature>
        @Environment(\.openWindow) private var openWindow
        @Environment(\.calendar) private var calendar

        public init(store: StoreOf<AppFeature>) {
            self.store = store
        }

        public var body: some View {
            let timer = store.timer
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Ring(fraction: timer.ringFraction, lineWidth: 6)
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DurationText.clock(timer.clockTime))
                            .font(.system(size: 26, weight: .light))
                            .monospacedDigit()
                        Text(
                            timer.task.isEmpty ? timer.kind.title : [timer.task, timer.tag].compactMap { $0 }
                                .joined(separator: " · ")
                        )
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                }
                HStack {
                    Button { store.send(.timer(.toggleTapped)) } label: {
                        Text(timer.isRunning ? "Pause" : timer.session == nil ? "Start" : "Resume")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button { store.send(.timer(.skipTapped)) } label: {
                        Text(timer.endTitle).frame(maxWidth: .infinity)
                    }
                }
                .controlSize(.large)
                Divider()
                let todayCount = Pomodoro.focusCount(in: store.pomodoros, on: Date(), calendar: calendar)
                HStack {
                    Text("Today").fontWeight(.semibold)
                    Spacer()
                    Text("\(todayCount) of \(timer.dailyGoal)").foregroundStyle(.secondary)
                }
                .font(.caption)
                TodayDots(done: todayCount, goal: timer.dailyGoal, inProgress: timer.session?.kind == .focus, size: 12)
                Divider()
                ForEach(AppFeature.Tab.allCases) { tab in
                    Button("Open \(tab.title)") {
                        store.tab = tab
                        openWindow(id: "main")
                        NSApp.activate()
                    }
                    .buttonStyle(.plain)
                }
                Button("Quit Pomodoro") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .keyboardShortcut("q")
            }
            .padding(14)
            .frame(width: 290)
            .tint(Theme.accent)
        }
    }

    public struct MenuBarLabel: View {
        let store: StoreOf<AppFeature>

        public init(store: StoreOf<AppFeature>) {
            self.store = store
        }

        public var body: some View {
            if store.timer.session != nil {
                Text(DurationText.clock(store.timer.clockTime))
                    .monospacedDigit()
            } else {
                Image(systemName: "timer")
            }
        }
    }
#endif

/// The app's scenes. The app target only hosts this.
public struct PomodoroScenes: Scene {
    let store: StoreOf<AppFeature>

    public init(store: StoreOf<AppFeature>) {
        self.store = store
    }

    @MainActor
    public static func makeStore() -> StoreOf<AppFeature> {
        Store(initialState: AppFeature.State()) { AppFeature() }
    }

    public var body: some Scene {
        #if os(macOS)
            Window("Pomodoro", id: "main") {
                AppView(store: store)
            }
            .commands {
                CommandMenu("Timer") {
                    Button("Start or Pause") { store.send(.timer(.toggleTapped)) }
                        .keyboardShortcut(.return, modifiers: .command)
                    Button("Skip or End") { store.send(.timer(.skipTapped)) }
                        .keyboardShortcut(.rightArrow, modifiers: .command)
                    Button("Reset") { store.send(.timer(.resetTapped)) }
                        .keyboardShortcut("r", modifiers: .command)
                    Divider()
                    ForEach(Array(AppFeature.Tab.allCases.enumerated()), id: \.element) { index, tab in
                        Button("Show \(tab.title)") { store.send(.binding(.set(\.tab, tab))) }
                            .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                    }
                }
            }
            MenuBarExtra {
                MenuBarView(store: store)
            } label: {
                MenuBarLabel(store: store)
            }
            .menuBarExtraStyle(.window)
        #else
            WindowGroup {
                AppView(store: store)
            }
        #endif
    }
}
