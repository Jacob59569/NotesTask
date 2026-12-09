import SwiftUI
import AppKit
import NotesTaskCore

/// Light by default; Dark or System can be picked in View → Appearance.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case light, dark, system

    static let storageKey = "appearance"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .system: return "Match System"
        }
    }

    /// Applies to every window, sheet and menu at once.
    @MainActor
    func apply() {
        switch self {
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .system: NSApp.appearance = nil
        }
    }

    static var current: AppearanceMode {
        AppearanceMode(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .light
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        AppearanceMode.current.apply()
    }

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
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .light

    init(store: AppStore) {
        self.store = store
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Vacancy") { store.newVacancy() }
                .keyboardShortcut("n", modifiers: .command)
        }
        CommandGroup(after: .toolbar) {
            Picker("Appearance", selection: Binding(
                get: { appearance },
                set: { mode in
                    appearance = mode
                    Task { @MainActor in mode.apply() }
                }
            )) {
                ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
            }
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
