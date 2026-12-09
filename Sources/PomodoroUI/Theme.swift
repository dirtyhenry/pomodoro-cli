import PomodoroCore
import SwiftUI

enum Theme {
    /// Calm teal, the canvas design's accent. White text on it passes 4.5:1.
    static let accent = Color(red: 0x2F / 255, green: 0x7D / 255, blue: 0x78 / 255)
    static let ringTrack = Color.secondary.opacity(0.15)
}

extension Tag.Color {
    var color: Color {
        switch self {
        case .blue: .blue
        case .purple: .purple
        case .orange: .orange
        case .brown: .brown
        case .green: .green
        case .pink: .pink
        case .gray: .gray
        }
    }
}

extension Pomodoro {
    /// Today's focus pomodoros, what counts toward the daily goal.
    static func focusCount(in pomodoros: some Sequence<Pomodoro>, on day: Date, calendar: Calendar) -> Int {
        pomodoros.count { $0.kind == .focus && calendar.isDate($0.startDate, inSameDayAs: day) }
    }

    var tagColor: Color { tag.map { Tag.named($0).color.color } ?? .secondary }
    var displayTask: String { task.isEmpty ? "Untitled" : task }
}

/// A small filled dot for a completed pomodoro, a ring for an interrupted one.
struct PomodoroDot: View {
    var color: Color
    var isCompleted = true
    var size: CGFloat = 10

    var body: some View {
        Circle()
            .strokeBorder(color, lineWidth: isCompleted ? 0 : 2)
            .background(Circle().fill(isCompleted ? color : .clear))
            .frame(width: size, height: size)
    }
}

/// A progress ring, drawn from the top, clockwise.
struct Ring: View {
    var fraction: Double
    var lineWidth: CGFloat
    var color: Color = Theme.accent

    var body: some View {
        ZStack {
            Circle().stroke(Theme.ringTrack, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
    }
}

/// Today's progress toward the daily goal: filled dots, then the one in progress, then empty ones.
struct TodayDots: View {
    var done: Int
    var goal: Int
    var inProgress: Bool
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: size * 0.6) {
            ForEach(0 ..< max(goal, done), id: \.self) { index in
                if index < done {
                    Circle().fill(Theme.accent)
                        .frame(width: size, height: size)
                } else {
                    Circle()
                        .strokeBorder(
                            index == done && inProgress ? Theme.accent : Color.secondary.opacity(0.4),
                            lineWidth: 2
                        )
                        .frame(width: size, height: size)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(done) of \(goal) pomodoros done today")
    }
}

/// Menu to pick a pomodoro's tag.
struct TagPicker: View {
    @Binding var selection: String?

    var body: some View {
        Picker("Tag", selection: $selection) {
            Text("No tag").tag(String?.none)
            ForEach(Tag.defaults) { tag in
                Label {
                    Text(tag.name)
                } icon: {
                    Image(systemName: "circle.fill").foregroundStyle(tag.color.color)
                }
                .tag(String?.some(tag.name))
            }
        }
    }
}
