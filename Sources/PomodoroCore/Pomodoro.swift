import Foundation

/// A recorded focus session: what you worked on, when, and for how long.
public struct Pomodoro: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var startDate: Date
    /// Focused time in seconds (pauses excluded).
    public var duration: TimeInterval
    /// What the pomodoro was about (the CLI's `--message`).
    public var task: String
    /// Name of a ``Tag``, if any.
    public var tag: String?
    /// `false` when the session was interrupted and saved shortened.
    public var isCompleted: Bool
    public var notes: String
    /// `.focus` or `.meeting`: breaks are never recorded.
    public var kind: SessionKind

    public init(
        id: UUID,
        startDate: Date,
        duration: TimeInterval,
        task: String,
        tag: String? = nil,
        isCompleted: Bool = true,
        notes: String = "",
        kind: SessionKind = .focus
    ) {
        self.id = id
        self.startDate = startDate
        self.duration = duration
        self.task = task
        self.tag = tag
        self.isCompleted = isCompleted
        self.notes = notes
        self.kind = kind
    }

    public var isMeeting: Bool { kind == .meeting }

    /// The end of the pomodoro. Setting it changes ``duration`` and keeps ``startDate``.
    public var endDate: Date {
        get { startDate.addingTimeInterval(duration) }
        set { duration = max(0, newValue.timeIntervalSince(startDate)) }
    }
}

extension Pomodoro: Codable {
    enum CodingKeys: String, CodingKey {
        case id, startDate, duration, task, tag, isCompleted, notes, kind
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        startDate = try container.decode(Date.self, forKey: .startDate)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
        task = try container.decodeIfPresent(String.self, forKey: .task) ?? ""
        tag = try container.decodeIfPresent(String.self, forKey: .tag)
        isCompleted = try container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? true
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        kind = try container.decodeIfPresent(SessionKind.self, forKey: .kind) ?? .focus
    }
}

/// The kind of timer session. Focus sessions and meetings are recorded as ``Pomodoro``s.
public enum SessionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case focus
    case shortBreak
    case longBreak
    /// Open-ended: counts up until you end it. Recorded, but doesn't count toward the daily goal.
    case meeting

    public var id: String { rawValue }

    public var defaultDuration: TimeInterval {
        switch self {
        case .focus: 25 * 60
        case .shortBreak: 5 * 60
        case .longBreak: 15 * 60
        case .meeting: .infinity
        }
    }

    public var title: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short break"
        case .longBreak: "Long break"
        case .meeting: "Meeting"
        }
    }

    /// Whether finishing a session of this kind records a ``Pomodoro``.
    public var isRecorded: Bool { self == .focus || self == .meeting }
}

/// A label for grouping pomodoros, with a color.
public struct Tag: Hashable, Identifiable, Sendable {
    public enum Color: String, Codable, CaseIterable, Sendable {
        case blue, purple, orange, brown, green, pink, gray
    }

    public var name: String
    public var color: Color
    public var id: String { name }

    public init(name: String, color: Color) {
        self.name = name
        self.color = color
    }

    public static let defaults: [Tag] = [
        Tag(name: "Code", color: .blue),
        Tag(name: "Writing", color: .purple),
        Tag(name: "Admin", color: .orange),
        Tag(name: "Reading", color: .brown)
    ]

    /// The tag with this name among the defaults, or a gray one.
    public static func named(_ name: String) -> Tag {
        defaults.first { $0.name == name } ?? Tag(name: name, color: .gray)
    }
}
