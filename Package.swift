// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotesTask",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "NotesTask", targets: ["NotesTask"])
    ],
    targets: [
        // Pure logic: models, expiry rules, board layout. Foundation only, fully unit-tested.
        .target(name: "NotesTaskCore", path: "Sources/NotesTaskCore"),
        // The SwiftUI app.
        .executableTarget(
            name: "NotesTask",
            dependencies: ["NotesTaskCore"],
            path: "Sources/NotesTask"
        ),
        .testTarget(
            name: "NotesTaskCoreTests",
            dependencies: ["NotesTaskCore"],
            path: "Tests/NotesTaskCoreTests"
        )
    ]
)
