import Foundation

/// The pomodoros of one calendar day.
public struct DaySummary: Equatable, Identifiable, Sendable {
    /// Start of the day.
    public var day: Date
    /// Newest first.
    public var pomodoros: [Pomodoro]

    public var id: Date { day }
    public var count: Int { pomodoros.count }
    /// Focus pomodoros only: what counts toward the daily goal.
    public var focusCount: Int { pomodoros.count { $0.kind == .focus } }
    public var focusedDuration: TimeInterval { pomodoros.reduce(0) { $0 + $1.duration } }
}

public enum PomodoroStatistics {
    /// Pomodoros grouped by day, newest day first.
    public static func groupedByDay(_ pomodoros: some Sequence<Pomodoro>, calendar: Calendar) -> [DaySummary] {
        Dictionary(grouping: pomodoros) { calendar.startOfDay(for: $0.startDate) }
            .map { DaySummary(day: $0.key, pomodoros: $0.value.sorted { $0.startDate > $1.startDate }) }
            .sorted { $0.day > $1.day }
    }

    public static func summary(of day: Date, in pomodoros: some Sequence<Pomodoro>, calendar: Calendar) -> DaySummary {
        let start = calendar.startOfDay(for: day)
        let matching = pomodoros
            .filter { calendar.isDate($0.startDate, inSameDayAs: start) }
            .sorted { $0.startDate > $1.startDate }
        return DaySummary(day: start, pomodoros: matching)
    }

    /// Pomodoros whose task, tag or notes contain `query` (case- and diacritic-insensitive).
    public static func filter(_ pomodoros: some Sequence<Pomodoro>, matching query: String) -> [Pomodoro] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return Array(pomodoros) }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return pomodoros.filter {
            $0.task.range(of: trimmed, options: options) != nil
                || ($0.tag?.range(of: trimmed, options: options) != nil)
                || $0.notes.range(of: trimmed, options: options) != nil
        }
    }

    public static func countsByTag(_ pomodoros: some Sequence<Pomodoro>) -> [String: Int] {
        var counts: [String: Int] = [:]
        for pomodoro in pomodoros {
            if let tag = pomodoro.tag { counts[tag, default: 0] += 1 }
        }
        return counts
    }
}

/// The days shown for a month: whole weeks, starting on the calendar's first weekday.
public struct MonthGrid: Equatable, Sendable {
    public var month: Date
    public var days: [Date]

    public init(containing date: Date, calendar: Calendar) {
        let interval = calendar.dateInterval(of: .month, for: date)!
        month = interval.start
        let firstWeek = calendar.dateInterval(of: .weekOfMonth, for: interval.start)!.start
        let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end)!
        let lastWeekEnd = calendar.dateInterval(of: .weekOfMonth, for: lastDay)!.end

        var days: [Date] = []
        var day = firstWeek
        while day < lastWeekEnd {
            days.append(day)
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        self.days = days
    }

    /// Weekday symbols in grid order, e.g. `Mon … Sun`.
    public static func weekdaySymbols(calendar: Calendar) -> [String] {
        let symbols = calendar.shortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }
}
