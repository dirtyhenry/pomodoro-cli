import ComposableArchitecture
import PomodoroCore
import PomodoroFeature
import SwiftUI

public struct CalendarView: View {
    let store: StoreOf<CalendarFeature>
    @Environment(\.calendar) private var calendar

    public init(store: StoreOf<CalendarFeature>) {
        self.store = store
    }

    private var grid: MonthGrid { MonthGrid(containing: store.displayedMonth, calendar: calendar) }

    private var byDay: [Date: [Pomodoro]] {
        Dictionary(grouping: store.pomodoros) { calendar.startOfDay(for: $0.startDate) }
    }

    private var monthPomodoros: [Pomodoro] {
        store.pomodoros.filter { calendar.isDate($0.startDate, equalTo: store.displayedMonth, toGranularity: .month) }
    }

    public var body: some View {
        content
            .navigationTitle(store.displayedMonth.formatted(.dateTime.month(.wide).year()))
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Previous Month", systemImage: "chevron.left") { store.send(.previousMonthTapped) }
                    Button("Today") { store.send(.todayTapped) }
                    Button("Next Month", systemImage: "chevron.right") { store.send(.nextMonthTapped) }
                }
            }
    }

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(MonthGrid.weekdaySymbols(calendar: calendar), id: \.self) { symbol in
                Text(symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    #if os(macOS)
        private var content: some View {
            VStack(spacing: 0) {
                weekdayHeader.padding(.vertical, 8)
                Divider()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                    ForEach(grid.days, id: \.self) { day in
                        MacDayCell(
                            day: day,
                            pomodoros: byDay[day] ?? [],
                            inMonth: calendar.isDate(day, equalTo: grid.month, toGranularity: .month),
                            isToday: calendar.isDateInToday(day)
                        )
                    }
                }
                Spacer(minLength: 0)
                Divider()
                footer
            }
        }

        private var footer: some View {
            let best = PomodoroStatistics.groupedByDay(monthPomodoros, calendar: calendar).max { $0.count < $1.count }
            return HStack(spacing: 32) {
                stat("\(monthPomodoros.count)", "pomodoros this month")
                stat(DurationText.total(monthPomodoros.reduce(0) { $0 + $1.duration }), "focused")
                if let best {
                    stat("\(best.count)", "best day · \(best.day.formatted(.dateTime.weekday(.abbreviated).day()))")
                }
                Spacer()
                HStack(spacing: 14) {
                    ForEach(Tag.defaults) { tag in
                        HStack(spacing: 5) { PomodoroDot(color: tag.color.color); Text(tag.name) }
                    }
                    HStack(spacing: 5) { PomodoroDot(color: .secondary, isCompleted: false); Text("Interrupted") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }

        private func stat(_ value: String, _ label: String) -> some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.title3.weight(.semibold)).monospacedDigit()
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
        }

    #else
        private var content: some View {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 4) {
                        weekdayHeader
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
                            ForEach(grid.days, id: \.self) { day in
                                Button { store.send(.daySelected(day)) } label: {
                                    PhoneDayCell(
                                        day: day,
                                        count: byDay[day]?.count { $0.kind == .focus } ?? 0,
                                        goal: store.dailyGoal,
                                        inMonth: calendar.isDate(day, equalTo: grid.month, toGranularity: .month),
                                        isToday: calendar.isDateInToday(day),
                                        isSelected: calendar.isDate(day, inSameDayAs: store.selectedDay)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Text("Ring fills at your daily goal of \(store.dailyGoal)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 6)
                    }
                    .padding(12)
                    .background(.background, in: .rect(cornerRadius: 16))

                    DayDetail(summary: PomodoroStatistics.summary(
                        of: store.selectedDay,
                        in: store.pomodoros,
                        calendar: calendar
                    ))
                }
                .padding(.horizontal)
            }
            .background(Color(.systemGroupedBackground))
        }
    #endif
}

#if os(macOS)
    private struct MacDayCell: View {
        let day: Date
        let pomodoros: [Pomodoro]
        let inMonth: Bool
        let isToday: Bool
        @Environment(\.calendar) private var calendar

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    if !pomodoros.isEmpty {
                        Text("\(pomodoros.count) · \(DurationText.total(pomodoros.reduce(0) { $0 + $1.duration }))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(calendar.component(.day, from: day))")
                        .font(.callout.weight(isToday ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(isToday ? .white : inMonth ? .primary : .secondary)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(isToday ? Theme.accent : .clear, in: .circle)
                }
                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(10), spacing: 4), count: 7),
                    alignment: .leading,
                    spacing: 4
                ) {
                    ForEach(pomodoros.sorted { $0.startDate < $1.startDate }) { pomodoro in
                        PomodoroDot(color: pomodoro.tagColor, isCompleted: pomodoro.isCompleted)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(height: 100)
            .background(isToday ? Theme.accent.opacity(0.06) : inMonth ? .clear : Color.secondary.opacity(0.04))
            .border(Color.secondary.opacity(0.12), width: 0.5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)), \(pomodoros.count) pomodoros")
        }
    }
#else
    private struct PhoneDayCell: View {
        let day: Date
        let count: Int
        let goal: Int
        let inMonth: Bool
        let isToday: Bool
        let isSelected: Bool
        @Environment(\.calendar) private var calendar

        var body: some View {
            ZStack {
                if isSelected { Circle().fill(Theme.accent.opacity(0.15)) }
                Ring(fraction: Double(count) / Double(max(goal, 1)), lineWidth: 3)
                    .opacity(count > 0 || inMonth ? 1 : 0)
                Text("\(calendar.component(.day, from: day))")
                    .font(.subheadline.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Theme.accent : inMonth ? .primary : .secondary)
            }
            .frame(width: 40, height: 40)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)), \(count) pomodoros")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    private struct DayDetail: View {
        let summary: DaySummary

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(summary.day, format: .dateTime.weekday(.wide).day())
                        .font(.title3.weight(.semibold))
                    Spacer()
                    Text("\(summary.count) · \(DurationText.total(summary.focusedDuration))")
                        .foregroundStyle(.secondary)
                }
                if summary.pomodoros.isEmpty {
                    Text("No pomodoros this day.").foregroundStyle(.secondary)
                } else {
                    ForEach(summary.pomodoros.reversed()) { pomodoro in
                        HStack(spacing: 10) {
                            PomodoroDot(color: pomodoro.tagColor, isCompleted: pomodoro.isCompleted)
                            Text(pomodoro.startDate, format: .dateTime.hour().minute())
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Text(pomodoro.displayTask).lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.background, in: .rect(cornerRadius: 16))
        }
    }
#endif

#Preview {
    NavigationStack {
        CalendarView(store: Store(initialState: CalendarFeature.State()) { CalendarFeature() })
    }
}
