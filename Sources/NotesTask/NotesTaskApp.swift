import SwiftUI
import AppKit
import NotesTaskCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct NotesTaskApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = AppStore()

    var body: some Scene {
        Window("NotesTask", id: "board") {
            BoardView()
                .environment(store)
        }
        .defaultSize(width: 1280, height: 860)
        .commands {
            AppCommands(store: store)
        }

        Window("Archive", id: "archive") {
            ArchiveView()
                .environment(store)
        }
        .defaultSize(width: 1100, height: 600)

        Window("My resumes", id: "resumes") {
            ResumeLibraryView()
                .environment(store)
        }
        .defaultSize(width: 720, height: 560)
    }
}

private struct AppCommands: Commands {
    let store: AppStore
    @Environment(\.openWindow) private var openWindow

    init(store: AppStore) {
        self.store = store
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Vacancy") { store.newVacancy() }
                .keyboardShortcut("n", modifiers: .command)
        }
        CommandMenu("Board") {
            Button("Go to Today") { NotificationCenter.default.post(name: .scrollToToday, object: nil) }
                .keyboardShortcut("t", modifiers: .command)
            Divider()
            Button("Archive") { openWindow(id: "archive") }
                .keyboardShortcut("a", modifiers: [.command, .shift])
            Button("My Resumes") { openWindow(id: "resumes") }
                .keyboardShortcut("r", modifiers: [.command, .shift])
        }
    }
}
