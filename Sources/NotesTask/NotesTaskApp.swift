import SwiftUI
import NotesTaskCore

// Task 1 placeholder: the real board arrives in task 3.
@main
struct NotesTaskApp: App {
    var body: some Scene {
        Window("NotesTask", id: "board") {
            VStack(spacing: 8) {
                Text("NotesTask").font(.largeTitle.bold())
                Text("Columns: " + Stage.allCases.map(\.title).joined(separator: " → "))
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 600, minHeight: 300)
        }
    }
}
