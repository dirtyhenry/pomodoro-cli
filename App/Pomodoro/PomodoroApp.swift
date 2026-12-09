import PomodoroUI
import SwiftUI

@main
struct PomodoroApp: App {
    @State private var store = PomodoroScenes.makeStore()

    var body: some Scene {
        PomodoroScenes(store: store)
    }
}
