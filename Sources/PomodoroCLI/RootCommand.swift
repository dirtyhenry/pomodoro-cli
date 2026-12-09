import ArgumentParser
import Blocks
import ComposableArchitecture
import Foundation
import PomodoroCore
import PomodoroFeature

@main
struct PomodoroCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "pomodoro-cli",
        abstract: "Run a pomodoro from your terminal. Shares its history with the Pomodoro app."
    )

    @Option(name: .shortAndLong, help: "The duration of the pomodoro in seconds (100) or in minutes (10m)")
    var duration: String = "25m"

    @Option(name: .shortAndLong, help: "The intent of the pomodoro (example: email zero)")
    var message: String?

    @Option(name: .shortAndLong, help: "A tag for the pomodoro (example: Code)")
    var tag: String?

    @Flag(name: .shortAndLong, help: "Exit right away (escape-hatch to run didFinish hook only)")
    var catchUp: Bool = false

    @Flag(name: .long, help: "Run a meeting: count up until interrupted, record it as a meeting")
    var indefinite: Bool = false

    @MainActor
    func run() async throws {
        // An open-ended session is a meeting: it counts up and is recorded as one.
        let kind: SessionKind = indefinite ? .meeting : .focus
        var customDuration: TimeInterval?
        if !indefinite {
            guard let parsed = TimeIntervalFormatter().timeInterval(from: duration) else {
                CLIUtils.write(message: "Invalid duration: \(duration)")
                return
            }
            customDuration = parsed
        }

        let task: String
        if let message {
            task = message
        } else {
            CLIUtils.write(message: "💁‍♀️ What is the intent of this pomodoro?", foreground: .green)
            task = readLine() ?? ""
        }

        let store = Store(initialState: TimerFeature.State(
            kind: kind,
            customDuration: customDuration,
            task: task,
            tag: tag
        )) {
            TimerFeature()
        }
        let view = TerminalTimerView(store: store)

        if catchUp {
            await view.catchUp()
        } else {
            await view.run()
        }
    }
}
