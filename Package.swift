// swift-tools-version:6.0

import PackageDescription

let package = Package(
    name: "Pomodoro",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .executable(name: "pomodoro-cli", targets: ["PomodoroCLI"]),
        .library(name: "PomodoroCore", targets: ["PomodoroCore"]),
        .library(name: "PomodoroFeature", targets: ["PomodoroFeature"]),
        .library(name: "PomodoroUI", targets: ["PomodoroUI"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/dirtyhenry/swift-blocks",
            branch: "main"
        ),
        .package(
            url: "https://github.com/apple/swift-argument-parser",
            from: "1.1.4"
        ),
        .package(
            url: "https://github.com/pointfreeco/swift-composable-architecture",
            from: "1.26.0"
        )
    ],
    targets: [
        // Plain-Swift domain: models, timer math, statistics, storage. No UI, no TCA.
        .target(name: "PomodoroCore"),
        // TCA reducers and dependency clients shared by every front end.
        .target(name: "PomodoroFeature", dependencies: [
            "PomodoroCore",
            .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
        ]),
        // SwiftUI views for the macOS and iOS app.
        .target(name: "PomodoroUI", dependencies: ["PomodoroFeature"]),
        // Terminal front end on the same TimerFeature.
        .executableTarget(name: "PomodoroCLI", dependencies: [
            "PomodoroFeature",
            .product(name: "Blocks", package: "swift-blocks"),
            .product(name: "ArgumentParser", package: "swift-argument-parser")
        ]),
        .testTarget(name: "PomodoroCoreTests", dependencies: ["PomodoroCore"]),
        .testTarget(name: "PomodoroFeatureTests", dependencies: ["PomodoroFeature"])
    ],
    swiftLanguageModes: [.v5]
)
