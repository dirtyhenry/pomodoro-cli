import ComposableArchitecture
import Foundation
import PomodoroCore

public extension SharedReaderKey where Self == InMemoryKey<IdentifiedArrayOf<Pomodoro>>.Default {
    /// The history every feature reads. ``AppFeature`` loads it; features write through ``PomodoroRepository``.
    static var pomodoros: Self {
        Self[.inMemory("pomodoros"), default: []]
    }
}
