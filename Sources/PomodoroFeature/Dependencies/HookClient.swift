import ComposableArchitecture
import Foundation
import PomodoroCore

/// A moment of a pomodoro's lifecycle where a user script can run
/// (`~/.pomodoro-cli/pomodoro-start.sh` and `pomodoro-finish.sh`, macOS only).
public enum HookEvent: Sendable, Equatable {
    case didStart
    case didFinish

    public var scriptName: String {
        switch self {
        case .didStart: "pomodoro-start.sh"
        case .didFinish: "pomodoro-finish.sh"
        }
    }
}

/// What a hook script receives.
public struct HookInfo: Sendable, Equatable {
    public var startDate: Date
    /// `.infinity` for an open-ended session.
    public var duration: TimeInterval
    public var message: String

    public init(startDate: Date, duration: TimeInterval, message: String) {
        self.startDate = startDate
        self.duration = duration
        self.message = message
    }

    /// Arguments in the order scripts have always received them: start, end, duration, message.
    public var arguments: [String] {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let indefinite = duration.isInfinite
        return [
            formatter.string(from: startDate),
            indefinite ? "indefinite" : formatter.string(from: startDate.addingTimeInterval(duration)),
            indefinite ? "indefinite" : duration.description,
            message.isEmpty ? "n/a" : message
        ]
    }
}

public enum HookOutcome: Sendable, Equatable {
    case executed
    /// No executable script at the expected path.
    case missing
    case failed(status: Int32)
    /// Hooks don't exist on this platform.
    case unavailable
}

@DependencyClient
public struct HookClient: Sendable {
    public var run: @Sendable (_ event: HookEvent, _ info: HookInfo) async -> HookOutcome = { _, _ in .unavailable }
}

extension HookClient: DependencyKey {
    public static var liveValue: Self {
        #if os(macOS)
            .scripts(in: PomodoroLocations.directory)
        #else
            Self(run: { _, _ in .unavailable })
        #endif
    }

    public static let testValue = Self()
    public static let previewValue = Self(run: { _, _ in .unavailable })

    #if os(macOS)
        /// Runs `<directory>/<event.scriptName>` and waits for it to exit.
        public static func scripts(in directory: URL) -> Self {
            Self(run: { event, info in
                let script = directory.appendingPathComponent(event.scriptName)
                guard FileManager.default.isExecutableFile(atPath: script.path) else { return .missing }
                return await withCheckedContinuation { continuation in
                    let process = Process()
                    process.executableURL = script
                    process.arguments = info.arguments
                    process.terminationHandler = { process in
                        let status = process.terminationStatus
                        continuation.resume(returning: status == 0 ? .executed : .failed(status: status))
                    }
                    do {
                        try process.run()
                    } catch {
                        continuation.resume(returning: .failed(status: -1))
                    }
                }
            })
        }
    #endif
}

public extension DependencyValues {
    var hooks: HookClient {
        get { self[HookClient.self] }
        set { self[HookClient.self] = newValue }
    }
}
