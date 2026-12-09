# ``PomodoroCore``

🍅 The domain shared by the Pomodoro CLI and the Pomodoro app for macOS and iOS.

## Overview

`PomodoroCore` holds plain Swift types with no UI and no architecture framework:

- ``Pomodoro``, ``SessionKind`` and ``Tag``: what gets recorded;
- ``Session``: the timer math, computed from dates;
- ``PomodoroStatistics`` and ``MonthGrid``: what the history and calendar show;
- ``PomodoroFileStore``: the JSON history in `~/.pomodoro-cli/pomodoros.json` (macOS);
- ``LegacyJournal``: the `journal.yml` the CLI has always written, imported once.

The TCA reducers built on it live in `PomodoroFeature`; the views live in `PomodoroUI` (SwiftUI) and the `pomodoro-cli` executable (terminal).
