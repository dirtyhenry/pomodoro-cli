import Foundation

/// A running (or paused) timer, computed from dates so it survives the app sleeping.
public struct Session: Equatable, Codable, Sendable {
    public var kind: SessionKind
    /// Planned length in seconds; `.infinity` for an open-ended session.
    public var plannedDuration: TimeInterval
    public var startDate: Date
    public var pausedAt: Date?
    public var pausedDuration: TimeInterval

    public init(kind: SessionKind, plannedDuration: TimeInterval, startDate: Date) {
        self.kind = kind
        self.plannedDuration = plannedDuration
        self.startDate = startDate
        pausedAt = nil
        pausedDuration = 0
    }

    public var isIndefinite: Bool { plannedDuration.isInfinite }
    public var isPaused: Bool { pausedAt != nil }

    /// Focused time so far, pauses excluded.
    public func elapsed(at now: Date) -> TimeInterval {
        let elapsed = (pausedAt ?? now).timeIntervalSince(startDate) - pausedDuration
        if isIndefinite { return max(0, elapsed) }
        return min(max(0, elapsed), plannedDuration)
    }

    public func remaining(at now: Date) -> TimeInterval {
        isIndefinite ? .infinity : max(0, plannedDuration - elapsed(at: now))
    }

    /// Share of the planned time already spent, from 0 to 1. Always 0 when indefinite.
    public func fractionCompleted(at now: Date) -> Double {
        guard !isIndefinite else { return 0 }
        guard plannedDuration > 0 else { return 1 }
        return elapsed(at: now) / plannedDuration
    }

    public func isFinished(at now: Date) -> Bool {
        !isIndefinite && elapsed(at: now) >= plannedDuration
    }

    /// When the session will end if it keeps running from `now`; `nil` when indefinite.
    public func projectedEndDate(at now: Date) -> Date? {
        isIndefinite ? nil : now.addingTimeInterval(remaining(at: now))
    }

    public mutating func pause(at now: Date) {
        guard pausedAt == nil else { return }
        pausedAt = now
    }

    public mutating func resume(at now: Date) {
        guard let pausedAt else { return }
        pausedDuration += now.timeIntervalSince(pausedAt)
        self.pausedAt = nil
    }
}
