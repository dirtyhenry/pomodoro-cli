import PomodoroCore
import SwiftUI

/// Edits one pomodoro: the macOS inspector and the iOS sheet.
struct PomodoroEditor: View {
    @Binding var pomodoro: Pomodoro
    var onDelete: () -> Void

    var body: some View {
        Form {
            Section {
                TextField("Task", text: $pomodoro.task, prompt: Text("What did you work on?"))
                TagPicker(selection: $pomodoro.tag)
                Picker("Type", selection: $pomodoro.kind) {
                    Text(SessionKind.focus.title).tag(SessionKind.focus)
                    Text(SessionKind.meeting.title).tag(SessionKind.meeting)
                }
            }
            Section {
                DatePicker("Start", selection: $pomodoro.startDate)
                DatePicker(
                    "End",
                    selection: $pomodoro.endDate,
                    in: pomodoro.startDate...,
                    displayedComponents: .hourAndMinute
                )
                LabeledContent("Length", value: DurationText.clock(pomodoro.duration))
                Toggle("Completed", isOn: $pomodoro.isCompleted)
            } footer: {
                Text("Turn off for a pomodoro that was interrupted.")
            }
            Section("Notes") {
                TextField("Notes", text: $pomodoro.notes, axis: .vertical)
                    .lineLimit(3 ... 8)
                    .labelsHidden()
            }
            Section {
                Button("Delete Pomodoro", role: .destructive, action: onDelete)
            }
        }
        .formStyle(.grouped)
    }
}
