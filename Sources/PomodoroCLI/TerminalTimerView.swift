import Blocks
import ComposableArchitecture
import Foundation
import PomodoroCore
import PomodoroFeature

/// The terminal view of ``TimerFeature``: the same store the app uses, drawn as a progress bar.
@MainActor
struct TerminalTimerView {
    let store: StoreOf<TimerFeature>
    let output = FileHandle.standardOutput
    let barLength = 60

    /// Runs one focus session to its end, or until Ctrl+C. Returns when it is saved or dropped.
    func run() async {
        let interrupts = InterruptHandler()
        interrupts.start()
        store.send(.startTapped)

        let start = store.session?.startDate ?? Date()
        if store.isIndefinite {
            write("👥 Meeting from \(format(start)) (press Ctrl+C to end it)\n")
        } else {
            write("🍅 from \(format(start)) to \(format(start.addingTimeInterval(store.plannedDuration)))\n")
        }

        while true {
            if case .recorded = store.status { break }
            if case .idle = store.status, store.errorMessage != nil { break }
            render()
            if interrupts.isInterrupted, store.session != nil {
                await handleInterrupt()
                interrupts.stop()
                return
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
        interrupts.stop()
        render(fraction: 1)
        write(store.isIndefinite ? "\nMeeting ended\n" : "\nPomodoro ended\n")
        reportOutcome()
    }

    /// Records a pomodoro without timing it (`--catch-up`).
    func catchUp() async {
        await store.send(.catchUpTapped).finish()
        reportOutcome()
    }

    private func handleInterrupt() async {
        store.send(.pauseTapped)
        write(
            store.isIndefinite
                ? "\n\nEnding the meeting.\n1) Exit without saving\n2) Save the meeting\n"
                : "\n\nPomodoro interrupted!\n1) Exit without saving\n2) Save shortened pomodoro\n"
        )
        while true {
            write("Choose (1 or 2): ")
            guard let input = readLine()?.trimmingCharacters(in: .whitespaces) else {
                store.send(.resetTapped)
                return
            }
            switch input {
            case "1":
                store.send(.resetTapped)
                return
            case "2":
                let elapsed = store.elapsed
                let what = store.isIndefinite ? "meeting" : "shortened pomodoro"
                write("\nSaving \(what) (actual duration: \(Int(elapsed))s)\n")
                await store.send(.stopTapped(save: true)).finish()
                reportOutcome()
                return
            default:
                write("Invalid choice. Please enter 1 or 2.\n")
            }
        }
    }

    private func reportOutcome() {
        if let error = store.errorMessage {
            CLIUtils.write(message: "\n☹️ \(error)", foreground: .red)
            return
        }
        guard case let .recorded(hook) = store.status else { return }
        switch hook {
        case .missing:
            write("\n💡 Did you know you can configure hooks for pomodoros? Check the README.\n")
        case .failed:
            write("\n☹️ The pomodoro hook failed executing.\n")
        case .executed, .unavailable:
            break
        }
    }

    private func render(fraction: Double? = nil) {
        if store.isIndefinite, fraction == nil {
            write("Running: \(DurationText.elapsed(store.elapsed))...\r")
            return
        }
        let completed = fraction ?? (1 - store.remainingFraction)
        let done = max(0, min(barLength, Int(completed * Double(barLength))))
        let bar = String(repeating: "#", count: done) + String(repeating: ".", count: barLength - done)
        write("[\(bar)] \(DurationText.clock(fraction == nil ? store.remaining : 0))\r")
    }

    private func write(_ string: String) {
        output.write(Data(string.utf8))
    }

    private func format(_ date: Date) -> String {
        date.formatted(date: .numeric, time: .standard)
    }
}
