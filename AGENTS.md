# AGENTS.md

This file provides guidance to coding agents when working with code in this repository.

## Build Commands

```bash
# Install/update dependencies
make install

# Build debug
make build

# Build and run a quick test (5 second pomodoro)
make run-test

# Build release and install to /usr/local/bin
make deploy

# Run tests
swift test

# Run a single suite
swift test --filter TimerFeatureTests

# Format code
make format

# Lint code
make lint
```

## Architecture

One Swift package (`Package.swift`) holds the domain and every front end; `App/Pomodoro.xcodeproj` is a thin
multiplatform app target (macOS 14+, iOS 17+) that depends on the package's `PomodoroUI` product.

**Targets:**

- `PomodoroCore` - Plain Swift domain, no UI and no TCA: `Pomodoro`, `SessionKind`, `Tag`, `Session` (timer math from
  dates), `PomodoroStatistics`, `MonthGrid`, `PomodoroFileStore` (JSON history), `LegacyJournal` (`journal.yml`)
- `PomodoroFeature` - The Composable Architecture reducers shared by every front end: `TimerFeature`, `HistoryFeature`,
  `CalendarFeature`, `AppFeature`, plus dependency clients (`PomodoroRepository`, `HookClient`, `LegacyJournalClient`,
  `NotificationClient`). Features share the history through `@Shared(.pomodoros)`
- `PomodoroUI` - SwiftUI views: `NavigationSplitView` + menu bar extra on macOS, `TabView` on iOS; `PomodoroScenes` is
  the whole app
- `PomodoroCLI` - The `pomodoro-cli` executable: `TerminalTimerView` drives a `TimerFeature` store and draws it as a
  progress bar; `InterruptHandler` handles Ctrl+C
- `PomodoroCoreTests`, `PomodoroFeatureTests` - Swift Testing; feature tests use TCA's `TestStore`

**Data on disk (macOS):** `~/.pomodoro-cli/pomodoros.json` is the history, shared by the CLI and the Mac app (which is
not sandboxed). On first use it imports `journal.yml`, which keeps being appended to. Hooks are
`~/.pomodoro-cli/pomodoro-start.sh` and `pomodoro-finish.sh`. Set `POMODORO_CLI_HOME` to use another folder: do this
whenever you run the CLI or the app to try something, so the user's history and hooks are left alone. On iOS the
history lives in Application Support and there are no hooks.

**Building the app:** `make app-mac`, `make app-ios` (xcodebuild needs `-skipMacroValidation` for TCA's macros).

**Dependencies:**

- `swift-composable-architecture` - Architecture of the shared features
- `swift-argument-parser` - CLI argument parsing
- `swift-blocks` (dirtyhenry/swift-blocks) - Utility library (provides `CLIUtils`)
