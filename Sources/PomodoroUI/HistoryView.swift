import ComposableArchitecture
import PomodoroCore
import PomodoroFeature
import SwiftUI

public struct HistoryView: View {
    @Bindable var store: StoreOf<HistoryFeature>
    @Environment(\.calendar) private var calendar

    public init(store: StoreOf<HistoryFeature>) {
        self.store = store
    }

    /// A binding to one pomodoro whose edits go through the reducer.
    func binding(for id: Pomodoro.ID) -> Binding<Pomodoro>? {
        guard let pomodoro = store.pomodoros[id: id] else { return nil }
        return Binding(
            get: { store.pomodoros[id: id] ?? pomodoro },
            set: { store.send(.update($0)) }
        )
    }

    public var body: some View {
        list
            .searchable(text: $store.searchText, prompt: "Search tasks, tags and notes")
            .overlay {
                if store.pomodoros.isEmpty {
                    ContentUnavailableView(
                        "No Pomodoros Yet",
                        systemImage: "timer",
                        description: Text("Finished pomodoros show up here.")
                    )
                } else if store.visible.isEmpty {
                    ContentUnavailableView.search(text: store.searchText)
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Log Pomodoro", systemImage: "plus") { store.send(.addTapped) }
                        .keyboardShortcut("n", modifiers: .command)
                }
                #if os(iOS)
                    ToolbarItem(placement: .topBarLeading) { EditButton() }
                #endif
            }
            .navigationTitle("History")
    }

    #if os(macOS)
        private var list: some View {
            Table(store.visible, selection: $store.selection) {
                TableColumn("Date") { pomodoro in
                    Text(pomodoro.startDate, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                }
                .width(min: 90, ideal: 110)
                TableColumn("Time") { pomodoro in
                    Text(timeRange(pomodoro)).monospacedDigit()
                }
                .width(min: 100, ideal: 110)
                TableColumn("Task") { pomodoro in
                    if let binding = binding(for: pomodoro.id) {
                        TextField("Task", text: binding.task, prompt: Text("Untitled"))
                            .textFieldStyle(.plain)
                    }
                }
                TableColumn("Tag") { pomodoro in
                    if let tag = pomodoro.tag {
                        HStack(spacing: 6) {
                            PomodoroDot(color: pomodoro.tagColor, size: 8)
                            Text(tag)
                        }
                    }
                }
                .width(min: 70, ideal: 90)
                TableColumn("Length") { pomodoro in
                    Text(DurationText.clock(pomodoro.duration)).monospacedDigit()
                }
                .width(min: 50, ideal: 60)
                TableColumn("") { pomodoro in
                    if pomodoro.isMeeting {
                        Image(systemName: "person.2")
                            .foregroundStyle(.secondary)
                            .imageScale(.small)
                            .accessibilityLabel("Meeting")
                    } else {
                        PomodoroDot(color: .secondary, isCompleted: pomodoro.isCompleted, size: 9)
                            .accessibilityLabel(pomodoro.isCompleted ? "Completed" : "Interrupted")
                    }
                }
                .width(24)
            }
            .contextMenu(forSelectionType: Pomodoro.ID.self) { ids in
                Button("Delete", role: .destructive) { store.send(.delete(ids)) }
            }
            .onDeleteCommand { store.send(.delete(store.selection)) }
            .inspector(isPresented: .constant(true)) {
                Group {
                    if let id = store.selected?.id, let binding = binding(for: id) {
                        PomodoroEditor(pomodoro: binding) { store.send(.delete([id])) }
                    } else {
                        ContentUnavailableView(
                            store.selection.isEmpty ? "No Selection" : "\(store.selection.count) Pomodoros",
                            systemImage: "timer",
                            description: Text(
                                store.selection.isEmpty
                                    ? "Select a pomodoro to edit it."
                                    : "Press Delete to remove them."
                            )
                        )
                    }
                }
                .inspectorColumnWidth(min: 240, ideal: 270)
            }
        }
    #else
        private var list: some View {
            List {
                ForEach(PomodoroStatistics.groupedByDay(store.visible, calendar: calendar)) { day in
                    Section {
                        ForEach(day.pomodoros) { pomodoro in
                            Button { store.send(.editTapped(pomodoro.id)) } label: { row(pomodoro) }
                                .foregroundStyle(.primary)
                                .swipeActions {
                                    Button("Delete", role: .destructive) { store.send(.delete([pomodoro.id])) }
                                    Button("Edit") { store.send(.editTapped(pomodoro.id)) }
                                }
                        }
                        .onDelete { offsets in
                            store.send(.delete(Set(offsets.map { day.pomodoros[$0].id })))
                        }
                    } header: {
                        HStack {
                            Text(dayTitle(day.day))
                            Spacer()
                            Text("\(day.count) · \(DurationText.total(day.focusedDuration))")
                        }
                    }
                }
            }
            .sheet(isPresented: Binding(
                get: { store.editingID != nil },
                set: { if !$0 { store.send(.editorDismissed) } }
            )) {
                if let id = store.editingID, let binding = binding(for: id) {
                    NavigationStack {
                        PomodoroEditor(pomodoro: binding) { store.send(.delete([id])) }
                            .navigationTitle("Pomodoro")
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                Button("Done") { store.send(.editorDismissed) }
                            }
                    }
                    .presentationDetents([.medium, .large])
                }
            }
        }

        private func row(_ pomodoro: Pomodoro) -> some View {
            HStack(spacing: 12) {
                PomodoroDot(color: pomodoro.tagColor, isCompleted: pomodoro.isCompleted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pomodoro.displayTask).lineLimit(1)
                    Text(subtitle(pomodoro))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Text(DurationText.clock(pomodoro.duration))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .contentShape(Rectangle())
        }

        private func subtitle(_ pomodoro: Pomodoro) -> String {
            var parts = [timeRange(pomodoro)]
            if let tag = pomodoro.tag { parts.append(tag) }
            if pomodoro.isMeeting { parts.append("meeting") }
            if !pomodoro.isCompleted { parts.append("interrupted") }
            return parts.joined(separator: " · ")
        }

        private func dayTitle(_ day: Date) -> String {
            if calendar.isDateInToday(day) { return "Today" }
            if calendar.isDateInYesterday(day) { return "Yesterday" }
            return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
        }
    #endif

    private func timeRange(_ pomodoro: Pomodoro) -> String {
        let format = Date.FormatStyle.dateTime.hour().minute()
        return "\(pomodoro.startDate.formatted(format)) – \(pomodoro.endDate.formatted(format))"
    }
}

#Preview {
    NavigationStack {
        HistoryView(store: Store(initialState: HistoryFeature.State()) { HistoryFeature() })
    }
}
